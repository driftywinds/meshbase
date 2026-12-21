import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/heard_node.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const String _radioA =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const String _radioB =
    'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const String _keyA =
    '1111111111111111111111111111111111111111111111111111111111111111';
const String _keyB =
    '2222222222222222222222222222222222222222222222222222222222222222';
const String _keyC =
    '3333333333333333333333333333333333333333333333333333333333333333';

ContactView _contact(
  String key, {
  String name = 'Falroth',
  ContactType type = ContactType.chat,
  DateTime? lastAdvert,
  int lastmod = 0,
  int? latE6,
  int? lonE6,
  int outPathLen = 0xFF,
  String outPathHex = '',
  String advertName = '',
}) {
  return ContactView(
    id: key.substring(0, 12),
    name: name,
    type: type,
    publicKeyHex: key,
    lastAdvert: lastAdvert,
    lastmod: lastmod,
    latE6: latE6,
    lonE6: lonE6,
    outPathLen: outPathLen,
    outPathHex: outPathHex,
    advertName: advertName,
  );
}

HeardObservation _snapshot(
  String key, {
  String radio = _radioA,
  int observedAt = 1000,
  String name = 'Falroth',
  ContactType type = ContactType.chat,
  int advertTimestamp = 500,
  int lastmod = 900,
  int? latE6,
  int? lonE6,
  int outPathLen = 0xFF,
  String outPathHex = '',
  bool appObserved = true,
  bool radioRetained = false,
}) {
  return HeardObservation(
    radioId: radio,
    publicKeyHex: key,
    observedAt: observedAt,
    name: name,
    type: type,
    advertTimestamp: advertTimestamp,
    lastmod: lastmod,
    latE6: latE6,
    lonE6: lonE6,
    outPathLen: outPathLen,
    outPathHex: outPathHex,
    hasDetails: true,
    appObserved: appObserved,
    radioRetained: radioRetained,
  );
}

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

  group('heard_nodes store', () {
    test('the schema is v10 and has a radio-scoped heard_nodes table', () async {
      expect(AppStore.schemaVersion, 10);
      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'heard_nodes'",
      );
      expect(tables, hasLength(1));
      final columns = await db.rawQuery('PRAGMA table_info(heard_nodes)');
      expect(
        columns.map((Map<String, Object?> c) => c['name']),
        containsAll(<String>[
          'radioPublicKeyHex',
          'publicKeyHex',
          'name',
          'type',
          'advertTimestamp',
          'lastmod',
          'latE6',
          'lonE6',
          'outPathLen',
          'outPathHex',
          'inPathHex',
          'radioRetained',
          'appObserved',
          'saved',
          'firstObservedAt',
          'lastObservedAt',
        ]),
      );
      final pk = columns
          .where((Map<String, Object?> c) => (c['pk'] as int) > 0)
          .map((Map<String, Object?> c) => c['name'])
          .toList();
      expect(pk, <String>['radioPublicKeyHex', 'publicKeyHex']);
    });

    test('a NEW_ADVERT snapshot round trips every truthful field', () async {
      final saved = await store.recordHeardObservation(
        _snapshot(
          _keyA,
          name: 'Falroth',
          type: ContactType.repeater,
          advertTimestamp: 500,
          lastmod: 900,
          latE6: 223572,
          lonE6: 11416923,
          outPathLen: 0x02,
          outPathHex: 'A1B2',
          appObserved: true,
          radioRetained: false,
        ),
      );
      expect(saved, isNotNull);
      final rows = await store.loadHeardNodes(_radioA);
      expect(rows, hasLength(1));
      final node = rows.single;
      expect(node.radioId, _radioA);
      expect(node.publicKeyHex, _keyA);
      expect(node.name, 'Falroth');
      expect(node.type, ContactType.repeater);
      expect(node.advertTimestamp, 500);
      expect(node.lastmod, 900);
      expect(node.latE6, 223572);
      expect(node.lonE6, 11416923);
      expect(node.outPathLen, 0x02);
      expect(node.outPathHex, 'a1b2');
      expect(node.inPathHex, isNull);
      expect(node.appObserved, isTrue);
      expect(node.radioRetained, isFalse);
      expect(node.saved, isFalse);
      expect(node.firstObservedAt, 1000);
      expect(node.lastObservedAt, 1000);
    });

    test('observations coalesce per radio + full public key', () async {
      await store.recordHeardObservation(
        _snapshot(_keyA, observedAt: 1000, advertTimestamp: 500),
      );
      await store.recordHeardObservation(
        _snapshot(
          _keyA,
          observedAt: 1200,
          name: 'Falroth 2',
          advertTimestamp: 700,
          lastmod: 1190,
        ),
      );
      final rows = await store.loadHeardNodes(_radioA);
      expect(rows, hasLength(1));
      expect(rows.single.name, 'Falroth 2');
      expect(rows.single.advertTimestamp, 700);
      expect(rows.single.firstObservedAt, 1000);
      expect(rows.single.lastObservedAt, 1200);
    });

    test('the same node under another radio is a separate row', () async {
      await store.recordHeardObservation(
        _snapshot(_keyA, radio: _radioA, name: 'Radio A name'),
      );
      await store.recordHeardObservation(_snapshot(_keyB, radio: _radioA));
      await store.recordHeardObservation(
        _snapshot(_keyA, radio: _radioB, name: 'Radio B name'),
      );
      expect((await store.loadHeardNodes(_radioA)), hasLength(2));
      final b = await store.loadHeardNodes(_radioB);
      expect(b, hasLength(1));
      expect(b.single.radioId, _radioB);
      expect(b.single.name, 'Radio B name');

      await store.clearHeardNodes(_radioA);
      expect(await store.loadHeardNodes(_radioA), isEmpty);
      expect((await store.loadHeardNodes(_radioB)).single.name, 'Radio B name');
    });

    test(
      'a bare ADVERT is kept when the lookup fails, then enriched',
      () async {
        final bare = await store.recordHeardObservation(
          const HeardObservation.advertSeen(
            radioId: _radioA,
            publicKeyHex: _keyA,
            observedAt: 1000,
          ),
        );
        expect(bare, isNotNull);
        expect(bare!.name, '');
        expect(bare.appObserved, isTrue);
        expect(bare.hasSnapshot, isFalse);
        expect(bare.saved, isFalse);

        await store.recordHeardObservation(
          _snapshot(
            _keyA,
            observedAt: 1010,
            name: 'Falroth',
            type: ContactType.sensor,
            advertTimestamp: 500,
            lastmod: 998,
            radioRetained: true,
          ),
        );
        final rows = await store.loadHeardNodes(_radioA);
        expect(rows, hasLength(1));
        final node = rows.single;
        expect(node.name, 'Falroth');
        expect(node.type, ContactType.sensor);
        expect(node.radioRetained, isTrue);
        expect(node.appObserved, isTrue);
        expect(node.firstObservedAt, 1000);
        expect(node.lastObservedAt, 1010);
      },
    );

    test('invalid radio or node keys are ignored', () async {
      expect(
        await store.recordHeardObservation(
          const HeardObservation.advertSeen(
            radioId: 'not-a-key',
            publicKeyHex: _keyA,
            observedAt: 1000,
          ),
        ),
        isNull,
      );
      expect(
        await store.recordHeardObservation(
          const HeardObservation.advertSeen(
            radioId: _radioA,
            publicKeyHex: '1234',
            observedAt: 1000,
          ),
        ),
        isNull,
      );
      expect(await store.loadHeardNodes(''), isEmpty);
      expect(await store.loadHeardNodes('zz'), isEmpty);
      expect(await store.clearHeardNodes('zz'), 0);
      final count = await db.rawQuery('SELECT COUNT(*) AS n FROM heard_nodes');
      expect(count.single['n'], 0);
    });
  });

  group('radio-retained seed from contacts', () {
    test(
      'contact edits neither advance last-heard nor replace claimed name',
      () async {
        final advert = DateTime.fromMillisecondsSinceEpoch(1700000000000);
        Future<List<HeardNode>> sync({
          required String name,
          required int lastmod,
        }) => store.syncHeardFromContacts(
          radioPublicKeyHex: _radioA,
          nowSeconds: 1700000100,
          contacts: <ContactView>[
            _contact(
              _keyA,
              name: name,
              advertName: 'Alice',
              type: ContactType.chat,
              lastAdvert: advert,
              lastmod: lastmod,
            ),
          ],
        );

        var node = (await sync(name: 'Alice', lastmod: 1700000001)).single;
        expect(node.name, 'Alice');
        expect(node.lastHeard.seconds, 1700000000);
        expect(node.lastHeard.source, HeardAgeSource.senderClock);
        // Rename the radio contact: lastmod advances, the advert did not.
        node = (await sync(name: 'Mom', lastmod: 1700009999)).single;
        expect(node.name, 'Alice');
        expect(node.advertTimestamp, 1700000000);
        expect(node.lastHeard.seconds, 1700000000);
        expect(node.lastHeard.source, HeardAgeSource.senderClock);
        expect(node.lastmod, 1700009999);
      },
    );

    test('an empty advert name is incomplete and cannot be added', () async {
      final rows = await store.syncHeardFromContacts(
        radioPublicKeyHex: _radioA,
        nowSeconds: 1700000100,
        contacts: <ContactView>[
          _contact(
            _keyA,
            name: _keyA.substring(0, 12),
            type: ContactType.chat,
            lastAdvert: DateTime.fromMillisecondsSinceEpoch(1700000000000),
          ),
        ],
      );
      final node = rows.single;
      expect(node.name, isEmpty);
      expect(node.hasSnapshot, isFalse);
      expect(node.canAddToContacts, isFalse);
    });

    test(
      'a database failure on clear is surfaced instead of returning zero',
      () async {
        final closed = AppStore(
          await databaseFactoryFfi.openDatabase(
            inMemoryDatabasePath,
            options: OpenDatabaseOptions(
              version: AppStore.schemaVersion,
              onCreate: (Database db, int version) => AppStore.createSchema(db),
            ),
          ),
        );
        await closed.close();
        await expectLater(
          closed.clearHeardNodes(_radioA),
          throwsA(isA<DatabaseException>()),
        );
      },
    );

    test('only full keys with a nonzero advert timestamp are seeded', () async {
      final advert = DateTime.fromMillisecondsSinceEpoch(1700000000000);
      final rows = await store.syncHeardFromContacts(
        radioPublicKeyHex: _radioA,
        nowSeconds: 1700000100,
        contacts: <ContactView>[
          _contact(
            _keyA,
            name: 'North repeater',
            type: ContactType.repeater,
            lastAdvert: advert,
            lastmod: 1700000001,
            latE6: 100,
            lonE6: -200,
            outPathLen: 0x02,
            outPathHex: 'a1b2',
          ),
          _contact(_keyB, name: 'No advert', lastAdvert: null, lastmod: 5),
          const ContactView(
            id: 'short',
            name: 'Short key',
            type: ContactType.chat,
            publicKeyHex: '1234',
            lastAdvert: null,
          ),
        ],
      );
      expect(rows, hasLength(1));
      final node = rows.single;
      expect(node.publicKeyHex, _keyA);
      expect(node.name, 'North repeater');
      expect(node.type, ContactType.repeater);
      expect(node.advertTimestamp, 1700000000);
      expect(node.lastmod, 1700000001);
      expect(node.latE6, 100);
      expect(node.lonE6, -200);
      expect(node.outPathLen, 0x02);
      expect(node.outPathHex, 'a1b2');
      expect(node.radioRetained, isTrue);
      expect(node.appObserved, isFalse);
      expect(node.saved, isTrue);
      expect(node.firstObservedAt, 1700000100);
      expect(node.lastObservedAt, 1700000100);
      // Seeded data is radio-retained evidence, never an app observation.
      expect(node.lastHeard.source, HeardAgeSource.senderClock);
    });

    test('a contact sync does not advance an app observation time', () async {
      await store.recordHeardObservation(
        _snapshot(
          _keyA,
          observedAt: 1000,
          advertTimestamp: 500,
          lastmod: 900,
          appObserved: true,
          radioRetained: false,
        ),
      );
      final rows = await store.syncHeardFromContacts(
        radioPublicKeyHex: _radioA,
        nowSeconds: 5000,
        contacts: <ContactView>[
          _contact(
            _keyA,
            name: 'Renamed by advert',
            lastAdvert: DateTime.fromMillisecondsSinceEpoch(700 * 1000),
            lastmod: 4900,
          ),
        ],
      );
      expect(rows, hasLength(1));
      final node = rows.single;
      expect(node.name, 'Renamed by advert');
      expect(node.advertTimestamp, 700);
      expect(node.lastmod, 4900);
      expect(node.appObserved, isTrue);
      expect(node.radioRetained, isTrue);
      expect(node.saved, isTrue);
      expect(node.firstObservedAt, 1000);
      expect(node.lastObservedAt, 1000);
    });

    test(
      'contact removal and overwrite keep heard rows, only saved changes',
      () async {
        await store.syncHeardFromContacts(
          radioPublicKeyHex: _radioA,
          nowSeconds: 1000,
          contacts: <ContactView>[
            _contact(
              _keyA,
              lastAdvert: DateTime.fromMillisecondsSinceEpoch(500 * 1000),
              lastmod: 900,
            ),
            _contact(
              _keyB,
              name: 'Second',
              lastAdvert: DateTime.fromMillisecondsSinceEpoch(600 * 1000),
              lastmod: 901,
            ),
          ],
        );
        expect(await store.loadHeardNodes(_radioA), hasLength(2));

        // Replace the contact table: A is removed, B is overwritten by C.
        await store.replaceContacts(<ContactView>[
          _contact(
            _keyC,
            name: 'Third',
            lastAdvert: DateTime.fromMillisecondsSinceEpoch(700 * 1000),
            lastmod: 902,
          ),
        ]);
        var rows = await store.loadHeardNodes(_radioA);
        expect(rows, hasLength(2));
        expect(
          rows.map((HeardNode n) => n.publicKeyHex),
          containsAll(<String>[_keyA, _keyB]),
        );
        expect(rows.every((HeardNode n) => !n.saved), isTrue);

        rows = await store.syncHeardFromContacts(
          radioPublicKeyHex: _radioA,
          nowSeconds: 2000,
          contacts: await store.loadContacts(),
        );
        expect(rows, hasLength(3));
        final a = rows.firstWhere((HeardNode n) => n.publicKeyHex == _keyA);
        final b = rows.firstWhere((HeardNode n) => n.publicKeyHex == _keyB);
        final c = rows.firstWhere((HeardNode n) => n.publicKeyHex == _keyC);
        expect(a.saved, isFalse);
        expect(a.radioRetained, isTrue);
        expect(b.saved, isFalse);
        expect(b.name, 'Second');
        expect(c.saved, isTrue);
        expect(c.name, 'Third');
      },
    );

    test('a single contact upsert marks a matching heard row saved', () async {
      await store.recordHeardObservation(
        _snapshot(_keyA, appObserved: true, radioRetained: false),
      );
      await store.upsertContact(
        _contact(
          _keyA,
          lastAdvert: DateTime.fromMillisecondsSinceEpoch(500 * 1000),
        ),
      );
      final row = (await store.loadHeardNodes(_radioA)).single;
      expect(row.saved, isTrue);
      // upsertContact alone is a contact-table write, not an advert capture.
      expect(row.radioRetained, isFalse);
      expect(row.appObserved, isTrue);
    });

    test(
      'clearing heard devices keeps contacts and other radio rows',
      () async {
        final contacts = <ContactView>[
          _contact(
            _keyA,
            lastAdvert: DateTime.fromMillisecondsSinceEpoch(500 * 1000),
          ),
        ];
        await store.replaceContacts(contacts);
        await store.syncHeardFromContacts(
          radioPublicKeyHex: _radioA,
          nowSeconds: 1000,
          contacts: contacts,
        );
        await store.recordHeardObservation(
          _snapshot(_keyA, radio: _radioB, name: 'B'),
        );
        final removed = await store.clearHeardNodes(_radioA);
        expect(removed, 1);
        expect(await store.loadHeardNodes(_radioA), isEmpty);
        expect((await store.loadHeardNodes(_radioB)), hasLength(1));
        expect(await store.loadContacts(), hasLength(1));

        // Radio-retained rows are seeded again from the radio contact table on
        // the next sync, because the radio still holds the contact.
        final again = await store.syncHeardFromContacts(
          radioPublicKeyHex: _radioA,
          nowSeconds: 3000,
          contacts: await store.loadContacts(),
        );
        expect(again, hasLength(1));
        expect(again.single.saved, isTrue);
        expect(again.single.appObserved, isFalse);
      },
    );

    test(
      'there is no automatic cap: every distinct node is retained',
      () async {
        for (var i = 0; i < 120; i++) {
          final key = i.toRadixString(16).padLeft(2, '0') * 32;
          await store.recordHeardObservation(
            HeardObservation.advertSeen(
              radioId: _radioA,
              publicKeyHex: key,
              observedAt: 1000 + i,
            ),
          );
        }
        expect(await store.loadHeardNodes(_radioA), hasLength(120));
      },
    );
  });

  group('missing and corrupt heard data', () {
    test('corrupt rows are skipped while valid rows still load', () async {
      await store.recordHeardObservation(_snapshot(_keyA, name: 'Valid'));
      Future<void> insert(Map<String, Object?> row) =>
          db.insert('heard_nodes', row);

      // Bad public key length.
      await insert(<String, Object?>{
        'radioPublicKeyHex': _radioA,
        'publicKeyHex': 'abcd',
        'name': 'Bad key',
        'firstObservedAt': 1000,
        'lastObservedAt': 1000,
      });
      // Wrong Dart type for an integer column.
      await insert(<String, Object?>{
        'radioPublicKeyHex': _radioA,
        'publicKeyHex': _keyB,
        'name': 'Bad type',
        'type': 'not-an-int',
        'firstObservedAt': 1000,
        'lastObservedAt': 1000,
      });
      // No observation time at all.
      await insert(<String, Object?>{
        'radioPublicKeyHex': _radioA,
        'publicKeyHex': _keyC,
        'name': 'No time',
        'firstObservedAt': 0,
        'lastObservedAt': 0,
      });

      final rows = await store.loadHeardNodes(_radioA);
      expect(rows, hasLength(1));
      expect(rows.single.publicKeyHex, _keyA);
      expect(rows.single.name, 'Valid');
    });

    test('corrupt field values fall back safely on a valid row', () async {
      await db.insert('heard_nodes', <String, Object?>{
        'radioPublicKeyHex': _radioA,
        'publicKeyHex': _keyA,
        'name': 'Weird',
        'type': 99,
        'advertTimestamp': -5,
        'lastmod': -1,
        'latE6': 999999999,
        'lonE6': 999999999,
        'outPathLen': 999,
        'outPathHex': 'zz',
        'inPathHex': 'zz',
        'radioRetained': 1,
        'appObserved': 0,
        'saved': 0,
        'firstObservedAt': 1000,
        'lastObservedAt': 1000,
      });
      final node = (await store.loadHeardNodes(_radioA)).single;
      expect(node.type, ContactType.unknown);
      expect(node.advertTimestamp, 0);
      expect(node.lastmod, 0);
      expect(node.latE6, isNull);
      expect(node.lonE6, isNull);
      expect(node.outPathLen, 0xFF);
      expect(node.outPathHex, '');
      expect(node.inPathHex, isNull);
      expect(node.radioRetained, isTrue);
      expect(node.appObserved, isFalse);
      // No snapshot name/type survived, so it cannot be added as a contact.
      expect(node.canAddToContacts, isFalse);
    });

    test('a missing heard table reads as empty instead of throwing', () async {
      await db.execute('DROP TABLE heard_nodes');
      expect(await store.loadHeardNodes(_radioA), isEmpty);
      expect(await store.clearHeardNodes(_radioA), 0);
    });
  });

  group('v6 to v7 migration', () {
    late Directory dir;

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('meshbase_heard_migration_');
    });

    tearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    Future<Database> openV6({String? deviceValue}) async {
      final legacy = await databaseFactoryFfi.openDatabase(
        p.join(dir.path, 'legacy.db'),
        options: OpenDatabaseOptions(
          version: 6,
          onCreate: (Database db, int version) async {
            await AppStore.createSchema(db);
            await db.execute('DROP TABLE heard_nodes');
            // `createSchema` builds the current message table. Remove the v8
            // metadata columns so this fixture is a real v6 schema and the
            // migration has real columns to add.
            await db.execute('ALTER TABLE messages DROP COLUMN snr');
            await db.execute('ALTER TABLE messages DROP COLUMN path_length');
            await db.execute('ALTER TABLE messages DROP COLUMN ack_trip_ms');
            await db.execute('ALTER TABLE messages DROP COLUMN wire_timestamp');
            if (deviceValue != null) {
              await db.insert('meta', <String, Object?>{
                'key': 'device',
                'value': deviceValue,
              });
            }
          },
        ),
      );
      return legacy;
    }

    String deviceJson(String key) => jsonEncode(<String, Object?>{
      'name': 'Heltec V3',
      'firmware': 'v1.19.0',
      'nodeName': 'drifty',
      'publicKeyHex': key,
      'channelSlots': 8,
      'contactCap': 100,
      'freqKhz': 867200,
      'bwHz': 62500,
      'sf': 7,
      'cr': 5,
      'txPowerDbm': 22,
      'batteryMv': 4150,
      'storageUsedKb': 128,
      'storageTotalKb': 2048,
      'pathHashMode': 0,
    });

    test('seeds existing contacts with an advert as radio-retained', () async {
      final legacy = await openV6(deviceValue: deviceJson(_radioA));
      await legacy.insert('contacts', <String, Object?>{
        'id': _keyA.substring(0, 12),
        'name': 'North repeater',
        'type': ContactType.repeater.index,
        'publicKeyHex': _keyA,
        'lastAdvert': 1700000000000,
        'flags': 0,
        'outPathLen': 0x02,
        'outPathHex': 'a1b2',
        'lastmod': 1700000001,
        'latE6': 100,
        'lonE6': -200,
        'localName': '',
        'advertName': 'North repeater',
      });
      // No advert timestamp: added by hand, not heard.
      await legacy.insert('contacts', <String, Object?>{
        'id': _keyB.substring(0, 12),
        'name': 'Manual',
        'type': ContactType.chat.index,
        'publicKeyHex': _keyB,
        'lastAdvert': null,
        'flags': 0,
        'outPathLen': 0xFF,
        'outPathHex': '',
        'lastmod': 5,
        'latE6': null,
        'lonE6': null,
        'localName': '',
        'advertName': 'Manual',
      });
      // Short thread stub key: cannot be radio-retained evidence.
      await legacy.insert('contacts', <String, Object?>{
        'id': '1234',
        'name': 'Stub',
        'type': ContactType.chat.index,
        'publicKeyHex': '1234',
        'lastAdvert': 1700000000000,
        'flags': 0,
        'outPathLen': 0xFF,
        'outPathHex': '',
        'lastmod': 5,
        'latE6': null,
        'lonE6': null,
        'localName': '',
        'advertName': 'Stub',
      });

      await AppStore.migrate(
        legacy,
        6,
        AppStore.schemaVersion,
        nowSeconds: 1700000100,
      );
      final upgraded = AppStore(legacy);
      final rows = await upgraded.loadHeardNodes(_radioA);
      expect(rows, hasLength(1));
      final node = rows.single;
      expect(node.radioId, _radioA);
      expect(node.publicKeyHex, _keyA);
      expect(node.name, 'North repeater');
      expect(node.type, ContactType.repeater);
      expect(node.advertTimestamp, 1700000000);
      expect(node.lastmod, 1700000001);
      expect(node.latE6, 100);
      expect(node.lonE6, -200);
      expect(node.outPathLen, 0x02);
      expect(node.outPathHex, 'a1b2');
      expect(node.radioRetained, isTrue);
      expect(node.appObserved, isFalse);
      expect(node.saved, isTrue);
      expect(node.firstObservedAt, 1700000100);
      expect(node.lastObservedAt, 1700000100);
      expect(await upgraded.loadContacts(), hasLength(3));
      await upgraded.close();
    });

    test('a missing or corrupt device summary skips the seed safely', () async {
      final legacy = await openV6(deviceValue: '{not json');
      await legacy.insert('contacts', <String, Object?>{
        'id': _keyA.substring(0, 12),
        'name': 'North repeater',
        'type': ContactType.repeater.index,
        'publicKeyHex': _keyA,
        'lastAdvert': 1700000000000,
        'flags': 0,
        'outPathLen': 0xFF,
        'outPathHex': '',
        'lastmod': 1700000001,
        'latE6': null,
        'lonE6': null,
        'localName': '',
        'advertName': 'North repeater',
      });
      await AppStore.migrate(
        legacy,
        6,
        AppStore.schemaVersion,
        nowSeconds: 1700000100,
      );
      final upgraded = AppStore(legacy);
      expect(await upgraded.loadHeardNodes(_radioA), isEmpty);
      expect(await upgraded.loadContacts(), hasLength(1));
      await upgraded.close();
    });
  });

  test(
    'switching radios archives and clears heard rows with the rest',
    () async {
      final dir = Directory.systemTemp.createTempSync(
        'meshbase_heard_archive_',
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
      await fileStore.recordHeardObservation(
        _snapshot(_keyA, name: 'From old'),
      );
      final archive = await fileStore.archiveRadioData(_radioA);
      expect(archive, isNotNull);
      expect(File(archive!).existsSync(), isTrue);
      expect(await fileStore.loadHeardNodes(_radioA), isEmpty);

      final archived = await databaseFactoryFfi.openDatabase(
        archive,
        options: OpenDatabaseOptions(readOnly: true),
      );
      final rows = await archived.query('heard_nodes');
      expect(rows, hasLength(1));
      expect(rows.single['name'], 'From old');
      await archived.close();
      await fileStore.close();
    },
  );
}
