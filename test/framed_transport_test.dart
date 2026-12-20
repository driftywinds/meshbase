import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/framed_transport.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'radio_controller_test.dart' show scriptedTransport;

Uint8List bytes(List<int> list) => Uint8List.fromList(list);

void main() {
  test('stream framing accepts split headers and coalesced frames with marker bytes', () async {
    // ArduinoSerialInterface.cpp and SerialWifiInterface.cpp at companion-v1.19.0.
    final chunks = Stream.fromIterable([
      bytes([0, 62]),
      bytes([2]),
      bytes([0, 62]),
      bytes([60, 62, 1, 0, 10]),
    ]);
    final transport = FramedTransport(
      chunks,
      (_) async {},
      () async {},
      'test',
    );
    expect(await transport.inbound.toList(), [
      [62, 60],
      [10],
    ]);
  });
  test(
    'bad length ends the stream without delivering a partial message',
    () async {
      for (final size in [0, maxFrameSize + 1]) {
        final transport = FramedTransport(
          Stream.value(bytes([62, size, 0, 1])),
          (_) async {},
          () async {},
          'test',
        );
        await expectLater(
          transport.inbound,
          emitsInOrder([emitsError(isA<FormatException>()), emitsDone]),
        );
      }
    },
  );
  test('failed write tears down only once', () async {
    final source = StreamController<Uint8List>();
    var releases = 0;
    final transport = FramedTransport(
      source.stream,
      (_) async => throw StateError('failed'),
      () async {
        releases++;
      },
      'test',
    );
    final done = expectLater(transport.inbound, emitsDone);
    await expectLater(transport.send(bytes([])), throwsArgumentError);
    await expectLater(
      transport.send(Uint8List(maxFrameSize + 1)),
      throwsArgumentError,
    );
    await expectLater(
      transport.send(bytes([Command.appStart])),
      throwsStateError,
    );
    await transport.close();
    await source.close();
    await done;
    expect(releases, 1);
  });
  test('TCP loopback frames outbound commands and closes on EOF', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final incoming = server.first;
    final link = await connectTcp(server.address.address, server.port);
    addTearDown(link.close);
    final peer = await incoming;
    addTearDown(peer.destroy);
    final received = peer.expand((chunk) => chunk).take(4).toList();
    await link.send(bytes([Command.getDeviceTime]));
    expect(await received, [60, 1, 0, Command.getDeviceTime]);
    final result = link.inbound.toList();
    peer.add([62, 1, 0, 10]);
    await peer.close();
    expect(await result, [
      [10],
    ]);
  });
  test('manual link uses normal handshake and never reconnects the previous BLE address', () async {
    final model = AppModel();
    var attempts = 0;
    final controller = RadioController(
      model,
      reconnect: (id) async {
        attempts++;
        return scriptedTransport();
      },
      reconnectDelay: (_) => Duration.zero,
    );
    await controller.rememberRadio(id: 'previous', name: 'Radio');
    final radio = scriptedTransport();
    final link = FramedTransport(
      radio.inbound.map((f) => bytes([62, f.length, 0, ...f])),
      (f) => radio.send(f.sublist(3)),
      radio.close,
      'test',
    );
    await controller.attach(link);
    expect(model.connection, RadioConnection.connected);
    await radio.close();
    await pumpEventQueue();
    expect(model.connection, RadioConnection.disconnected);
    expect(attempts, 0);
    await controller.disconnect();
  });
}
