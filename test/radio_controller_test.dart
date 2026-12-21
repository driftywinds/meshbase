import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/chat_text_size.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

List<int> le32(int value) => <int>[
  value & 0xFF,
  (value >> 8) & 0xFF,
  (value >> 16) & 0xFF,
  (value >> 24) & 0xFF,
];

List<int> padded(String text, int length) => <int>[
  ...text.codeUnits,
  ...List<int>.filled(length - text.codeUnits.length, 0),
];

List<int> selfInfoFrame() => <int>[
  0x05,
  1,
  20,
  22,
  ...List<int>.generate(32, (int i) => 0x10 + i),
  ...le32(0xFFFE7961),
  ...le32(0x00001E24),
  1,
  2,
  0x09,
  0,
  ...le32(867200),
  ...le32(62500),
  7,
  5,
  ...'drifty'.codeUnits,
];

List<int> deviceInfoFrame({
  required int maxContactsRaw,
  required int maxChannels,
  int firmwareCode = 14,
  int pathHashMode = 1,
  bool clientRepeat = false,
}) => <int>[
  0x0D,
  firmwareCode,
  maxContactsRaw,
  maxChannels,
  ...le32(123456),
  ...padded('3 Dec 2026', 12),
  ...padded('Heltec V3', 40),
  ...padded('v1.19.0', 20),
  clientRepeat ? 1 : 0,
  pathHashMode,
];

List<int> contactFrame() => <int>[
  0x03,
  ...List<int>.generate(32, (int i) => i + 1),
  1,
  0,
  0xFF,
  ...List<int>.filled(64, 0),
  ...padded('drifty', 32),
  ...le32(5),
  ...le32(0),
  ...le32(0),
  ...le32(5),
];

List<int> namedContactFrame(String name, {int lastmod = 5}) => <int>[
  0x03,
  ...List<int>.generate(32, (int i) => i + 1),
  1,
  0,
  0xFF,
  ...List<int>.filled(64, 0),
  ...padded(name, 32),
  ...le32(5),
  ...le32(0),
  ...le32(0),
  ...le32(lastmod),
];

List<int> channelInfoFrame(int index, String name, List<int> secret) => <int>[
  0x12,
  index,
  ...padded(name, 32),
  ...secret,
];

List<int> channelMessageFrame(String text) => <int>[
  0x08,
  0,
  0,
  0,
  ...le32(1700000000),
  ...text.codeUnits,
];

/// A channel frame (`PUSH_CODE_CHANNEL_MSG_RECV`) carrying an arbitrary text
/// type byte, for the peer-chosen `text_type` boundary.
List<int> channelMessageFrameWithTextType(int textType, String text) => <int>[
  0x08,
  0,
  0,
  textType,
  ...le32(1700000000),
  ...text.codeUnits,
];

/// A contact frame for [pubkey] of the given type byte, named [name].
List<int> contactFrameFor(
  List<int> pubkey, {
  int type = 3,
  String name = 'room',
  int lastmod = 7,
}) => <int>[
  0x03,
  ...pubkey,
  type,
  0,
  0xFF,
  ...List<int>.filled(64, 0),
  ...padded(name, 32),
  ...le32(5),
  ...le32(0),
  ...le32(0),
  ...le32(lastmod),
];

List<int> batteryFrame() => <int>[
  0x0C,
  0x36, 0x10, // 4150 mV
  ...le32(128),
  ...le32(2048),
];

/// A fake radio that answers the whole handshake, then stops answering on
/// its own so a test can script the next step.
FakeTransport scriptedTransport({
  List<int>? contact,
  String channelText = 'hello',
  int firmwareCode = 14,
  int maxChannels = 1,
}) {
  final transport = FakeTransport();
  var drained = false;
  transport.onSend = (Uint8List frame) {
    switch (frame[0]) {
      case Command.appStart:
        transport.emit(selfInfoFrame());
      case Command.deviceQuery:
        transport.emit(
          deviceInfoFrame(
            maxContactsRaw: 50,
            maxChannels: maxChannels,
            firmwareCode: firmwareCode,
          ),
        );
      case Command.setDeviceTime:
        transport.emit(<int>[0x00]);
      case Command.getContacts:
        transport.emit(<int>[0x02, 1, 0, 0, 0]);
        transport.emit(contact ?? contactFrame());
        transport.emit(<int>[0x04, 5, 0, 0, 0]);
      case Command.getChannel:
        if (frame[1] == 0) {
          transport.emit(
            channelInfoFrame(0, 'Public', List<int>.filled(16, 0x11)),
          );
        } else if (frame[1] < maxChannels) {
          transport.emit(
            channelInfoFrame(frame[1], '', List<int>.filled(16, 0)),
          );
        } else {
          transport.emit(<int>[0x01, ErrorCode.notFound]);
        }
      case Command.syncNextMessage:
        if (!drained) {
          drained = true;
          transport.emit(channelMessageFrame(channelText));
        } else {
          transport.emit(<int>[0x0A]);
        }
      case Command.getBattery:
        transport.emit(batteryFrame());
      default:
        transport.emit(<int>[0x01, ErrorCode.unsupportedCommand]);
    }
  };
  return transport;
}

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 20));

/// A link that goes quiet: after the handshake, `_failOn` never answers.
/// With no `_failOn` the whole attach (including the battery query) succeeds.
FakeTransport _silentTransport({int? failOn}) {
  final transport = scriptedTransport();
  final answer = transport.onSend!;
  transport.onSend = (Uint8List frame) {
    if (frame[0] == failOn) return;
    answer(frame);
  };
  return transport;
}

void _registerAttachTests() {
  test(
    'a zero SENT timeout leaves the message sent until the link dies',
    () async {
      final model = testModel();
      final controller = RadioController(model);
      final transport = scriptedTransport();
      await controller.attach(transport);
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.sendTextMessage) {
          // SENT with estimated timeout 0: the radio named no window.
          transport.emit(<int>[0x06, 0, ...le32(0x12345678), ...le32(0)]);
        }
      };
      model.sendThreadMessage('contact:010203040506', 'no local timer');
      await _settle();
      expect(
        model.messagesFor('contact:010203040506').last.status,
        MessageStatus.sent,
      );
      // Losing the link still settles the message as not sent.
      await transport.close();
      await _settle();
      expect(
        model.messagesFor('contact:010203040506').last.status,
        MessageStatus.unconfirmed,
      );
      expect(
        controller.activity.any((a) => a.label.contains('Not sent')),
        isFalse,
      );
    },
  );

  test('a malformed push is dropped and later pushes still arrive', () async {
    final model = AppModel();
    final controller = RadioController(model);
    final transport = _silentTransport();
    await controller.attach(transport);
    // One-byte PUSH_CODE_TELEMETRY_RESPONSE: decodable as a frame, but its
    // payload is too short for the telemetry parser.
    transport.emit(<int>[PushCode.telemetryResponse]);
    await _settle();
    expect(controller.activity, isEmpty);
    // Later valid pushes on the same session are still handled.
    transport.emit(<int>[0x8B, 0, 1, 2, 3, 4, 5, 6]);
    await _settle();
    expect(controller.activity.last.label, contains('Telemetry'));
    // A single malformed raw notification (an empty frame) is logged by the
    // session without stopping the link.
    transport.emit(<int>[]);
    transport.emit(<int>[0x8B, 0, 1, 2, 3, 4, 5, 6]);
    await _settle();
    expect(controller.activity.length, 2);
    await controller.disconnect();
    expect(model.connection, RadioConnection.disconnected);
  });

  test('malformed raw notifications are logged by type and length and pushes continue', () async {
    final model = AppModel();
    final errors = <Object>[];
    final controller = RadioController(model, onSessionError: errors.add);
    final transport = _silentTransport();
    await controller.attach(transport);
    transport.emit(<int>[]);
    transport.emit(<int>[0x8B, 0, 1, 2, 3, 4, 5, 6]);
    await _settle();
    expect(errors.single, isA<MalformedFrameException>());
    expect(controller.activity.length, 1);
    expect(controller.activity.single.label, contains('Telemetry'));
    final logLine = controller.describeSessionError(errors.single);
    expect(logLine, contains('type (none)'));
    expect(logLine, contains('length 0'));
    await controller.disconnect();
    expect(model.connection, RadioConnection.disconnected);
  });

  test('a failed attach leaves no radioLink behind', () async {
    final model = AppModel();
    final controller = RadioController(model);
    final transport = _silentTransport(failOn: Command.getBattery);
    await expectLater(
      controller.attach(transport),
      throwsA(isA<MeshcoreTimeoutException>()),
    );
    expect(model.connection, RadioConnection.disconnected);
    expect(model.radioLink, isNull);
    expect(controller.session, isNull);
  });

  test('a failed attach that outlived a newer attach stays silent', () async {
    final model = AppModel();
    final controller = RadioController(model);
    // The first attach answers APP_START and then goes silent, so it is still
    // inside the handshake when the second attach begins.
    final lost = scriptedTransport();
    final answerLost = lost.onSend!;
    var answeredStart = false;
    lost.onSend = (Uint8List frame) {
      if (answeredStart) return;
      if (frame[0] == Command.appStart) answeredStart = true;
      answerLost(frame);
    };
    var settled = false;
    final pending = controller
        .attach(lost)
        .then<void>((_) {}, onError: (Object error) {})
        .whenComplete(() => settled = true);
    await _settle();
    expect(settled, isFalse, reason: 'first attach should still be pending');
    final live = _silentTransport();
    await controller.attach(live);
    await pending;
    // The stale attach's failure must not clear the newer link.
    expect(model.connection, RadioConnection.connected);
    expect(model.radioLink, same(controller));
    expect(controller.session, isNotNull);
    // The newer link is still usable.
    live.emit(<int>[0x8B, 0, 1, 2, 3, 4, 5, 6]);
    await _settle();
    expect(controller.activity.last.label, contains('Telemetry'));
    await controller.disconnect();
  });

  test(
    'a stale link-lost callback does not disconnect a newer attach',
    () async {
      final model = AppModel();
      final controller = RadioController(model);
      final first = _silentTransport();
      await controller.attach(first);
      expect(model.connection, RadioConnection.connected);
      // The old link dies and the user reconnects before its loss is handled.
      unawaited(first.close());
      final second = _silentTransport();
      await controller.attach(second);
      await _settle();
      expect(model.connection, RadioConnection.connected);
      expect(model.radioLink, same(controller));
      // The new link is still usable and still delivers pushes.
      second.emit(<int>[0x8B, 0, 1, 2, 3, 4, 5, 6]);
      await _settle();
      expect(controller.session?.transport, same(second));
      expect(controller.activity.last.label, contains('Telemetry'));
      await controller.disconnect();
      expect(model.connection, RadioConnection.disconnected);
    },
  );
}

