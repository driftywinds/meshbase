import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/heard_node.dart';
import 'package:meshbase/core/node_watchlist.dart';
import 'package:meshbase/core/notifications.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'radio_controller_test.dart' show le32, padded, scriptedTransport;

/// The radio identity `scriptedTransport`'s SELF_INFO reports (bytes 0x10..0x2f).
const String _radio =
    '101112131415161718191a1b1c1d1e1f'
    '202122232425262728292a2b2c2d2e2f';
const String _oldRadio =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const String _keyB =
    '2222222222222222222222222222222222222222222222222222222222222222';
const String _keyC =
    '3333333333333333333333333333333333333333333333333333333333333333';

List<int> _pubkey(String hex) => <int>[
  for (var i = 0; i + 1 < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
];

List<int> _contactFrame({
  String pubkeyHex = _keyC,
  String name = 'Falroth',
  int type = 1,
  int lastAdvert = 500,
  int lastmod = 900,
  int latE6 = 0,
  int lonE6 = 0,
  int outPathLen = 0xFF,
}) => <int>[
  0x03,
  ..._pubkey(pubkeyHex),
  type,
  0,
  outPathLen,
  ...List<int>.filled(64, 0),
  ...padded(name, 32),
  ...le32(lastAdvert),
  ...le32(latE6),
  ...le32(lonE6),
  ...le32(lastmod),
];

List<int> _newAdvertFrame({
  String pubkeyHex = _keyB,
  String name = 'Snapshot node',
  int type = 1,
  int lastAdvert = 700,
  int lastmod = 1234,
  int latE6 = 0,
  int lonE6 = 0,
  int outPathLen = 0xFF,
}) {
  final frame = _contactFrame(
    pubkeyHex: pubkeyHex,
    name: name,
    type: type,
    lastAdvert: lastAdvert,
    lastmod: lastmod,
    latE6: latE6,
    lonE6: lonE6,
    outPathLen: outPathLen,
  );
  frame[0] = PushCode.newAdvert;
  return frame;
}

Future<void> _settle([int milliseconds = 60]) =>
    Future<void>.delayed(Duration(milliseconds: milliseconds));

void main() {
  sqfliteFfiInit();

  late Database db;
  late AppStore store;

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppStore.schemaVersion,
        onCreate: (Database db, int version) => AppStore.createSchema(db),
      ),
    );
    store = AppStore(db);
  });

  tearDown(() async {
    await store.close();
  });

  group('heard capture from advert pushes', () {
    test(
      'watch alerts require a live advert and deduplicate hidden previews',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final events = <Map<Object?, Object?>>[];
        ChatNotifications.ensureHandler();
        messenger.setMockMethodCallHandler(ChatNotifications.channel, (
          call,
        ) async {
          if (call.method == 'notify')
            events.add(call.arguments as Map<Object?, Object?>);
          return null;
        });
        addTearDown(() {
          messenger.setMockMethodCallHandler(ChatNotifications.channel, null);
          ChatNotifications.hidePreviews = false;
        });
        await store.watchlist.set(_radio, _keyC, alerts: true);
        await store.watchlist.set(_radio, _keyB, alerts: true);
        final controller = RadioController(AppModel(), store: store);
        final transport = scriptedTransport(contact: _contactFrame());
        await controller.attach(transport);
        addTearDown(controller.disconnect);
        ChatNotifications.hidePreviews = true;
        expect(events, isEmpty);
        transport.emit(_newAdvertFrame());
        transport.emit(_newAdvertFrame());
        for (var i = 0; i < 20 && events.isEmpty; i++) {
          await _settle(30);
        }
        await _settle();
        expect(
          events.single['threadKey'],
          NodeWatchlist.notificationId(_radio),
        );
        expect(events.single['body'], 'Preview hidden');
        expect(events.single['hidePreviews'], true);
        expect(events.single.containsKey('replyIdentity'), false);
      },
    );
    test(
      'NEW_ADVERT stores the full snapshot without saving a contact',
      () async {
        final model = AppModel();
        final controller = RadioController(model, store: store);
        final transport = scriptedTransport(
          contact: _contactFrame(name: 'Manual', lastAdvert: 0, lastmod: 0),
        );
        await controller.attach(transport);
        expect(model.heardNodes, isEmpty);
        expect(model.contacts, hasLength(1));

        final events = <RadioEvent>[];
        final sub = controller.events.listen(events.add);
        transport.emit(
          _newAdvertFrame(
            name: 'Snapshot node',
            type: 2,
            lastAdvert: 700,
            lastmod: 1234,
            latE6: 1000,
            lonE6: 2000,
          ),
        );
        await _settle();
        await sub.cancel();

        expect(events.whereType<AdvertReceived>().single.isNew, isTrue);
        // The radio did not store it: it is not a radio contact.
        expect(model.contactById(_keyB.substring(0, 12)), isNull);
        expect(model.contacts, hasLength(1));
        expect(model.heardNodes, hasLength(1));
        final node = model.heardNodes.single;
        expect(node.radioId, _radio);
        expect(node.publicKeyHex, _keyB);
        expect(node.name, 'Snapshot node');
        expect(node.type, ContactType.repeater);
        expect(node.advertTimestamp, 700);
        expect(node.lastmod, 1234);
        expect(node.latE6, 1000);
        expect(node.lonE6, 2000);
        expect(node.appObserved, isTrue);
        expect(node.radioRetained, isFalse);
        expect(node.saved, isFalse);
        expect(node.firstObservedAt, greaterThan(0));
        expect(node.lastObservedAt, node.firstObservedAt);
        expect(node.inPathHex, isNull);
        expect(node.canAddToContacts, isTrue);

        final stored = await store.loadHeardNodes(_radio);
        expect(stored, hasLength(1));
        expect(stored.single.name, 'Snapshot node');
        expect(stored.single.type, ContactType.repeater);
        expect(stored.single.advertTimestamp, 700);
        expect(stored.single.lastmod, 1234);
        expect(stored.single.latE6, 1000);
        expect(stored.single.lonE6, 2000);
        expect(stored.single.appObserved, isTrue);
        expect(stored.single.radioRetained, isFalse);
        expect(stored.single.saved, isFalse);
        expect(await store.loadContacts(), hasLength(1));
        await controller.disconnect();
      },
    );

    test('an empty NEW_ADVERT name is not a complete snapshot', () async {
      final model = AppModel();
      final controller = RadioController(model, store: store);
      final transport = scriptedTransport(
        contact: _contactFrame(name: 'Manual', lastAdvert: 0, lastmod: 0),
      );
      await controller.attach(transport);
      transport.emit(_newAdvertFrame(name: '', type: 1, lastAdvert: 700));
      await _settle();

      final node = model.heardNodes.single;
      expect(node.name, isEmpty);
      expect(node.hasSnapshot, isFalse);
      expect(node.canAddToContacts, isFalse);
      expect(node.displayName, 'Unknown node');
      await controller.disconnect();
    });

    test(
      'ordinary ADVERT with a failed lookup still records the observation',
      () async {
        final model = AppModel();
        final controller = RadioController(model, store: store);
        final transport = scriptedTransport(
          contact: _contactFrame(name: 'Manual', lastAdvert: 0, lastmod: 0),
        );
        await controller.attach(transport);
        final base = transport.onSend!;
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.getContactByKey) {
            transport.emit(<int>[0x01, ErrorCode.notFound]);
          } else {
            base(frame);
          }
        };

        transport.emit(<int>[PushCode.advert, ..._pubkey(_keyB)]);
        await _settle();

        expect(
          transport.sent.where(
            (Uint8List f) => f[0] == Command.getContactByKey,
          ),
          hasLength(1),
        );
        expect(model.contactById(_keyB.substring(0, 12)), isNull);
        final node = model.heardNodes.single;
        expect(node.publicKeyHex, _keyB);
        expect(node.name, '');
        expect(node.type, ContactType.unknown);
        expect(node.appObserved, isTrue);
        expect(node.radioRetained, isFalse);
        expect(node.saved, isFalse);
        expect(node.hasSnapshot, isFalse);
        expect(node.canAddToContacts, isFalse);
        expect(node.advertTimestamp, 0);
        expect(node.lastmod, 0);
        expect(node.lastObservedAt, greaterThan(0));

        final stored = (await store.loadHeardNodes(_radio)).single;
        expect(stored.publicKeyHex, _keyB);
        expect(stored.name, '');
        expect(stored.appObserved, isTrue);
        expect(stored.lastObservedAt, node.lastObservedAt);
        await controller.disconnect();
      },
    );

    test(
      'ordinary ADVERT with a successful lookup enriches the same row',
      () async {
        final model = AppModel();
        final controller = RadioController(model, store: store);
        final transport = scriptedTransport(
          contact: _contactFrame(name: 'Manual', lastAdvert: 0, lastmod: 0),
        );
        await controller.attach(transport);
        final base = transport.onSend!;
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.getContactByKey) {
            transport.emit(
              _contactFrame(
                pubkeyHex: _keyB,
                name: 'Fetched node',
                type: 2,
                lastAdvert: 700,
                lastmod: 4321,
                latE6: 1000,
                lonE6: -2000,
              ),
            );
          } else {
            base(frame);
          }
        };

        transport.emit(<int>[PushCode.advert, ..._pubkey(_keyB)]);
        await _settle();

        expect(model.heardNodes, hasLength(1));
        final node = model.heardNodes.single;
        expect(node.publicKeyHex, _keyB);
        expect(node.name, 'Fetched node');
        expect(node.type, ContactType.repeater);
        expect(node.advertTimestamp, 700);
        expect(node.lastmod, 4321);
        expect(node.latE6, 1000);
        expect(node.lonE6, -2000);
        expect(node.appObserved, isTrue);
        expect(node.radioRetained, isTrue);
        expect(node.saved, isTrue);
        expect(node.firstObservedAt, lessThanOrEqualTo(node.lastObservedAt));

        // The radio's contact table now holds it, so normal contact details are
        // available again.
        final contact = model.contactByPublicKey(_keyB);
        expect(contact, isNotNull);
        expect(contact!.name, 'Fetched node');
        expect(model.contacts, hasLength(2));
        final stored = (await store.loadHeardNodes(_radio)).single;
        expect(stored.name, 'Fetched node');
        expect(stored.radioRetained, isTrue);
        expect(stored.saved, isTrue);
        expect(await store.loadContacts(), hasLength(2));
        await controller.disconnect();
      },
    );

    test(
      'a second advert for the same node coalesces and advances time',
      () async {
        final model = AppModel();
        final controller = RadioController(model, store: store);
        final transport = scriptedTransport(
          contact: _contactFrame(name: 'Manual', lastAdvert: 0, lastmod: 0),
        );
        await controller.attach(transport);
        transport.emit(_newAdvertFrame(name: 'First', lastAdvert: 700));
        await _settle();
        final first = model.heardNodes.single;
        transport.emit(
          _newAdvertFrame(
            name: 'Second',
            type: 2,
            lastAdvert: 800,
            lastmod: 2000,
          ),
        );
        await _settle();

        expect(model.heardNodes, hasLength(1));
        final node = model.heardNodes.single;
        expect(node.name, 'Second');
        expect(node.type, ContactType.repeater);
        expect(node.advertTimestamp, 800);
        expect(node.lastmod, 2000);
        expect(node.firstObservedAt, first.firstObservedAt);
        expect(node.lastObservedAt, greaterThanOrEqualTo(first.lastObservedAt));
        expect(await store.loadHeardNodes(_radio), hasLength(1));
        await controller.disconnect();
      },
    );
  });

  group('radio-retained seed and radio scope', () {
    test(
      'connecting seeds contacts with an advert as radio-retained',
      () async {
        final model = AppModel();
        final controller = RadioController(model, store: store);
        final transport = scriptedTransport(
          contact: _contactFrame(
            pubkeyHex: _keyB,
            name: 'Radio contact',
            type: 2,
            lastAdvert: 500,
            lastmod: 900,
          ),
        );
        await controller.attach(transport);

        expect(model.contacts, hasLength(1));
        expect(model.heardNodes, hasLength(1));
        final node = model.heardNodes.single;
        expect(node.publicKeyHex, _keyB);
        expect(node.name, 'Radio contact');
        expect(node.type, ContactType.repeater);
        expect(node.advertTimestamp, 500);
        expect(node.lastmod, 900);
        expect(node.radioRetained, isTrue);
        expect(node.appObserved, isFalse);
        expect(node.saved, isTrue);
        final stored = (await store.loadHeardNodes(_radio)).single;
        expect(stored.radioRetained, isTrue);
        expect(stored.appObserved, isFalse);
        expect(stored.saved, isTrue);
        await controller.disconnect();
      },
    );

    test('a contact with no advert timestamp is not a heard device', () async {
      final model = AppModel();
      final controller = RadioController(model, store: store);
      await controller.attach(
        scriptedTransport(
          contact: _contactFrame(name: 'Manual', lastAdvert: 0, lastmod: 0),
        ),
      );
      expect(model.contacts, hasLength(1));
      expect(model.heardNodes, isEmpty);
      expect(await store.loadHeardNodes(_radio), isEmpty);
      await controller.disconnect();
    });

    test(
      'restore loads the stored heard history before a radio connects',
      () async {
        final first = AppModel();
        final controller = RadioController(first, store: store);
        final transport = scriptedTransport(
          contact: _contactFrame(
            pubkeyHex: _keyB,
            name: 'Radio contact',
            lastAdvert: 500,
            lastmod: 900,
          ),
        );
        await controller.attach(transport);
        transport.emit(
          _newAdvertFrame(pubkeyHex: _keyC, name: 'Observed', lastAdvert: 700),
        );
        await _settle();
        expect(first.heardNodes, hasLength(2));
        await controller.disconnect();

        final restored = AppModel();
        final restarted = RadioController(restored, store: store);
        expect(await restarted.restore(), isTrue);
        expect(restored.heardNodes, hasLength(2));
        expect(
          restored.heardNodes.map((HeardNode n) => n.name),
          containsAll(<String>['Radio contact', 'Observed']),
        );
        expect(
          restored.heardNodes
              .firstWhere((HeardNode n) => n.name == 'Observed')
              .appObserved,
          isTrue,
        );
        expect(
          restored.heardNodes
              .firstWhere((HeardNode n) => n.name == 'Radio contact')
              .appObserved,
          isFalse,
        );
      },
    );

    test(
      'switching radios archives the old heard rows and isolates the new ones',
      () async {
        final dir = Directory.systemTemp.createTempSync(
          'meshbase_heard_switch_',
        );
        addTearDown(() => dir.deleteSync(recursive: true));
        final path = p.join(dir.path, 'meshbase.db');
        final fileDb = await databaseFactoryFfi.openDatabase(
          path,
          options: OpenDatabaseOptions(
            version: AppStore.schemaVersion,
            onCreate: (Database db, int version) => AppStore.createSchema(db),
          ),
        );
        final fileStore = AppStore(fileDb, databasePath: path);
        addTearDown(fileStore.close);
        const oldDevice = RadioDevice(
          name: 'Old radio',
          firmware: 'v1.19.0',
          nodeName: 'old',
          publicKeyHex: _oldRadio,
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
        );
        await fileStore.saveDevice(oldDevice);
        await fileStore.recordHeardObservation(
          const HeardObservation(
            radioId: _oldRadio,
            publicKeyHex: _keyC,
            observedAt: 1000,
            name: 'Old radio node',
            type: ContactType.chat,
            advertTimestamp: 500,
            lastmod: 900,
            hasDetails: true,
            appObserved: true,
          ),
        );
        final oldNode = mergeHeardObservation(
          null,
          const HeardObservation.advertSeen(
            radioId: _oldRadio,
            publicKeyHex: _keyC,
            observedAt: 1000,
          ),
        );
        final model = AppModel(
          device: oldDevice,
          heardNodes: <HeardNode>[oldNode],
        );
        final controller = RadioController(model, store: fileStore);
        await controller.attach(
          scriptedTransport(
            contact: _contactFrame(name: 'Manual', lastAdvert: 0, lastmod: 0),
          ),
        );

        expect(await fileStore.loadHeardNodes(_oldRadio), isEmpty);
        expect(model.heardNodes, isEmpty);
        expect(
          dir.listSync().whereType<File>().any(
            (File f) => p.basename(f.path).startsWith('meshbase-radio-'),
          ),
          isTrue,
        );

        // A capture on the new radio is scoped to the new radio only.
        final transport = scriptedTransport(
          contact: _contactFrame(name: 'Manual', lastAdvert: 0, lastmod: 0),
        );
        await controller.disconnect();
        await controller.attach(transport);
        transport.emit(_newAdvertFrame(name: 'New radio node'));
        // The archive path uses a real file database; wait for the async
        // capture instead of assuming a fixed settle time under test load.
        for (var i = 0; i < 100 && model.heardNodes.isEmpty; i++) {
          await _settle(20);
        }
        expect(model.heardNodes, hasLength(1));
        expect(model.heardNodes.single.radioId, _radio);
        expect(await fileStore.loadHeardNodes(_radio), hasLength(1));
        expect(await fileStore.loadHeardNodes(_oldRadio), isEmpty);
        await controller.disconnect();
      },
    );
  });

  group('clear semantics', () {
    test('clear removes both sources; radio-retained rows return on the next contact sync', () async {
      final model = AppModel();
      final controller = RadioController(model, store: store);
      final transport = scriptedTransport(
        contact: _contactFrame(
          pubkeyHex: _keyC,
          name: 'Radio contact',
          lastAdvert: 500,
          lastmod: 900,
        ),
      );
      await controller.attach(transport);
      transport.emit(
        _newAdvertFrame(name: 'Observed snapshot', lastAdvert: 700),
      );
      await _settle();
      expect(model.heardNodes, hasLength(2));
      expect(model.contacts, hasLength(1));

      await controller.clearHeardDevices();
      expect(model.heardNodes, isEmpty);
      expect(await store.loadHeardNodes(_radio), isEmpty);
      // Contacts and messages are untouched by a heard clear.
      expect(model.contacts, hasLength(1));
      expect(await store.loadContacts(), hasLength(1));

      // Reading the radio's contacts again re-seeds only radio-retained rows;
      // the app-observed snapshot stays gone until another advert arrives.
      await controller.refreshContacts(full: true);
      expect(model.heardNodes, hasLength(1));
      expect(model.heardNodes.single.publicKeyHex, _keyC);
      expect(model.heardNodes.single.radioRetained, isTrue);
      expect(model.heardNodes.single.appObserved, isFalse);
      expect((await store.loadHeardNodes(_radio)).single.publicKeyHex, _keyC);
      await controller.disconnect();
    });

    test(
      'removing a radio contact keeps its heard row and offers adding it back',
      () async {
        final model = AppModel();
        final controller = RadioController(model, store: store);
        final transport = scriptedTransport(
          contact: _contactFrame(
            pubkeyHex: _keyC,
            name: 'Radio contact',
            type: 2,
            lastAdvert: 500,
            lastmod: 900,
          ),
        );
        await controller.attach(transport);
        expect(model.heardNodes.single.saved, isTrue);

        final base = transport.onSend!;
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.removeContact) {
            transport.emit(<int>[0x00]);
          } else if (frame[0] == Command.getContacts) {
            transport.emit(<int>[0x02, 1, 0, 0, 0]);
            transport.emit(<int>[0x04, 5, 0, 0, 0]);
          } else {
            base(frame);
          }
        };
        await controller.removeContact(_pubkey(_keyC));
        await _settle();

        expect(model.contacts, isEmpty);
        expect(model.heardNodes, hasLength(1));
        final node = model.heardNodes.single;
        expect(node.saved, isFalse);
        expect(node.radioRetained, isTrue);
        expect(node.hasSnapshot, isTrue);
        expect(node.canAddToContacts, isTrue);
        final stored = (await store.loadHeardNodes(_radio)).single;
        expect(stored.saved, isFalse);
        expect(stored.name, 'Radio contact');
        await controller.disconnect();
      },
    );
  });

  group('adding a heard snapshot to contacts', () {
    Future<(AppModel, RadioController, FakeTransport, HeardNode)>
    snapshotRadio() async {
      final model = AppModel();
      final controller = RadioController(model, store: store);
      final transport = scriptedTransport(
        contact: _contactFrame(name: 'Manual', lastAdvert: 0, lastmod: 0),
      );
      await controller.attach(transport);
      transport.emit(
        _newAdvertFrame(
          name: 'Snapshot node',
          type: 1,
          lastAdvert: 700,
          lastmod: 1234,
          latE6: 1000,
          lonE6: 2000,
        ),
      );
      await _settle();
      return (model, controller, transport, model.heardNodes.single);
    }

    test(
      'adds the snapshot only after the radio confirms the contact',
      () async {
        final (model, controller, transport, node) = await snapshotRadio();
        expect(node.saved, isFalse);
        expect(model.contactByPublicKey(_keyB), isNull);

        final base = transport.onSend!;
        List<int>? storedFrame;
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.addUpdateContact) {
            final updated = frame.toList()..[0] = 0x03;
            if (updated.length == 144) {
              updated.addAll(le32(4321));
            }
            storedFrame = updated;
            transport.emit(<int>[0x00]);
          } else if (frame[0] == Command.getContacts) {
            transport.emit(<int>[0x02, 2, 0, 0, 0]);
            transport.emit(
              _contactFrame(name: 'Manual', lastAdvert: 0, lastmod: 0),
            );
            if (storedFrame != null) transport.emit(storedFrame!);
            transport.emit(<int>[0x04, 5, 0, 0, 0]);
          } else {
            base(frame);
          }
        };

        final added = await controller.addHeardNodeToContacts(node);
        expect(added, isTrue);

        final sent = transport.sent
            .where((Uint8List f) => f[0] == Command.addUpdateContact)
            .single;
        expect(sent[33], 1); // claimed type written as the contact type
        expect(sent[34], 0); // flags: no app-invented permission bits
        expect(sent[35], 0xFF); // unknown outbound route stays unknown
        expect(sent.sublist(36, 100).every((int b) => b == 0), isTrue);
        expect(
          String.fromCharCodes(sent.sublist(100, 132)).replaceAll('\u0000', ''),
          'Snapshot node',
        );
        expect(sent.sublist(132, 136), le32(700));
        expect(sent.sublist(136, 140), le32(1000));
        expect(sent.sublist(140, 144), le32(2000));
        expect(sent.length, 144); // lastmod omitted; the radio stamps its own

        final contact = model.contactByPublicKey(_keyB);
        expect(contact, isNotNull);
        expect(contact!.name, 'Snapshot node');
        expect(contact.type, ContactType.chat);
        expect(contact.lastAdvert?.millisecondsSinceEpoch, 700 * 1000);
        expect(model.heardNodes, hasLength(1));
        final updated = model.heardNodes.single;
        expect(updated.saved, isTrue);
        expect(updated.radioRetained, isTrue);
        expect(updated.appObserved, isTrue);
        expect(updated.firstObservedAt, node.firstObservedAt);
        final storedRow = (await store.loadHeardNodes(_radio)).single;
        expect(storedRow.saved, isTrue);
        expect(storedRow.radioRetained, isTrue);
        expect(storedRow.appObserved, isTrue);
        expect(await store.loadContacts(), hasLength(2));
        await controller.disconnect();
      },
    );

    test(
      'an acknowledged write the radio does not report back is not success',
      () async {
        final (model, controller, transport, node) = await snapshotRadio();
        final base = transport.onSend!;
        var addFrames = 0;
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.addUpdateContact) {
            addFrames++;
            transport.emit(<int>[0x00]); // OK, but the contact never appears
          } else if (frame[0] == Command.getContacts) {
            transport.emit(<int>[0x02, 1, 0, 0, 0]);
            transport.emit(
              _contactFrame(name: 'Manual', lastAdvert: 0, lastmod: 0),
            );
            transport.emit(<int>[0x04, 5, 0, 0, 0]);
          } else {
            base(frame);
          }
        };

        final added = await controller.addHeardNodeToContacts(node);
        expect(addFrames, 1);
        expect(added, isFalse);
        expect(model.contactByPublicKey(_keyB), isNull);
        expect(model.heardNodes.single.saved, isFalse);
        expect(model.heardNodes.single.canAddToContacts, isTrue);
        expect((await store.loadHeardNodes(_radio)).single.saved, isFalse);
        await controller.disconnect();
      },
    );

    test(
      'a snapshot from another radio or without details is refused',
      () async {
        final (model, controller, _, node) = await snapshotRadio();
        final foreign = node.copyWith(radioId: _oldRadio);
        await expectLater(
          controller.addHeardNodeToContacts(foreign),
          throwsStateError,
        );
        final bare = mergeHeardObservation(
          null,
          const HeardObservation.advertSeen(
            radioId: _radio,
            publicKeyHex: _keyC,
            observedAt: 1000,
          ),
        );
        await expectLater(
          controller.addHeardNodeToContacts(bare),
          throwsStateError,
        );
        expect(model.contactByPublicKey(_keyB), isNull);
        expect(model.contacts, hasLength(1));
        await controller.disconnect();
      },
    );

    test('a disconnected radio cannot add a heard snapshot', () async {
      final (model, controller, _, node) = await snapshotRadio();
      await controller.disconnect();
      await expectLater(
        controller.addHeardNodeToContacts(node),
        throwsA(isA<StateError>()),
      );
      expect(model.contactByPublicKey(_keyB), isNull);
      expect(model.heardNodes.single.saved, isFalse);
    });
  });
}
