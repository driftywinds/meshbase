import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/radio/usb_transport.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/connect/transport_dialog.dart';
import 'package:usb_serial/usb_serial.dart';

class _Port extends Fake implements UsbPort {
  final bytes = StreamController<Uint8List>();
  List<int>? parameters;
  Uint8List? sent;
  int closed = 0;
  bool allowed = true;
  @override
  Stream<Uint8List> get inputStream => bytes.stream;
  @override
  Future<bool> open() async => allowed;
  @override
  Future<void> setPortParameters(
    int baud,
    int data,
    int stop,
    int parity,
  ) async {
    parameters = [baud, data, stop, parity];
  }

  @override
  Future<void> write(Uint8List value) async {
    sent = value;
  }

  @override
  Future<bool> close() async {
    closed++;
    unawaited(bytes.close());
    return true;
  }
}

UsbDevice device(int id) =>
    UsbDevice('usb$id', null, null, 'Companion', null, id, null, 1);

void main() {
  test('serial link requests 115200 8N1, frames bytes and closes only on its own detach', () async {
    final port = _Port();
    final events = StreamController<UsbEvent>.broadcast();
    addTearDown(events.close);
    final link = await openUsbPort(port, device(1), events.stream);
    final frames = link.inbound.toList();
    expect(port.parameters, [115200, 8, 1, 0]);
    events.add(
      UsbEvent()
        ..device = device(2)
        ..event = UsbEvent.ACTION_USB_DETACHED,
    );
    await pumpEventQueue();
    expect(port.closed, 0);
    await link.send(Uint8List.fromList([5]));
    expect(port.sent, [60, 1, 0, 5]);
    port.bytes.add(Uint8List.fromList([62, 1, 0, 10]));
    await pumpEventQueue();
    events.add(
      UsbEvent()
        ..device = device(1)
        ..event = UsbEvent.ACTION_USB_DETACHED,
    );
    expect(await frames, [
      [10],
    ]);
    await pumpEventQueue();
    await link.close();
    expect(port.closed, 1);
    expect(events.hasListener, isFalse);
  });

  test('denied permission releases port and does not subscribe', () async {
    final port = _Port()..allowed = false;
    final events = StreamController<UsbEvent>.broadcast();
    await expectLater(
      openUsbPort(port, device(1), events.stream),
      throwsStateError,
    );
    expect(port.closed, 1);
    expect(events.hasListener, isFalse);
    await events.close();
  });

  testWidgets(
    'USB chooser waits for explicit selection and can refresh an empty list',
    (tester) async {
      var count = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: Scaffold(
            body: UsbDialog(
              devices: () async => ++count == 1 ? [] : [device(1), device(2)],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(strings.usbEmpty), findsOneWidget);
      await tester.tap(find.text(strings.refreshAction));
      await tester.pumpAndSettle();
      expect(find.text('Companion'), findsNWidgets(2));
      expect(find.text('usb1'), findsOneWidget);
      expect(find.text('usb2'), findsOneWidget);
    },
  );
}