class FailingStore extends AppStore {
  FailingStore(super.db, {required this.failText});

  final String failText;

  @override
  Future<bool> insertMessage(
    String threadKey,
    ChatMessageView message, {
    int? ackTag,
    DateTime? receivedAt,
  }) async {
    if (message.text == failText) throw StateError('disk full');
    return super.insertMessage(
      threadKey,
      message,
      ackTag: ackTag,
      receivedAt: receivedAt,
    );
  }
}

class FailingClearStore extends AppStore {
  FailingClearStore(super.db);

  @override
  Future<void> clearThread(String threadKey) async =>
      throw StateError('disk full');

  @override
  Future<void> clearAllHistory() async {
    throw StateError('disk full');
  }
}

class ClearingStore extends AppStore {
  ClearingStore(super.db);

  RadioController? controller;
  bool _cleared = false;

  @override
  Future<bool> insertMessage(
    String threadKey,
    ChatMessageView message, {
    int? ackTag,
    DateTime? receivedAt,
  }) async {
    final inserted = await super.insertMessage(
      threadKey,
      message,
      ackTag: ackTag,
      receivedAt: receivedAt,
    );
    if (!_cleared && message.text == 'first') {
      _cleared = true;
      await controller!.clearAllHistory();
    }
    return inserted;
  }
}

/// A store whose first insert stays pending until a clear is under way: the
/// drain is mid-insert when `clearAllHistory()` erases the history. The
/// insert then resumes after the clear, the race that used to resurrect the
/// messages in both model and store.
class AwaitsClearStore extends AppStore {
  AwaitsClearStore(super.db);

  RadioController? controller;
  Future<void>? clear;
  int inserts = 0;
  bool insertCalled = false;

  @override
  Future<bool> insertMessage(
    String threadKey,
    ChatMessageView message, {
    int? ackTag,
    DateTime? receivedAt,
  }) async {
    if (message.text == 'first') {
      insertCalled = true;
      final clearing = controller!.clearAllHistory();
      clear = clearing;
      await clearing;
      return false;
    }
    // Only the handshake's own frame and this test's 'first' may reach the
    // store: a scripted frame after the clear means the drain continued.
    if (message.text != 'hello' && message.text != 'first') {
      throw StateError('drain continued after the clear: ${message.text}');
    }
    inserts++;
    return super.insertMessage(
      threadKey,
      message,
      ackTag: ackTag,
      receivedAt: receivedAt,
    );
  }
}

class PausedTagStore extends AppStore {
  PausedTagStore(super.db);
  final entered = Completer<void>();
  final release = Completer<void>();

  @override
  Future<void> setAckTag(String clientId, int ackTag) async {
    await super.setAckTag(clientId, ackTag);
    entered.complete();
    await release.future;
  }
}

