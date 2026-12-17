import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/toolbar_config.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  group('toolbar configuration', () {
    test('defaults to Bluetooth then Signal info, with LoRa scan off', () {
      expect(ToolbarConfig.defaults.actions, <ToolbarAction>[
        ToolbarAction.bluetooth,
        ToolbarAction.signalInfo,
      ]);
      expect(ToolbarConfig.defaults.isEnabled(ToolbarAction.bluetooth), isTrue);
      expect(
        ToolbarConfig.defaults.isEnabled(ToolbarAction.signalInfo),
        isTrue,
      );
      expect(ToolbarConfig.defaults.isEnabled(ToolbarAction.loraScan), isFalse);
    });

    test('missing or corrupt stored values fall back to defaults', () {
      for (final Object? raw in <Object?>[
        null,
        'bluetooth',
        7,
        <Object?>[],
        false,
      ]) {
        if (raw is List && raw.isEmpty) {
          // The empty list is the explicit "no optional icons" choice.
          expect(ToolbarConfig.fromStorage(raw).actions, isEmpty);
        } else {
          expect(ToolbarConfig.fromStorage(raw), ToolbarConfig.defaults);
        }
      }
      expect(
        ToolbarConfig.fromStorage(<Object?>['unknown']),
        ToolbarConfig.defaults,
      );
      expect(
        ToolbarConfig.fromStorage(<Object?>[1, 2, 3]),
        ToolbarConfig.defaults,
      );
    });

    test('sanitises unknown, duplicate and non-string entries', () {
      final parsed = ToolbarConfig.fromStorage(<Object?>[
        'loraScan',
        'bogus',
        7,
        'bluetooth',
        'loraScan',
        null,
        'signalInfo',
      ]);
      expect(parsed.actions, <ToolbarAction>[
        ToolbarAction.loraScan,
        ToolbarAction.bluetooth,
        ToolbarAction.signalInfo,
      ]);
    });

    test('toggling appends newly selected actions and preserves order', () {
      final withScan = ToolbarConfig.defaults.withToggled(
        ToolbarAction.loraScan,
        true,
      );
      expect(withScan.actions, <ToolbarAction>[
        ToolbarAction.bluetooth,
        ToolbarAction.signalInfo,
        ToolbarAction.loraScan,
      ]);
      expect(
        withScan.withToggled(ToolbarAction.bluetooth, false).actions,
        <ToolbarAction>[ToolbarAction.signalInfo, ToolbarAction.loraScan],
      );
      expect(
        withScan.withToggled(ToolbarAction.bluetooth, true),
        same(withScan),
      );
    });

    test('reordering only affects selected actions and cannot unselect', () {
      const config = ToolbarConfig(<ToolbarAction>[
        ToolbarAction.bluetooth,
        ToolbarAction.signalInfo,
      ]);
      expect(
        config.withOrder(<ToolbarAction>[
          ToolbarAction.loraScan,
          ToolbarAction.signalInfo,
          ToolbarAction.bluetooth,
          ToolbarAction.signalInfo,
        ]).actions,
        <ToolbarAction>[ToolbarAction.signalInfo, ToolbarAction.bluetooth],
      );
      expect(
        config.withOrder(<ToolbarAction>[ToolbarAction.signalInfo]).actions,
        <ToolbarAction>[ToolbarAction.signalInfo, ToolbarAction.bluetooth],
      );
      expect(
        config.withOrder(<ToolbarAction>[
          ToolbarAction.bluetooth,
          ToolbarAction.signalInfo,
        ]),
        same(config),
      );
    });

    test('equality and hashing follow the ordered action list', () {
      const a = ToolbarConfig(<ToolbarAction>[
        ToolbarAction.bluetooth,
        ToolbarAction.signalInfo,
      ]);
      final b = ToolbarConfig.fromStorage(<Object?>['bluetooth', 'signalInfo']);
      const reversed = ToolbarConfig(<ToolbarAction>[
        ToolbarAction.signalInfo,
        ToolbarAction.bluetooth,
      ]);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(reversed));
    });

    test('the model stores the config and notifies only on change', () {
      final model = AppModel();
      var notifications = 0;
      model.addListener(() => notifications++);

      const next = ToolbarConfig(<ToolbarAction>[ToolbarAction.loraScan]);
      model.setToolbarConfig(next);
      model.setToolbarConfig(
        const ToolbarConfig(<ToolbarAction>[ToolbarAction.loraScan]),
      );
      expect(notifications, 1);
      expect(model.toolbarConfig.actions, <ToolbarAction>[
        ToolbarAction.loraScan,
      ]);

      model.setToolbarConfig(ToolbarConfig.defaults);
      expect(notifications, 2);
      expect(model.toolbarConfig, ToolbarConfig.defaults);
    });
  });

  group('toolbar configuration storage', () {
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

    test('missing storage returns the defaults', () async {
      expect(await store.loadToolbarConfig(), ToolbarConfig.defaults);
    });

    test(
      'selection and order round trip, including the empty subset',
      () async {
        const all = ToolbarConfig(<ToolbarAction>[
          ToolbarAction.loraScan,
          ToolbarAction.signalInfo,
          ToolbarAction.bluetooth,
        ]);
        await store.saveToolbarConfig(all);
        expect(await store.loadToolbarConfig(), all);

        const empty = ToolbarConfig(<ToolbarAction>[]);
        await store.saveToolbarConfig(empty);
        expect(await store.loadToolbarConfig(), empty);

        await store.saveToolbarConfig(ToolbarConfig.defaults);
        expect(await store.loadToolbarConfig(), ToolbarConfig.defaults);
      },
    );

    test('corrupt stored values fall back to defaults', () async {
      for (final String raw in <String>[
        '{not json',
        'null',
        '{"actions":["bluetooth"]}',
        '"bluetooth"',
        '["not-an-action"]',
        '[1,2,3]',
        '42',
      ]) {
        await db.insert('meta', <String, Object?>{
          'key': 'toolbarConfig',
          'value': raw,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        expect(
          await store.loadToolbarConfig(),
          ToolbarConfig.defaults,
          reason: raw,
        );
      }
    });

    test('partially corrupt lists keep their valid entries in order', () async {
      await db.insert('meta', <String, Object?>{
        'key': 'toolbarConfig',
        'value': '["loraScan", 5, "bluetooth", "loraScan", "bogus"]',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      expect(
        await store.loadToolbarConfig(),
        const ToolbarConfig(<ToolbarAction>[
          ToolbarAction.loraScan,
          ToolbarAction.bluetooth,
        ]),
      );
    });

    test(
      'restore loads the toolbar even before a radio was ever saved',
      () async {
        const saved = ToolbarConfig(<ToolbarAction>[
          ToolbarAction.loraScan,
          ToolbarAction.bluetooth,
        ]);
        await store.saveToolbarConfig(saved);
        final model = AppModel();
        final controller = RadioController(model, store: store);

        expect(await controller.restore(), isFalse);
        expect(model.toolbarConfig, saved);
      },
    );

    test(
      'the controller persists a config change and updates the model',
      () async {
        final model = AppModel();
        final controller = RadioController(model, store: store);
        const next = ToolbarConfig(<ToolbarAction>[
          ToolbarAction.signalInfo,
          ToolbarAction.loraScan,
        ]);

        await controller.setToolbarConfig(next);
        expect(model.toolbarConfig, next);
        expect(await store.loadToolbarConfig(), next);
      },
    );
  });
}
