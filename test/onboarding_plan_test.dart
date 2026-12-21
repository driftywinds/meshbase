import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/onboarding.dart';
import 'package:meshbase/core/radio/channel_setup.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/radio/radio_presets.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

ChannelInfo _slot(
  int index, {
  String name = '',
  List<int> secret = const <int>[],
  bool public = false,
}) => ChannelInfo(
  index: index,
  name: name,
  secret: Uint8List.fromList(
    public
        ? meshcorePublicChannelSecret
        : secret.isEmpty
        ? List<int>.filled(16, 0)
        : secret,
  ),
);

Future<({AppStore store, Database db})> _openStore() async {
  final db = await databaseFactoryFfiNoIsolate.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: AppStore.schemaVersion,
      onCreate: (Database db, int version) => AppStore.createSchema(db),
    ),
  );
  return (store: AppStore(db), db: db);
}

void main() {
  sqfliteFfiInit();

  group('offline starter presets', () {
    test('are the dated four-entry MeshCore docs snapshot', () {
      const source = MeshcoreDocsRadioPresetSource();
      expect(MeshcoreDocsRadioPresetSource.snapshotDate, '2026-12-18');
      final presets = source.presets;
      expect(presets, hasLength(4));
      expect(presets.map((RadioPreset p) => p.id), <String>[
        'australia-narrow',
        'new-zealand-narrow',
        'portugal-868',
        'usa-canada',
      ]);

      final australia = presets[0];
      expect(australia.title, 'Australia (Narrow)');
      expect(australia.freqKhz, 916575);
      expect(australia.bwHz, 62500);
      expect(australia.sf, 7);
      expect(australia.cr, 7);
      expect(australia.pathHashBytes, isNull);
      expect(australia.frequencyLabel, '916.575 MHz');
      expect(australia.bandwidthLabel, '62.5 kHz');

      final newZealand = presets[1];
      expect(newZealand.title, 'New Zealand (Narrow)');
      expect(newZealand.freqKhz, 917375);
      expect(newZealand.bwHz, 62500);
      expect(newZealand.sf, 7);
      expect(newZealand.cr, 5);
      expect(newZealand.pathHashBytes, 2);
      expect(newZealand.pathHashMode, 1);
      expect(newZealand.summary, contains('2B path hash'));

      final portugal = presets[2];
      expect(portugal.title, 'Portugal 868');
      expect(portugal.freqKhz, 869618);
      expect(portugal.bwHz, 62500);
      expect(portugal.sf, 7);
      expect(portugal.cr, 6);
      expect(portugal.pathHashBytes, isNull);

      final usa = presets[3];
      expect(usa.title, 'USA/Canada (Recommended)');
      expect(usa.freqKhz, 910525);
      expect(usa.bwHz, 62500);
      expect(usa.sf, 7);
      expect(usa.cr, 5);
      expect(usa.pathHashBytes, isNull);
    });

    test('India is an extra local suggestion without a path hash override', () {
      final preset = const MeshbaseRadioPresetSource().presets.singleWhere(
        (p) => p.id == 'india-meshbase',
      );
      expect(
        [preset.freqKhz, preset.bwHz, preset.sf, preset.cr],
        [867200, 62500, 7, 5],
      );
      expect(preset.pathHashMode, isNull);
    });

    test('are behind an injectable source with no network dependency', () {
      final custom = _FakePresetSource(<RadioPreset>[
        const RadioPreset(
          id: 'test',
          title: 'Test mesh',
          freqKhz: 915000,
          bwHz: 125000,
          sf: 9,
          cr: 6,
        ),
      ]);
      expect(custom.presets.single.title, 'Test mesh');
      expect(MeshcoreDocsRadioPresetSource.snapshotDate, '2026-12-18');
    });
  });

  group('Public channel plan', () {
    test('finds the well-known Public key in any slot', () {
      final plan = planPublicChannel(<ChannelInfo?>[
        _slot(0, name: 'Ops', secret: List<int>.filled(16, 1)),
        _slot(1, public: true),
      ]);
      expect(plan.status, PublicChannelPlanStatus.joined);
      expect(plan.slot, 1);
    });

    test('prefers a free slot and never treats a named slot as free', () {
      final plan = planPublicChannel(<ChannelInfo?>[
        _slot(0, name: 'Ops', secret: List<int>.filled(16, 1)),
        _slot(1, name: 'Ops 2', secret: List<int>.filled(16, 2)),
        _slot(2),
        _slot(3),
      ]);
      expect(plan.status, PublicChannelPlanStatus.free);
      expect(plan.slot, 2);
    });

    test('will not add another Public when a different one exists', () {
      final plan = planPublicChannel(<ChannelInfo?>[
        _slot(0),
        _slot(1, name: 'Public', secret: List<int>.filled(16, 7)),
        _slot(2),
      ]);
      expect(plan.status, PublicChannelPlanStatus.otherPublic);
      expect(plan.slot, 1);
    });

    test('treats an unnamed slot with a non-zero key as non-empty', () {
      final named = _slot(0, secret: List<int>.filled(16, 1));
      final plan = planPublicChannel(<ChannelInfo?>[named]);
      expect(plan.status, PublicChannelPlanStatus.full);
      // A different secret named Public is also never overwritten.
      final namedPublic = planPublicChannel(<ChannelInfo?>[
        _slot(0, name: 'Public', secret: List<int>.filled(16, 1)),
      ]);
      expect(namedPublic.status, PublicChannelPlanStatus.otherPublic);
    });

    test('unknown slot reads are never treated as empty', () {
      final unknownOnly = planPublicChannel(<ChannelInfo?>[
        null,
        _slot(1, name: 'Ops', secret: List<int>.filled(16, 1)),
      ]);
      expect(unknownOnly.status, PublicChannelPlanStatus.unknown);

      final freeIsKnown = planPublicChannel(<ChannelInfo?>[null, _slot(1)]);
      expect(freeIsKnown.status, PublicChannelPlanStatus.free);
      expect(freeIsKnown.slot, 1);
    });

    test('all known non-empty slots report full', () {
      final plan = planPublicChannel(<ChannelInfo?>[
        _slot(0, name: 'A', secret: List<int>.filled(16, 1)),
        _slot(1, name: 'B', secret: List<int>.filled(16, 2)),
      ]);
      expect(plan.status, PublicChannelPlanStatus.full);
    });
  });

  group('onboarding state', () {
    test('round-trips stage, skip and completion through storage strings', () {
      expect(OnboardingState.initial.toStorage(), 'stage:connect');
      expect(
        OnboardingState.initial.atStage(OnboardingStage.channel).toStorage(),
        'stage:channel',
      );
      expect(
        OnboardingState.tryParse('stage:channel'),
        const OnboardingState(stage: OnboardingStage.channel),
      );
      expect(OnboardingState.completedState.isDone, isTrue);
      expect(
        OnboardingState.tryParse('completed'),
        OnboardingState.completedState,
      );
      final skipped = OnboardingState.initial.skip();
      expect(skipped.isDone, isTrue);
      expect(OnboardingState.tryParse('skipped'), skipped);

      expect(OnboardingState.tryParse(null), isNull);
      expect(OnboardingState.tryParse(''), isNull);
      expect(OnboardingState.tryParse('stage:nowhere'), isNull);
      expect(OnboardingState.tryParse('bogus'), isNull);
    });

    test(
      'store saves and restores progress independent of any radio',
      () async {
        final opened = await _openStore();
        final store = opened.store;
        expect(await store.loadOnboarding(), isNull);
        const progress = OnboardingState(stage: OnboardingStage.nodeName);
        await store.saveOnboarding(progress);
        expect(await store.loadOnboarding(), progress);
        await store.saveOnboarding(const OnboardingState(skipped: true));
        expect((await store.loadOnboarding())!.skipped, isTrue);
        await opened.db.insert('meta', <String, Object?>{
          'key': 'onboarding',
          'value': 'stage:nowhere',
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        expect(await store.loadOnboarding(), isNull);
        await store.close();
      },
    );

    test(
      'controller persists skip and resume without device or radio writes',
      () async {
        final opened = await _openStore();
        final store = opened.store;
        final model = AppModel();
        final controller = RadioController(model, store: store);

        await controller.setOnboardingStage(OnboardingStage.nodeName);
        expect(model.onboarding.stage, OnboardingStage.nodeName);
        expect((await store.loadOnboarding())!.stage, OnboardingStage.nodeName);

        final restored = AppModel();
        final restoredController = RadioController(restored, store: store);
        expect(await restoredController.restore(), isFalse);
        expect(restored.device, isNull);
        expect(restored.onboarding.stage, OnboardingStage.nodeName);

        await restoredController.skipOnboarding();
        expect(restored.onboarding.isDone, isTrue);
        expect((await store.loadOnboarding())!.skipped, isTrue);
        await store.close();
      },
    );

    test('restore treats an existing saved radio as completed, an empty store as new', () async {
      final opened = await _openStore();
      final store = opened.store;
      final emptyModel = AppModel();
      final emptyController = RadioController(emptyModel, store: store);
      expect(await emptyController.restore(), isFalse);
      expect(emptyModel.onboarding, OnboardingState.initial);
      expect((await store.loadOnboarding())!.stage, OnboardingStage.connect);
      await store.close();

      final withRadio = await _openStore();
      final radioStore = withRadio.store;
      await radioStore.saveDevice(
        const RadioDevice(
          name: 'Heltec V3',
          firmware: 'v1.19.0',
          nodeName: 'drifty',
          publicKeyHex: 'e6e6e6e6e6e6e6e6e6e6e6e6e6e6e6e6e6e6e6e6e6e6e6e6e6e6e6e6e6e6e6e6',
          channelSlots: 8,
          contactCap: 100,
          freqKhz: 867200,
          bwHz: 62500,
          sf: 7,
          cr: 5,
          txPowerDbm: 22,
          batteryMv: 4150,
          storageUsedKb: 128,
          storageTotalKb: 2048,
          pathHashMode: 0,
        ),
      );
      final existingModel = AppModel();
      final existingController = RadioController(
        existingModel,
        store: radioStore,
      );
      expect(await existingController.restore(), isTrue);
      expect(existingModel.onboarding.isDone, isTrue);
      expect((await radioStore.loadOnboarding())!.completed, isTrue);
      await radioStore.close();
    });
  });
}

class _FakePresetSource implements RadioPresetSource {
  _FakePresetSource(this.presets);

  @override
  final List<RadioPreset> presets;
}