void main() {
  test(
    'channel datagram retains every payload byte after reopening history',
    () async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) => AppStore.createSchema(db),
        ),
      );
      final store = AppStore(db);
      addTearDown(store.close);
      final model = testModel();
      final controller = RadioController(model, store: store);
      final radio = scriptedTransport();
      final answer = radio.onSend!;
      final bytes = List.generate(40, (i) => i);
      final data = [
        PacketCode.channelDataRecv,
        0,
        0,
        0,
        0,
        0,
        0x34,
        0x12,
        bytes.length,
        ...bytes,
      ];
      var pending = true;
      radio.onSend = (frame) {
        if (frame.first == Command.syncNextMessage && pending) {
          pending = false;
          radio.emit(data);
        } else {
          answer(frame);
        }
      };
      await controller.attach(radio);
      addTearDown(controller.disconnect);
      pending = true;
      radio.emit([PushCode.messagesWaiting]);
      await _settle();
      final hex = bytes.map((i) => i.toRadixString(16).padLeft(2, '0')).join();
      final rows = (await store.loadThreads())['channel:0']!.where(
        (m) => m.text.startsWith('[data 0x1234]'),
      );
      expect(rows.map((m) => m.text), [
        '[data 0x1234] $hex',
        '[data 0x1234] $hex',
      ]);
    },
  );
  test(
    'same-second identical frames survive handshake, live drain and reload',
    () async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) => AppStore.createSchema(db),
        ),
      );
      final store = AppStore(db);
      addTearDown(store.close);
      final model = testModel();
      final controller = RadioController(model, store: store);
      final radio = scriptedTransport(channelText: 'anne: ok');
      await controller.attach(radio);
      addTearDown(controller.disconnect);
      var sent = false;
      radio.onSend = (frame) {
        radio.emit(
          sent ? [PacketCode.noMoreMsgs] : channelMessageFrame('anne: ok'),
        );
        sent = true;
      };
      await controller.refreshMessages();
      final rows = (await store.loadThreads())['channel:0']!
          .where((m) => m.text == 'ok')
          .toList();
      expect(rows, hasLength(2));
      expect(rows.first.time, rows.last.time);
      expect(rows.first.id, isNot(rows.last.id));
      expect(await store.insertMessage('channel:0', rows.last), isFalse);
      expect(
        (await store.loadThreads())['channel:0']!.where((m) => m.text == 'ok'),
        hasLength(2),
      );
    },
  );
  test(
    'waiting push keeps frames received before a later queue error',
    () async {
      final model = testModel();
      final controller = RadioController(model);
      final radio = scriptedTransport();
      await controller.attach(radio);
      addTearDown(controller.disconnect);
      var sent = false;
      radio.onSend = (frame) {
        radio.emit(
          sent
              ? [PacketCode.error, ErrorCode.illegalArgument]
              : channelMessageFrame('received'),
        );
        sent = true;
      };
      await controller.refreshMessages();
      expect(model.messagesFor('channel:0').last.text, 'received');
    },
  );
  test('waiting push burst shares a drain and checks once more', () async {
    final model = testModel();
    final controller = RadioController(model);
    final radio = scriptedTransport();
    await controller.attach(radio);
    addTearDown(controller.disconnect);
    var requests = 0;
    radio.onSend = (frame) {
      expect(frame.first, Command.syncNextMessage);
      requests++;
      if (requests > 1) radio.emit([PacketCode.noMoreMsgs]);
    };
    for (var i = 0; i < 8; i++) {
      radio.emit([PushCode.messagesWaiting]);
    }
    await _settle();
    radio.emit([PacketCode.noMoreMsgs]);
    await _settle();
    expect(requests, 2);
  });
  test('foreground reconciliation drains messages without a push', () async {
    final model = testModel();
    final controller = RadioController(model);
    final radio = scriptedTransport();
    await controller.attach(radio);
    addTearDown(controller.disconnect);
    var sent = false;
    radio.onSend = (frame) {
      radio.emit(
        sent ? [PacketCode.noMoreMsgs] : channelMessageFrame('missed'),
      );
      sent = true;
    };
    await controller.refreshMessages();
    expect(model.messagesFor('channel:0').last.text, 'missed');
  });
  test('waiting push during battery read survives the handshake', () async {
    final model = testModel();
    final controller = RadioController(model);
    final radio = scriptedTransport();
    final answer = radio.onSend!;
    var pending = false;
    radio.onSend = (frame) {
      if (frame.first == Command.getBattery) {
        pending = true;
        radio.emit([PushCode.messagesWaiting]);
      }
      if (pending && frame.first == Command.syncNextMessage) {
        pending = false;
        radio.emit(channelMessageFrame('early'));
        return;
      }
      answer(frame);
    };
    await controller.attach(radio);
    addTearDown(controller.disconnect);
    await _settle();
    expect(model.messagesFor('channel:0').last.text, 'early');
  });

  test('failed local acceptance never publishes a queued message', () async {
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) => AppStore.createSchema(db),
      ),
    );
    final store = FailingStore(db, failText: 'unsaved');
    addTearDown(store.close);
    final model = AppModel();
    final controller = RadioController(model, store: store);
    await expectLater(
      Future.sync(() => controller.enqueueMessage('channel:0', 'unsaved')),
      throwsStateError,
    );
    expect(model.queuedCount, 0);
  });
  test('delivery race keeps ACK received during tag write', () async {
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) => AppStore.createSchema(db),
      ),
    );
    final store = PausedTagStore(db);
    addTearDown(store.close);
    final model = AppModel();
    final controller = RadioController(model, store: store);
    final transport = scriptedTransport();
    await controller.attach(transport);
    addTearDown(() => controller.disconnect());
    transport.onSend = (Uint8List frame) {
      if (frame[0] == Command.sendTextMessage)
        transport.emit([0x06, 0, ...le32(0x55667788), ...le32(10000)]);
    };
    const key = 'contact:010203040506';
    final message = model.sendMessage(key, 'confirm me');
    final sending = controller.send(
      threadKey: key,
      text: message.text,
      messageId: message.id,
    );
    await store.entered.future;
    transport.emit([PushCode.sendConfirmed, ...le32(0x55667788), ...le32(42)]);
    await _settle();
    store.release.complete();
    await sending;
    final row = (await store.loadThreads())[key]!.singleWhere(
      (m) => m.id == message.id,
    );
    expect(row.status, MessageStatus.acknowledged);
    expect(row.ackTripTimeMs, 42);
    expect(controller.pendingSendTrackingCountForTesting, 0);
  });

  test('delivery race keeps live tracking after clear fails', () async {
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) => AppStore.createSchema(db),
      ),
    );
    final store = FailingClearStore(db);
    addTearDown(store.close);
    final model = AppModel();
    final controller = RadioController(model, store: store);
    final transport = scriptedTransport();
    await controller.attach(transport);
    addTearDown(() => controller.disconnect());
    transport.onSend = (Uint8List frame) {
      if (frame[0] == Command.sendTextMessage)
        transport.emit([0x06, 0, ...le32(0x55667788), ...le32(10000)]);
    };
    const key = 'contact:010203040506';
    final message = model.sendMessage(key, 'confirm me');
    final sending = controller.send(
      threadKey: key,
      text: message.text,
      messageId: message.id,
    );
    await sending;
    await expectLater(controller.clearAllHistory(), throwsStateError);
    transport.emit([PushCode.sendConfirmed, ...le32(0x55667788), ...le32(42)]);
    await _settle();
    final row = (await store.loadThreads())[key]!.singleWhere(
      (m) => m.id == message.id,
    );
    expect(row.status, MessageStatus.acknowledged);
    expect(row.ackTripTimeMs, 42);
    expect(controller.pendingSendTrackingCountForTesting, 0);
  });
  test(
    'durability keeps visible history if one thread cannot be cleared',
    () async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) => AppStore.createSchema(db),
        ),
      );
      final store = FailingClearStore(db);
      addTearDown(store.close);
      final model = AppModel();
      final controller = RadioController(model, store: store);
      const key = 'channel:0';
      final message = await controller.enqueueMessage(key, 'keep');
      await expectLater(controller.clearThread(key), throwsStateError);
      expect(model.messagesFor(key).single.id, message.id);
      expect((await store.loadThreads())[key]!.single.id, message.id);
    },
  );

  test(
    'durability restores an offline retry with the incremented attempt',
    () async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) => AppStore.createSchema(db),
        ),
      );
      final store = AppStore(db);
      addTearDown(store.close);
      final model = AppModel();
      final controller = RadioController(model, store: store);
      const key = 'contact:010203040506';
      final message = await controller.enqueueMessage(key, 'retry');
      await store.updateMessageStatus(message.id, MessageStatus.failed);
      model.updateMessageStatus(message.id, MessageStatus.failed);
      await model.retryMessage(key, message.id);
      final restored = (await store.loadThreads())[key]!.single;
      expect(restored.status, MessageStatus.queued);
      expect(restored.id, message.id);
      expect(restored.attempt, message.attempt + 1);
    },
  );
  group('RadioController attach teardown', _registerAttachTests);
  group('RadioController', () {
    test('a failed store clear leaves model history and rethrows', () async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (Database db, int version) => AppStore.createSchema(db),
        ),
      );
      final store = FailingClearStore(db);
      final model = testModel();
      final controller = RadioController(model, store: store);
      await expectLater(
        controller.clearAllHistory(),
        throwsA(isA<StateError>()),
      );
      expect(model.threadKeys, isNotEmpty);
      await store.close();
    });

    test(
      'a clear during a multi-message drain drops the remaining old messages',
      () async {
        sqfliteFfiInit();
        final db = await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: 1,
            onCreate: (Database db, int version) => AppStore.createSchema(db),
          ),
        );
        final store = ClearingStore(db);
        final model = testModel();
        final controller = RadioController(model, store: store);
        store.controller = controller;
        final transport = scriptedTransport();
        await controller.attach(transport);
        model.activeThread = null;
        var step = 0;
        transport.onSend = (Uint8List frame) {
          if (frame[0] != Command.syncNextMessage) return;
          step++;
          if (step == 1) {
            transport.emit(channelMessageFrame('first'));
          } else if (step == 2) {
            transport.emit(channelMessageFrame('second'));
          } else {
            transport.emit(<int>[0x0A]);
          }
        };

        transport.emit(<int>[PushCode.messagesWaiting]);
        await _settle();

        expect(model.threadKeys, isEmpty);
        expect(await store.loadThreads(), isEmpty);
        expect(model.contacts, isNotEmpty);
        expect(model.channels, isNotEmpty);
        await controller.disconnect();
        await store.close();
      },
    );

    test(
      'a clear during a pending insert drops the message and later frames',
      () async {
        sqfliteFfiInit();
        final db = await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: 1,
            onCreate: (Database db, int version) => AppStore.createSchema(db),
          ),
        );
        final store = AwaitsClearStore(db);
        final model = testModel();
        final controller = RadioController(model, store: store);
        store.controller = controller;
        final transport = scriptedTransport();
        await controller.attach(transport);
        model.activeThread = null;
        var step = 0;
        transport.onSend = (Uint8List frame) {
          if (frame[0] != Command.syncNextMessage) return;
          step++;
          if (step == 1) {
            transport.emit(channelMessageFrame('first'));
          } else if (step == 2) {
            transport.emit(channelMessageFrame('second'));
          } else {
            transport.emit(<int>[0x0A]);
          }
        };

        transport.emit(<int>[PushCode.messagesWaiting]);
        await _settle();
        expect(store.clear, isNotNull);
        await store.clear;
        // Let the resumed drain run any follow-up continuation to rest.
        await _settle();

        expect(store.insertCalled, isTrue);
        expect(store.inserts, 1);
        expect(model.messagesFor('channel:0'), isEmpty);
        expect(await store.loadThreads(), isEmpty);
        expect(model.threadKeys, isEmpty);
        await controller.disconnect();
        await store.close();
      },
    );
    test(
      'clear all history cancels sent tracking and ignores a late ACK',
      () async {
        final model = testModel();
        final controller = RadioController(model);
        final transport = scriptedTransport();
        await controller.attach(transport);
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.sendTextMessage) {
            transport.emit(<int>[0x06, 0, ...le32(0x55667788), ...le32(10000)]);
          }
        };

        // `testModel` has no `010203040506` contact; the only contact is
        // `0102030405` (pubkey 010203…20). A send for an unknown contact now
        // fails without ever reaching the ACK map.
        model.sendThreadMessage(model.contacts.single.key, 'pending');
        await _settle();
        expect(controller.pendingSendTrackingCountForTesting, 2);

        await controller.clearAllHistory();
        expect(model.messagesFor('contact:010203040506'), isEmpty);
        expect(model.threadKeys, isEmpty);
        expect(controller.pendingSendTrackingCountForTesting, 0);
        expect(model.contacts, isNotEmpty);
        expect(model.channels, isNotEmpty);

        transport.emit(<int>[
          PushCode.sendConfirmed,
          ...le32(0x55667788),
          ...le32(42),
        ]);
        await _settle();
        expect(model.messagesFor('contact:010203040506'), isEmpty);
        expect(controller.pendingSendTrackingCountForTesting, 0);
        await controller.disconnect();
      },
    );

    test(
      'clear all history prevents an in-flight response creating tracking',
      () async {
        final model = testModel();
        final controller = RadioController(model);
        final transport = scriptedTransport();
        await controller.attach(transport);
        transport.onSend = (Uint8List frame) {
          // Hold the SENT reply until after the clear to exercise the race.
        };

        model.sendThreadMessage(model.contacts.single.key, 'in flight');
        await _settle();
        await controller.clearAllHistory();
        expect(controller.pendingSendTrackingCountForTesting, 0);
        transport.emit(<int>[0x06, 0, ...le32(0x99887766), ...le32(10000)]);
        await _settle();
        expect(model.messagesFor('contact:010203040506'), isEmpty);
        expect(controller.pendingSendTrackingCountForTesting, 0);
        await controller.disconnect();
      },
    );

    test(
      'attach runs the handshake and fills the model from the radio',
      () async {
        final model = testModel();
        final controller = RadioController(model);
        await controller.attach(scriptedTransport());

        expect(model.connection, RadioConnection.connected);
        expect(model.device!.name, 'Heltec V3');
        expect(model.device!.firmware, 'v1.19.0');
        expect(model.device!.nodeName, 'drifty');
        expect(model.device!.batteryMv, 4150);
        expect(model.device!.storageTotalKb, 2048);
        expect(model.device!.contactCap, 100);
        expect(model.device!.channelSlots, 1);

        final contact = model.contacts.single;
        expect(contact.name, 'drifty');
        // The contact id is the first six bytes of the public key.
        expect(contact.id, '010203040506');

        final channel = model.channels.single;
        expect(channel.name, 'Public');
        expect(channel.hash, inInclusiveRange(0, 255));

        expect(model.messagesFor('channel:0').single.text, 'hello');
        expect(model.radioLink, same(controller));

        await controller.disconnect();
        expect(model.connection, RadioConnection.disconnected);
        expect(model.radioLink, isNull);
      },
    );

    test(
      'sending a direct message becomes sent, then acknowledged on its push',
      () async {
        final model = testModel();
        final controller = RadioController(model);
        final transport = scriptedTransport();
        await controller.attach(transport);

        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.sendTextMessage) {
            transport.emit(<int>[0x06, 0, ...le32(0xAABBCCDD), ...le32(10000)]);
          }
        };

        model.sendThreadMessage('contact:010203040506', 'hi there');
        await _settle();

        var message = model.messagesFor('contact:010203040506').last;
        expect(message.text, 'hi there');
        expect(message.isOutbound, isTrue);
        expect(message.status, MessageStatus.sent);
        expect(message.ackTripTimeMs, isNull);
        // The frame carries the six-byte public key prefix, plain text type 0.
        final sentFrame = transport.sent.last;
        expect(sentFrame[0], Command.sendTextMessage);
        expect(sentFrame[1], 0);
        expect(sentFrame.sublist(7, 13), <int>[1, 2, 3, 4, 5, 6]);

        transport.emit(<int>[
          PushCode.sendConfirmed,
          ...le32(0xAABBCCDD),
          ...le32(123),
        ]);
        await _settle();

        message = model.messagesFor('contact:010203040506').last;
        expect(message.status, MessageStatus.acknowledged);
        expect(message.ackTripTimeMs, 123);
        await controller.disconnect();
      },
    );

    test('a channel send goes out as a channel command', () async {
      final model = testModel();
      final controller = RadioController(model);
      final transport = scriptedTransport();
      await controller.attach(transport);

      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.sendChannelTextMessage) {
          transport.emit(<int>[0x00]);
        }
      };

      model.sendThreadMessage('channel:0', 'hi all');
      await _settle();

      final sentFrame = transport.sent.last;
      expect(sentFrame[0], Command.sendChannelTextMessage);
      expect(sentFrame[1], 0);
      expect(sentFrame[2], 0);
      expect(model.messagesFor('channel:0').last.text, 'hi all');
      expect(model.messagesFor('channel:0').last.status, MessageStatus.sent);
      transport.emit(<int>[
        PushCode.sendConfirmed,
        ...le32(0x11223344),
        ...le32(321),
      ]);
      await _settle();
      final channelMessage = model.messagesFor('channel:0').last;
      expect(channelMessage.status, MessageStatus.sent);
      expect(channelMessage.ackTripTimeMs, isNull);
      await controller.disconnect();
    });

    test(
      'a MSG_WAITING push drains the queue into the right thread and unread',
      () async {
        final model = testModel();
        final controller = RadioController(model);
        final transport = scriptedTransport();
        await controller.attach(transport);
        model.activeThread = null;

        var step = 0;
        transport.onSend = (Uint8List frame) {
          if (frame[0] != Command.syncNextMessage) return;
          step++;
          if (step == 1) {
            transport.emit(<int>[
              0x08,
              0,
              0,
              0,
              ...le32(1700000000),
              ...'anne: hi there'.codeUnits,
            ]);
          } else {
            transport.emit(<int>[0x0A]);
          }
        };

        transport.emit(<int>[PushCode.messagesWaiting]);
        await _settle();

        final message = model.messagesFor('channel:0').last;
        expect(message.text, 'hi there');
        expect(message.senderName, 'anne');
        expect(message.isOutbound, isFalse);
        expect(model.unreadFor('channel:0'), 1);

        // A message arriving into the open thread is not counted unread.
        model.activeThread = 'channel:0';
        await controller.disconnect();
      },
    );

    test('a backgrounded app still notifies for its active thread', () async {
      final model = testModel();
      final notified = <String>[];
      final controller = RadioController(
        model,
        onInboundNotification: (String threadKey, String title, String body) {
          notified.add(threadKey);
        },
      );
      final transport = scriptedTransport();
      await controller.attach(transport);
      model.activeThread = 'channel:0';
      model.setAppActive(false);
      final before = model.unreadFor('channel:0');

      var step = 0;
      transport.onSend = (Uint8List frame) {
        if (frame[0] != Command.syncNextMessage) return;
        step++;
        if (step == 1) {
          transport.emit(channelMessageFrame('from background'));
        } else {
          transport.emit(<int>[0x0A]);
        }
      };
      transport.emit(<int>[PushCode.messagesWaiting]);
      await _settle();

      expect(notified, <String>['channel:0']);
      expect(model.unreadFor('channel:0'), before + 1);
      await controller.disconnect();
    });

    test('the foreground open thread stays silent', () async {
      final model = testModel();
      final notified = <String>[];
      final controller = RadioController(
        model,
        onInboundNotification: (String threadKey, String title, String body) {
          notified.add(threadKey);
        },
      );
      final transport = scriptedTransport();
      await controller.attach(transport);
      model.activeThread = 'channel:0';
      model.setAppActive(true);
      final before = model.unreadFor('channel:0');

      var step = 0;
      transport.onSend = (Uint8List frame) {
        if (frame[0] != Command.syncNextMessage) return;
        step++;
        if (step == 1) {
          transport.emit(channelMessageFrame('already visible'));
        } else {
          transport.emit(<int>[0x0A]);
        }
      };
      transport.emit(<int>[PushCode.messagesWaiting]);
      await _settle();

      expect(notified, isEmpty);
      expect(model.unreadFor('channel:0'), before);
      await controller.disconnect();
    });

    test(
      'a message from an unknown node does not create a contact stub',
      () async {
        final model = testModel();
        final controller = RadioController(model);
        final transport = scriptedTransport();
        await controller.attach(transport);
        final base = transport.onSend!;
        var step = 0;
        transport.onSend = (Uint8List frame) {
          if (frame[0] != Command.syncNextMessage) {
            base(frame);
            return;
          }
          step++;
          if (step == 1) {
            transport.emit(<int>[
              0x07,
              ...List<int>.filled(6, 0xAB),
              0xFF,
              0,
              ...le32(1700000000),
              ...'from nowhere'.codeUnits,
            ]);
          } else {
            transport.emit(<int>[0x0A]);
          }
        };
        transport.emit(<int>[PushCode.messagesWaiting]);
        await _settle();

        const key = 'contact:abababababab';
        expect(model.contactById('abababababab'), isNull);
        expect(model.messagesFor(key).last.text, 'from nowhere');
        expect(
          model.chatList.map((MapEntry<String, ChatMessageView?> e) => e.key),
          contains(key),
        );
        expect(model.displayTitleFor(key), 'Unknown node');
        await controller.disconnect();
      },
    );

    test(
      'a message stamped by a 1970 radio clock gets the receipt time',
      () async {
        final model = testModel();
        final controller = RadioController(model);
        final transport = scriptedTransport();
        await controller.attach(transport);
        final base = transport.onSend!;
        var step = 0;
        transport.onSend = (Uint8List frame) {
          if (frame[0] != Command.syncNextMessage) {
            base(frame);
            return;
          }
          step++;
          if (step == 1) {
            transport.emit(<int>[
              0x08,
              0,
              0,
              0,
              ...le32(100),
              ...'OK - Advert sent'.codeUnits,
            ]);
          } else {
            transport.emit(<int>[0x0A]);
          }
        };
        transport.emit(<int>[PushCode.messagesWaiting]);
        await _settle();

        final message = model.messagesFor('channel:0').last;
        expect(message.text, 'OK - Advert sent');
        expect(message.time.year, greaterThanOrEqualTo(2020));
        await controller.disconnect();
      },
    );

    test('an advert push refreshes only that contact', () async {
      final model = testModel();
      final controller = RadioController(model);
      final transport = scriptedTransport();
      await controller.attach(transport);
      final base = transport.onSend!;
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.getContactByKey) {
          transport.emit(<int>[0x01, ErrorCode.notFound]);
        } else {
          base(frame);
        }
      };
      final contactsBefore = transport.sent
          .where((Uint8List f) => f[0] == Command.getContacts)
          .length;

      transport.emit(<int>[
        PushCode.advert,
        ...List<int>.generate(32, (int i) => i + 1),
      ]);
      await _settle();

      expect(
        transport.sent
            .where((Uint8List f) => f[0] == Command.getContactByKey)
            .length,
        1,
      );
      expect(
        transport.sent
            .where((Uint8List f) => f[0] == Command.getContacts)
            .length,
        contactsBefore,
      );
      await controller.disconnect();
    });

    test(
      'an advert update replaces the contact name in model and store',
      () async {
        sqfliteFfiInit();
        final db = await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: 1,
            onCreate: (Database db, int version) => AppStore.createSchema(db),
          ),
        );
        final store = AppStore(db);
        final model = testModel();
        final controller = RadioController(model, store: store);
        final transport = scriptedTransport();
        await controller.attach(transport);
        final base = transport.onSend!;
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.getContactByKey) {
            transport.emit(namedContactFrame('falroth', lastmod: 100));
          } else {
            base(frame);
          }
        };
        await controller.setContactLocalName('010203040506', 'Alias');

        transport.emit(<int>[
          PushCode.advert,
          ...List<int>.generate(32, (int i) => i + 1),
        ]);
        await _settle();

        expect(model.contactById('010203040506')!.name, 'falroth');
        expect(model.contactById('010203040506')!.displayName, 'Alias');
        expect((await store.loadContacts()).single.name, 'falroth');
        expect((await store.loadContacts()).single.localName, 'Alias');
        await controller.disconnect();
        await store.close();
      },
    );

    test(
      'a NEW_ADVERT push records its snapshot without saving a contact',
      () async {
        final model = testModel();
        final controller = RadioController(model);
        final transport = scriptedTransport();
        await controller.attach(transport);
        final base = transport.onSend!;
        var contactLookups = 0;
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.getContactByKey) contactLookups++;
          base(frame);
        };

        // A NEW_ADVERT is only sent for a node the radio does not store, so
        // its key must differ from the contact the handshake returned.
        final frame = namedContactFrame('falroth', lastmod: 100).toList();
        for (var i = 0; i < 32; i++) {
          frame[1 + i] = 0x40 + i;
        }
        frame[0] = PushCode.newAdvert;
        transport.emit(frame);
        await _settle();

        expect(contactLookups, 0);
        // The radio did not store this node, so it is a heard snapshot, not a
        // radio contact with chat/telemetry tools.
        expect(model.contactById('404142434445'), isNull);
        expect(model.heardNodes.single.name, 'falroth');
        expect(model.heardNodes.single.appObserved, isTrue);
        expect(model.heardNodes.single.radioRetained, isFalse);
        expect(model.heardNodes.single.saved, isFalse);
        await controller.disconnect();
      },
    );

    test('changing the node name broadcasts a zero-hop advert', () async {
      final model = testModel();
      final controller = RadioController(model);
      final transport = scriptedTransport();
      await controller.attach(transport);
      final base = transport.onSend!;
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.setAdvertName ||
            frame[0] == Command.sendSelfAdvert) {
          transport.emit(<int>[0x00]);
        } else {
          base(frame);
        }
      };

      await controller.setAdvertName('goreth');

      expect(
        transport.sent
            .where((Uint8List f) => f[0] == Command.setAdvertName)
            .length,
        1,
      );
      final advert = transport.sent.lastWhere(
        (Uint8List f) => f[0] == Command.sendSelfAdvert,
      );
      expect(advert, <int>[Command.sendSelfAdvert]);
      await controller.disconnect();
    });

    test(
      'editing a contact name persists after the radio stamps lastmod',
      () async {
        sqfliteFfiInit();
        final db = await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: 1,
            onCreate: (Database db, int version) => AppStore.createSchema(db),
          ),
        );
        final store = AppStore(db);
        final model = testModel();
        final controller = RadioController(model, store: store);
        final transport = scriptedTransport();
        await controller.attach(transport);
        final base = transport.onSend!;
        var addPayloadLength = 0;
        var sinceAsked = 0;
        var radioLastmod = 5;
        var updatedName = 'drifty';
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.addUpdateContact) {
            addPayloadLength = frame.length - 1;
            updatedName = 'falroth';
            // Firmware takes lastmod from the frame when the optional field is
            // present; otherwise it stamps its own RTC.
            radioLastmod = frame.length >= 148 ? 5 : 100;
            transport.emit(<int>[0x00]);
          } else if (frame[0] == Command.getContacts) {
            sinceAsked = frame.length >= 5 ? frame[1] : 0;
            transport.emit(<int>[0x02, 1, 0, 0, 0]);
            if (radioLastmod > sinceAsked) {
              transport.emit(
                namedContactFrame(updatedName, lastmod: radioLastmod),
              );
            }
            transport.emit(<int>[0x04, ...le32(radioLastmod)]);
          } else {
            base(frame);
          }
        };
        final contact = model.contactById('010203040506')!;

        await controller.updateContact(
          controller.contactFrameFor(contact, name: 'falroth'),
        );

        expect(addPayloadLength, 143);
        // A write forces a full contact fetch, not a since query.
        expect(sinceAsked, 0);
        expect(model.contactById('010203040506')!.name, 'falroth');
        expect(model.contactById('010203040506')!.advertName, 'drifty');
        expect(model.channelSenderLabel('drifty'), 'falroth');
        expect((await store.loadContacts()).single.name, 'falroth');
        expect((await store.loadContacts()).single.advertName, 'drifty');
        await controller.disconnect();
        await store.close();
      },
    );

    test(
      'refreshContacts asks for contacts newer than the stored lastmod',
      () async {
        sqfliteFfiInit();
        final db = await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: 1,
            onCreate: (Database db, int version) => AppStore.createSchema(db),
          ),
        );
        final store = AppStore(db);
        final model = testModel();
        final controller = RadioController(model, store: store);
        final transport = scriptedTransport();
        await controller.attach(transport);
        Uint8List? sinceFrame;
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.getContacts) {
            sinceFrame = frame;
            transport.emit(<int>[0x02, 1, 0, 0, 0]);
            transport.emit(<int>[0x04, 5, 0, 0, 0]);
          }
        };

        await controller.refreshContacts();

        expect(sinceFrame, isNotNull);
        expect(sinceFrame!.length, 5);
        expect(sinceFrame![1], 5);
        expect(model.contactById('010203040506'), isNotNull);
        await controller.disconnect();
        await store.close();
      },
    );

    test(
      'reconnecting to the same radio fetches contacts incrementally',
      () async {
        sqfliteFfiInit();
        final db = await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: 1,
            onCreate: (Database db, int version) => AppStore.createSchema(db),
          ),
        );
        final store = AppStore(db);
        final first = RadioController(testModel(), store: store);
        await first.attach(scriptedTransport());
        await first.disconnect();

        final second = RadioController(testModel(), store: store);
        final transport = scriptedTransport();
        final base = transport.onSend!;
        Uint8List? sinceFrame;
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.getContacts) {
            sinceFrame = frame;
            transport.emit(<int>[0x02, 1, 0, 0, 0]);
            transport.emit(<int>[0x04, 5, 0, 0, 0]);
          } else {
            base(frame);
          }
        };
        await second.attach(transport);

        expect(sinceFrame, isNotNull);
        expect(sinceFrame!.length, 5);
        expect(sinceFrame![1], 5);
        expect(second.model.contactById('010203040506'), isNotNull);
        await second.disconnect();
        await store.close();
      },
    );

    test('a changed channel secret clears the slot history', () async {
      final model = testModel();
      final controller = RadioController(model);
      final transport = scriptedTransport();
      await controller.attach(transport);
      expect(model.messagesFor('channel:0'), isNotEmpty);

      var saved = false;
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.setChannel) {
          saved = true;
          transport.emit(<int>[0x00]);
        } else if (frame[0] == Command.getChannel && frame[1] == 0) {
          transport.emit(
            channelInfoFrame(
              0,
              'Public',
              List<int>.filled(16, saved ? 0x22 : 0x11),
            ),
          );
        } else {
          transport.emit(<int>[0x01, ErrorCode.unsupportedCommand]);
        }
      };

      await controller.saveChannel(
        index: 0,
        name: 'Public',
        secret: List<int>.filled(16, 0x22),
      );
      expect(model.messagesFor('channel:0'), isEmpty);
      await controller.disconnect();
    });

    test('a channel rename with the same secret keeps its history', () async {
      final model = testModel();
      final controller = RadioController(model);
      final transport = scriptedTransport();
      await controller.attach(transport);

      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.setChannel) {
          transport.emit(<int>[0x00]);
        } else if (frame[0] == Command.getChannel && frame[1] == 0) {
          transport.emit(
            channelInfoFrame(0, 'Renamed', List<int>.filled(16, 0x11)),
          );
        } else {
          transport.emit(<int>[0x01, ErrorCode.unsupportedCommand]);
        }
      };

      await controller.saveChannel(
        index: 0,
        name: 'Renamed',
        secret: List<int>.filled(16, 0x11),
      );
      expect(model.messagesFor('channel:0'), isNotEmpty);
      await controller.disconnect();
    });

    test(
      'connecting a different radio archives and clears the old history',
      () async {
        final dir = Directory.systemTemp.createTempSync(
          'meshbase_radio_switch_',
        );
        addTearDown(() => dir.deleteSync(recursive: true));
        final path = p.join(dir.path, 'meshbase.db');
        final db = await databaseFactoryFfi.openDatabase(
          path,
          options: OpenDatabaseOptions(
            version: AppStore.schemaVersion,
            onCreate: (Database db, int version) => AppStore.createSchema(db),
          ),
        );
        final store = AppStore(db, databasePath: path);
        await store.saveDevice(
          RadioDevice(
            name: 'Old radio',
            firmware: 'v1.19.0',
            nodeName: 'old',
            publicKeyHex: 'aa' * 32,
            channelSlots: 1,
            contactCap: 100,
            freqKhz: 867200,
            bwHz: 62500,
            sf: 7,
            cr: 5,
            txPowerDbm: 22,
            batteryMv: 4100,
            storageUsedKb: 1,
            storageTotalKb: 2048,
            pathHashMode: 0,
          ),
        );
        await store.insertMessage(
          'channel:0',
          ChatMessageView(
            id: 'old-radio-message',
            text: 'from the old radio',
            isOutbound: false,
            time: DateTime(2026, 1, 1),
          ),
        );

        final controller = RadioController(testModel(), store: store);
        await controller.attach(scriptedTransport());

        final texts = (await store.loadThreads())['channel:0']!
            .map((ChatMessageView m) => m.text)
            .toList();
        expect(texts, isNot(contains('from the old radio')));
        expect(texts, contains('hello'));
        expect(
          dir.listSync().whereType<File>().any(
            (File f) => p.basename(f.path).startsWith('meshbase-radio-'),
          ),
          isTrue,
        );
        await controller.disconnect();
        await store.close();
      },
    );

    test(
      'one store failure during a drain does not drop later messages',
      () async {
        sqfliteFfiInit();
        final db = await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: 1,
            onCreate: (Database db, int version) => AppStore.createSchema(db),
          ),
        );
        final store = FailingStore(db, failText: 'first');
        final model = testModel();
        final controller = RadioController(model, store: store);
        final transport = scriptedTransport();
        await controller.attach(transport);

        final base = transport.onSend!;
        var step = 0;
        transport.onSend = (Uint8List frame) {
          if (frame[0] != Command.syncNextMessage) {
            base(frame);
            return;
          }
          step++;
          if (step == 1) {
            transport.emit(channelMessageFrame('first'));
          } else if (step == 2) {
            transport.emit(channelMessageFrame('second'));
          } else {
            transport.emit(<int>[0x0A]);
          }
        };
        transport.emit(<int>[PushCode.messagesWaiting]);
        await _settle();

        final texts = model
            .messagesFor('channel:0')
            .map((ChatMessageView m) => m.text)
            .toList();
        expect(texts, containsAll(<String>['first', 'second']));
        expect(
          (await store.loadThreads())['channel:0']!
              .map((ChatMessageView m) => m.text)
              .toList(),
          contains('second'),
        );
        await controller.disconnect();
        await store.close();
      },
    );

    test(
      'attach persists to the store and restore reloads it on restart',
      () async {
        sqfliteFfiInit();
        final db = await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: 1,
            onCreate: (Database db, int version) => AppStore.createSchema(db),
          ),
        );
        final store = AppStore(db);

        final model = testModel();
        final controller = RadioController(model, store: store);
        await controller.attach(scriptedTransport());
        await controller.setChatTextSize(ChatTextSize.large);
        expect((await store.loadChatTextSize()), ChatTextSize.large);

        expect((await store.loadDevice())!.name, 'Heltec V3');
        expect((await store.loadContacts()).single.name, 'drifty');
        expect((await store.loadChannels()).single.name, 'Public');
        expect((await store.loadThreads())['channel:0']!.single.text, 'hello');
        await controller.disconnect();

        // Simulate an app restart: new model and controller over the same db.
        final restartedModel = testModel();
        final restarted = RadioController(restartedModel, store: store);
        final restored = await restarted.restore();

        expect(restored, isTrue);
        expect(restartedModel.connection, RadioConnection.disconnected);
        expect(restartedModel.device!.name, 'Heltec V3');
        expect(restartedModel.contacts.single.name, 'drifty');
        expect(restartedModel.messagesFor('channel:0').single.text, 'hello');
        expect(restartedModel.unreadFor('channel:0'), 1);
        expect(restartedModel.chatTextSize, ChatTextSize.large);

        await store.close();
      },
    );

    test('chat text size persists through the controller, loads on attach and '
        'falls back to Default when its stored value is corrupt', () async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (Database db, int version) => AppStore.createSchema(db),
        ),
      );
      final store = AppStore(db);
      final controller = RadioController(AppModel(), store: store);
      expect(controller.model.chatTextSize, ChatTextSize.defaultSize);

      await controller.setChatTextSize(ChatTextSize.extraLarge);
      expect(controller.model.chatTextSize, ChatTextSize.extraLarge);
      expect(await store.loadChatTextSize(), ChatTextSize.extraLarge);

      final attachedModel = AppModel();
      final attached = RadioController(attachedModel, store: store);
      await attached.attach(scriptedTransport());
      expect(attachedModel.chatTextSize, ChatTextSize.extraLarge);
      await attached.disconnect();

      await db.insert('meta', <String, Object?>{
        'key': 'chatTextSize',
        'value': 'garbled',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      final fallbackModel = AppModel();
      final fallback = RadioController(fallbackModel, store: store);
      expect(await fallback.restore(), isTrue);
      expect(fallbackModel.chatTextSize, ChatTextSize.defaultSize);
      await store.close();
    });

    test('an outbound send and its push confirmation are persisted', () async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (Database db, int version) => AppStore.createSchema(db),
        ),
      );
      final store = AppStore(db);
      final model = testModel();
      final controller = RadioController(model, store: store);
      final transport = scriptedTransport();
      await controller.attach(transport);

      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.sendTextMessage) {
          transport.emit(<int>[0x06, 0, ...le32(0x11223344), ...le32(10000)]);
        }
      };

      model.sendThreadMessage('contact:010203040506', 'persisted');
      await _settle();
      expect(
        (await store.loadThreads())['contact:010203040506']!.last.status,
        MessageStatus.sent,
      );
      expect(
        (await store.loadThreads())['contact:010203040506']!.last.ackTripTimeMs,
        isNull,
      );

      transport.emit(<int>[
        PushCode.sendConfirmed,
        ...le32(0x11223344),
        ...le32(50),
      ]);
      await _settle();
      expect(
        (await store.loadThreads())['contact:010203040506']!.last.status,
        MessageStatus.acknowledged,
      );
      final acked = model.messagesFor('contact:010203040506').last;
      expect(acked.ackTripTimeMs, 50);
      expect(
        (await store.loadThreads())['contact:010203040506']!.last.ackTripTimeMs,
        50,
      );

      await controller.disconnect();
      await store.close();
    });

    test(
      'a late ACK after the timeout upgrades failed to acknowledged',
      () async {
        final model = testModel();
        final controller = RadioController(model);
        final transport = scriptedTransport();
        await controller.attach(transport);
        // The handshake's channel-data frame takes the radio-derived inbound
        // id (resets per attach); a contact frame keeps its wire id. This
        // direct message must not reuse that id, or its SENT is dropped.
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.sendChannelData) {
            transport.emit(<int>[0x12, 0]);
          } else if (frame[0] == Command.sendTextMessage) {
            transport.emit(<int>[0x06, 0, ...le32(0xCAFEBABE), ...le32(20)]);
          }
        };

        model.sendThreadMessage('contact:010203040506', 'late ack');
        await Future<void>.delayed(const Duration(milliseconds: 120));
        expect(
          model.messagesFor('contact:010203040506').last.status,
          MessageStatus.unconfirmed,
        );

        transport.emit(<int>[
          PushCode.sendConfirmed,
          ...le32(0xCAFEBABE),
          ...le32(0),
        ]);
        await _settle();

        expect(
          model.messagesFor('contact:010203040506').last.status,
          MessageStatus.acknowledged,
        );
        expect(model.messagesFor('contact:010203040506').last.ackTripTimeMs, 0);
        await controller.disconnect();
      },
    );

    test(
      'a zero timeout estimate falls back instead of failing at once',
      () async {
        final model = testModel();
        final controller = RadioController(model);
        final transport = scriptedTransport();
        await controller.attach(transport);
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.sendTextMessage) {
            transport.emit(<int>[0x06, 0, ...le32(0x12345678), ...le32(0)]);
          }
        };

        model.sendThreadMessage('contact:010203040506', 'still waiting');
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(
          model.messagesFor('contact:010203040506').last.status,
          MessageStatus.sent,
        );
        await controller.disconnect();
      },
    );

    test('losing the link marks sent messages failed', () async {
      final model = testModel();
      final controller = RadioController(model);
      final transport = scriptedTransport();
      await controller.attach(transport);
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.sendTextMessage) {
          transport.emit(<int>[0x06, 0, ...le32(0x87654321), ...le32(10000)]);
        }
      };

      model.sendThreadMessage('contact:010203040506', 'in flight');
      await _settle();
      expect(
        model.messagesFor('contact:010203040506').last.status,
        MessageStatus.sent,
      );

      await transport.close();
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(
        model.messagesFor('contact:010203040506').last.status,
        MessageStatus.unconfirmed,
      );
    });

    test('a sent channel message stays sent across a disconnect', () async {
      final model = testModel();
      final controller = RadioController(model);
      final transport = scriptedTransport();
      await controller.attach(transport);
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.sendChannelTextMessage) {
          transport.emit(<int>[0x00]);
        }
      };

      model.sendThreadMessage('channel:0', 'already on the air');
      await _settle();
      expect(model.messagesFor('channel:0').last.status, MessageStatus.sent);

      await controller.disconnect();
      expect(model.messagesFor('channel:0').last.status, MessageStatus.sent);
    });

    test(
      'inbound messages from a later launch do not collide with old rows',
      () async {
        sqfliteFfiInit();
        final db = await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: 1,
            onCreate: (Database db, int version) => AppStore.createSchema(db),
          ),
        );
        final store = AppStore(db);
        final first = RadioController(testModel(), store: store);
        await first.attach(scriptedTransport());
        await first.disconnect();

        final second = RadioController(testModel(), store: store);
        await second.attach(scriptedTransport(channelText: 'second launch'));
        expect(
          (await store.loadThreads())['channel:0']!
              .map((ChatMessageView m) => m.text)
              .toList(),
          <String>['hello', 'second launch'],
        );
        await second.disconnect();
        await store.close();
      },
    );

    test('attach restores a room login from HAS_CONNECTION', () async {
      final pubkey = List<int>.generate(32, (int i) => i + 1);
      final roomContact = contactFrameFor(pubkey, name: 'cabin', lastmod: 5);
      final model = AppModel();
      final controller = RadioController(model);
      final transport = scriptedTransport(contact: roomContact);
      final base = transport.onSend!;
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.hasConnection) {
          transport.emit(<int>[0x00]);
        } else {
          base(frame);
        }
      };
      await controller.attach(transport);

      expect(model.contacts.single.type, ContactType.roomServer);
      // Restored logins are keyed by the full 32-byte public key; the
      // contact id/prefix is resolved to it, not trusted on its own.
      final fullKey = hexOf(pubkey);
      expect(controller.isLoggedIn(fullKey), isTrue);
      expect(controller.isLoggedIn('010203040506'), isTrue);
      // A prefix that is not the start of the node's full key is not a login,
      // even though its 6 bytes are.
      expect(controller.isLoggedIn('0102030405ff'), isFalse);

      await controller.disconnect();
    });

    test(
      'a room without HAS_CONNECTION fails login restore silently',
      () async {
        final pubkey = List<int>.generate(32, (int i) => i + 1);
        final roomContact = <int>[
          0x03,
          ...pubkey,
          3,
          0,
          0xFF,
          ...List<int>.filled(64, 0),
          ...padded('cabin', 32),
          ...le32(5),
          ...le32(0),
          ...le32(0),
          ...le32(5),
        ];
        final model = AppModel();
        final controller = RadioController(model);
        final transport = scriptedTransport(contact: roomContact);
        final base = transport.onSend!;
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.hasConnection) {
            transport.emit(<int>[0x01, ErrorCode.notFound]);
          } else {
            base(frame);
          }
        };
        await controller.attach(transport);

        expect(model.connection, RadioConnection.connected);
        expect(controller.isLoggedIn('010203040506'), isFalse);

        await controller.disconnect();
      },
    );

    /// A transport whose `CMD_GET_CONTACTS` answers [contacts] one CONTACT
    /// frame per contact, framed by CONTACTS_START (0x04) and CONTACTS_END
    /// (0x05), and which acknowledges contact writes and removals. Other
    /// commands go to [scriptedTransport]. `HAS_CONNECTION` answers "yes"
    /// while [hasConnection] returns true.
    FakeTransport contactsTransport(
      List<List<int>> contacts, {
      bool Function()? hasConnection,
    }) {
      final transport = scriptedTransport();
      final base = transport.onSend!;
      transport.onSend = (Uint8List frame) {
        switch (frame[0]) {
          case Command.getContacts:
            // CONTACTS_START 0x02 with the last-frame flag in its length byte,
            // one CONTACT 0x03 frame each, then CONTACTS_END 0x04.
            transport.emit(<int>[0x02, 0, 0]);
            for (final contact in contacts) {
              transport.emit(contact);
            }
            transport.emit(<int>[0x04]);
          case Command.addUpdateContact:
          case Command.removeContact:
            transport.emit(<int>[0x00]);
          case Command.hasConnection:
            transport.emit(
              (hasConnection?.call() ?? false)
                  ? <int>[0x00]
                  : <int>[0x01, ErrorCode.notFound],
            );
          default:
            base(frame);
        }
      };
      return transport;
    }

    test('a channel frame with a CLI text type stays plain channel history and '
        'never enters a contact transcript', () async {
      final pubkey = List<int>.generate(32, (int i) => i + 1);
      final model = AppModel();
      final controller = RadioController(model);
      final transport = contactsTransport(<List<int>>[
        contactFrameFor(pubkey, name: 'room server'),
      ]);
      await controller.attach(transport);
      final contact = model.contacts.single;
      expect(contact.type, ContactType.roomServer);
      // Log in so the contact's CLI transcript is unlocked; the frame below
      // must still not reach it.
      final base = transport.onSend!;
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.sendLogin) {
          transport.emit(<int>[0x06, 0, ...le32(0x55), ...le32(1000)]);
          transport.emit(<int>[
            PushCode.loginSuccess,
            1,
            ...pubkey.sublist(0, 6),
            ...le32(0),
            1,
            1,
          ]);
        } else {
          base(frame);
        }
      };
      await controller.login(pubkey: pubkey, password: 'pw');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.isLoggedIn(contact.publicKeyHex), isTrue);

      for (final textType in <int>[1, 3]) {
        var step = 0;
        transport.onSend = (Uint8List frame) {
          if (frame[0] != Command.syncNextMessage) return;
          step++;
          if (step == 1) {
            transport.emit(
              channelMessageFrameWithTextType(
                textType,
                '${contact.name}: relay ${textType == 1 ? 'data' : 'cmd'}',
              ),
            );
          } else {
            transport.emit(<int>[0x0A]);
          }
        };
        transport.emit(<int>[PushCode.messagesWaiting]);
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      final channel = model.messagesFor('channel:0');
      // The handshake's own drained channel message plus the two above.
      expect(channel, hasLength(3));
      expect(channel.last, isNot(same(channel.first)));
      expect(channel.every((ChatMessageView m) => m.txtType == 0), isTrue);
      expect(channel.map((ChatMessageView m) => m.text).toList(), <String>[
        'hello',
        'relay data',
        'relay cmd',
      ]);
      // The two peer-chosen types (CLI data 1, CLI command 3) are stored as
      // plain channel text, not carried through as CLI semantics.
      expect(channel[1].txtType, 0);
      expect(channel[2].txtType, 0);
      // Nothing was filed under the contact's CLI transcript or chat.
      expect(model.messagesFor('cli:${contact.id}'), isEmpty);
      expect(model.messagesFor(contact.key), isEmpty);
      await controller.disconnect();
    });

    test('a login push marks only the contact whose full key starts with the '
        'prefix', () async {
      final keyA = List<int>.generate(32, (int i) => i + 1);
      final keyB = <int>[
        ...keyA.sublist(0, 6),
        ...List<int>.generate(26, (int i) => 0x80 + i),
      ];
      final model = AppModel();
      final controller = RadioController(model);
      // A (type 3, room server) is asked for HAS_CONNECTION and says no; B
      // is a plain chat contact, so no restore can make either logged in.
      final transport = contactsTransport(<List<int>>[
        contactFrameFor(keyA, name: 'room a'),
        contactFrameFor(keyB, name: 'room b'),
      ]);
      await controller.attach(transport);
      // Type A as a room server and B as a chat: contact type is not what is
      // under test, only the full-key identity behind a 6-byte prefix.
      final roster = model.contacts;
      expect(roster, hasLength(2));
      final base = transport.onSend!;
      var pushLogin = false;
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.sendLogin) {
          transport.emit(<int>[0x06, 0, ...le32(0x55), ...le32(1000)]);
          if (pushLogin) {
            transport.emit(<int>[
              PushCode.loginSuccess,
              1,
              ...frame.sublist(1, 7),
              ...le32(0),
              1,
              1,
            ]);
          }
        } else {
          base(frame);
        }
      };
      // Both contacts are in the model, sharing the 6-byte prefix. The room
      // is type 3, so HAS_CONNECTION is asked for both and says no.
      expect(model.contacts, hasLength(2));
      expect(model.contacts.first.id, hexOf(keyA).substring(0, 12));
      pushLogin = true;
      await controller.login(pubkey: keyA, password: 'pw');
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Two contacts share the 6-byte prefix: the radio's prefix-only push
      // cannot identify one, so neither is marked logged in.
      expect(controller.isLoggedIn(hexOf(keyA)), isFalse);
      expect(controller.isLoggedIn(hexOf(keyB)), isFalse);
      expect(controller.isLoggedIn(hexOf(keyA).substring(0, 12)), isFalse);

      // Once one of the two is removed the radio's prefix no longer faces two
      // candidates, and the same push is resolved to the remaining contact's
      // full key; the removed contact's entry is gone.
      await controller.removeContact(bytesFromHex(hexOf(keyA)));
      // The fake radio's roster is fixed: its post-removal refresh still
      // lists both, but the removed key's login entry is already dropped.
      expect(controller.isLoggedIn(hexOf(keyA)), isFalse);
      // The fake radio re-listed its fixed roster (both entries) during the
      // post-removal refresh; the radio's own table no longer holds A. Put
      // the model in the state the next contacts sync would bring it to.
      expect(model.contacts, isNotEmpty);
      model.replaceContacts(<ContactView>[
        ContactView(
          id: hexOf(keyB).substring(0, 12),
          name: 'b',
          type: ContactType.chat,
          publicKeyHex: hexOf(keyB),
        ),
      ]);
      expect(model.contacts.single.id, hexOf(keyB).substring(0, 12));
      await controller.login(pubkey: keyA, password: 'pw');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.isLoggedIn(hexOf(keyB)), isTrue);
      expect(controller.isLoggedIn(hexOf(keyB).substring(0, 12)), isTrue);
      expect(controller.isLoggedIn(hexOf(keyA)), isFalse);

      // A push whose prefix matches no contact marks nobody.
      final unknown = List<int>.generate(32, (int i) => 0x40 + i);
      pushLogin = true;
      await controller.login(pubkey: unknown, password: 'pw');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.isLoggedIn(hexOf(unknown)), isFalse);
      expect(controller.isLoggedIn(hexOf(keyB)), isTrue);
      await controller.disconnect();
    });

    test('removing a contact drops its restored login', () async {
      final pubkey = List<int>.generate(32, (int i) => i + 1);
      final model = AppModel();
      final controller = RadioController(model);
      final transport = contactsTransport(<List<int>>[
        contactFrameFor(pubkey, name: 'room'),
      ]);
      final base = transport.onSend!;
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.hasConnection) {
          transport.emit(<int>[0x00]);
        } else {
          base(frame);
        }
      };
      await controller.attach(transport);
      final fullKey = hexOf(pubkey);
      expect(controller.isLoggedIn(fullKey), isTrue);

      await controller.removeContact(bytesFromHex(hexOf(pubkey)));
      // The removed contact's login entry is dropped.
      expect(controller.isLoggedIn(fullKey), isFalse);
      expect(controller.isLoggedIn(hexOf(pubkey.sublist(0, 6))), isFalse);
      await controller.disconnect();
    });
  });
}
