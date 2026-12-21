import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';
import 'radio_controller_test.dart' show scriptedTransport;

void main() {
  sqfliteFfiInit();
  late Database db;
  late AppStore store;
  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await AppStore.createSchema(db);
    store = AppStore(db);
  });
  tearDown(() => store.close());
  test('comparison picker restricts options to the selected radio and excludes this node', () async {
    final bytes = Uint8List.fromList([1, 103, 0, 42]);
    for (final id in ['r', 'peer', 'self']) {
      await store.recordTelemetry('r', id, 10, bytes);
    }
    await store.recordTelemetry('other', 'otherPeer', 20, bytes);
    final peers = await store.telemetryPeers('r', 'self');
    expect(peers.keys, unorderedEquals(['r', 'peer']));
    expect(peers['r'], contains('This radio'));
  });
  test(
    'shorter retention trims only this node and limits future writes',
    () async {
      final bytes = Uint8List.fromList([1, 103, 2, 38]);
      for (var i = 0; i < 30; i++) {
        await store.recordTelemetry('r', 'node', i, bytes);
        await store.recordTelemetry('r', 'peer', i, bytes);
      }
      await store.setTelemetryRetention('r', 'node', 25);
      expect((await store.loadTelemetry('r', 'node')).length, 25);
      await store.recordTelemetry('r', 'node', 30, bytes);
      final history = await store.loadTelemetry('r', 'node');
      expect(history.last.time.millisecondsSinceEpoch, 6);
      expect((await store.loadTelemetry('r', 'peer')).length, 30);
      expect(await store.telemetryRetention('r', 'node'), 25);
      expect(await store.telemetryRetention('other', 'node'), 250);
      await expectLater(
        store.setTelemetryRetention('r', 'node', 0),
        throwsArgumentError,
      );
    },
  );
  test(
    'migration preserves existing metadata and adds scoped bounded history',
    () async {
      await db.execute('DROP TABLE telemetry');
      await db.execute('ALTER TABLE messages DROP COLUMN wire_timestamp');
      await db.insert('meta', {'key': 'test', 'value': 'kept'});
      await AppStore.migrate(db, 8, AppStore.schemaVersion);
      expect((await db.query('meta')).single['value'], 'kept');
      // LPP temperature 55 C from the protocol test fixture.
      final bytes = Uint8List.fromList([1, 103, 0x02, 0x26]);
      for (var i = 0; i <= AppStore.telemetryLimit; i++) {
        await store.recordTelemetry('radio', 'peer', i, bytes);
      }
      final readings = await AppStore(db).loadTelemetry('radio', 'peer');
      expect(readings.length, AppStore.telemetryLimit);
      expect(readings.last.time.millisecondsSinceEpoch, 1);
      expect(readings.first.entries.single.values.single, 55);
      expect(await store.loadTelemetry('other', 'peer'), isEmpty);
      expect(await store.loadTelemetry('radio', 'other'), isEmpty);
      await store.recordTelemetry('radio', 'other', 1, bytes);
      await store.clearTelemetry('radio', 'peer');
      expect(await store.loadTelemetry('radio', 'peer'), isEmpty);
      expect(await store.loadTelemetry('radio', 'other'), hasLength(1));
      await store.archiveRadioData('radio');
      expect(await store.loadTelemetry('radio', 'other'), isEmpty);
    },
  );
  test('peer and self pushes persist separately, unknown and malformed readings do not', () async {
    final model = testModel();
    final controller = RadioController(model, store: store);
    final transport = scriptedTransport();
    await controller.attach(transport);
    final radio = model.device!.publicKeyHex;
    final peer = model.contacts
        .firstWhere((c) => c.publicKeyHex.startsWith('010203040506'))
        .publicKeyHex;
    for (final prefix in [peer, radio, 'aaaaaaaaaaaa']) {
      final event = controller.events.firstWhere((e) => e is TelemetryReceived);
      transport.emit([
        PushCode.telemetryResponse,
        0,
        ...bytesFromHex(prefix.substring(0, 12)),
        1,
        103,
        0x02,
        0x26,
      ]);
      await event.timeout(const Duration(seconds: 2));
    }
    final bad = controller.events.firstWhere((e) => e is TelemetryReceived);
    transport.emit([
      PushCode.telemetryResponse,
      0,
      ...bytesFromHex(peer.substring(0, 12)),
      1,
      103,
      0x02,
    ]);
    await bad.timeout(const Duration(seconds: 2));
    expect(await store.loadTelemetry(radio, peer), hasLength(1));
    expect(await store.loadTelemetry(radio, radio), hasLength(1));
    expect(await db.query('telemetry'), hasLength(2));
    await controller.disconnect();
  });
}
