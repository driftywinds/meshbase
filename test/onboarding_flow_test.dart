import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/main_tab_toolbar.dart';
import 'package:meshbase/app/widgets/manual_help.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/onboarding.dart';
import 'package:meshbase/core/radio/channel_setup.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/contacts/contact_edit_page.dart';
import 'package:meshbase/features/onboarding/onboarding_flow.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';
import 'menu_helpers.dart';
import 'radio_controller_test.dart'
    show batteryFrame, channelInfoFrame, deviceInfoFrame;

int _u32(Uint8List b, int o) =>
    b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);

List<int> _selfInfoFrame({
  required int freqKhz,
  required int bwHz,
  required int sf,
  required int cr,
  required String nodeName,
}) => <int>[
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
  ...le32(freqKhz),
  ...le32(bwHz),
  sf,
  cr,
  ...utf8.encode(nodeName),
];

class _Slot {
  _Slot(this.name, this.secret);

  String name;
  List<int> secret;
}

/// Connected fake radio for the guided-flow widget tests. Accepted writes
/// update the state that `CMD_APP_START` reports back, so the app's read-back
/// verification is exercised for real.
class _FlowRadio {
  int freqKhz = 867200;
  int bwHz = 62500;
  int sf = 7;
  int cr = 5;
  int pathHashMode = 1;
  String nodeName = 'drifty';
  final List<_Slot> slots = List<_Slot>.generate(
    8,
    (int i) => _Slot('', List<int>.filled(16, 0)),
  );
  int radioParamFrames = 0;
  int pathHashFrames = 0;
  int advertFrames = 0;
  int channelWrites = 0;
  bool failRadioWrite = false;
  bool failReadback = false;
  bool failPathHashWrite = false;
  bool failNameWrite = false;
  bool failAdvert = false;
  bool failChannelWrite = false;
  bool loseChannelResponse = false;

  void install(FakeTransport transport, {int firmwareCode = 14}) {
    final base = transport.onSend!;
    transport.onSend = (Uint8List frame) {
      switch (frame[0]) {
        case Command.appStart:
          if (failReadback) {
            transport.emit(<int>[0x01, ErrorCode.unsupportedCommand]);
          } else {
            transport.emit(
              _selfInfoFrame(
                freqKhz: freqKhz,
                bwHz: bwHz,
                sf: sf,
                cr: cr,
                nodeName: nodeName,
              ),
            );
          }
        case Command.deviceQuery:
          transport.emit(
            deviceInfoFrame(
              maxContactsRaw: 50,
              maxChannels: slots.length,
              firmwareCode: firmwareCode,
              pathHashMode: pathHashMode,
            ),
          );
        case Command.getBattery:
          transport.emit(batteryFrame());
        case Command.setRadioParams:
          radioParamFrames++;
          if (failRadioWrite) {
            transport.emit(<int>[0x01, ErrorCode.illegalArgument]);
          } else {
            freqKhz = _u32(frame, 1);
            bwHz = _u32(frame, 5);
            sf = frame[9];
            cr = frame[10];
            transport.emit(<int>[0x00]);
          }
        case Command.setPathHashMode:
          pathHashFrames++;
          if (failPathHashWrite) {
            transport.emit(<int>[0x01, ErrorCode.illegalArgument]);
          } else {
            pathHashMode = frame[2];
            transport.emit(<int>[0x00]);
          }
        case Command.setAdvertName:
          if (failNameWrite) {
            transport.emit(<int>[0x01, ErrorCode.illegalArgument]);
          } else {
            nodeName = utf8.decode(frame.sublist(1));
            transport.emit(<int>[0x00]);
          }
        case Command.sendSelfAdvert:
          advertFrames++;
          if (failAdvert) {
            transport.emit(<int>[0x01, ErrorCode.illegalArgument]);
          } else {
            transport.emit(<int>[0x00]);
          }
        case Command.getChannel:
          final index = frame[1];
          if (index >= 0 && index < slots.length) {
            transport.emit(
              channelInfoFrame(index, slots[index].name, slots[index].secret),
            );
          } else {
            transport.emit(<int>[0x01, ErrorCode.notFound]);
          }
        case Command.setChannel:
          channelWrites++;
          final index = frame[1];
          if (failChannelWrite || index < 0 || index >= slots.length) {
            transport.emit(<int>[0x01, ErrorCode.illegalArgument]);
          } else {
            final name = utf8
                .decode(frame.sublist(2, 34), allowMalformed: true)
                .split('\u0000')
                .first;
            slots[index] = _Slot(name, frame.sublist(34, 50).toList());
            if (!loseChannelResponse) transport.emit(<int>[0x00]);
          }
        default:
          base(frame);
      }
    };
  }
}

Widget _app(RadioController controller) => MaterialApp(
  theme: MeshbaseTheme.dark(),
  home: OnboardingFlow(controller: controller),
);

void _bigScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 3200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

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

Future<void> _confirmRadioWarning(WidgetTester tester) async {
  expect(find.text(strings.radioParamsWarningTitle), findsOneWidget);
  expect(find.text(strings.radioParamsWarningBody), findsOneWidget);
  await tester.tap(find.byKey(const ValueKey<String>('radio-params-confirm')));
  await tester.pumpAndSettle();
}

void main() {
  sqfliteFfiInit();

  for (final action in ['skip', 'finish', 'advance', 'offline skip']) {
    testWidgets('failed setup write retries only metadata for $action', (
      tester,
    ) async {
      _bigScreen(tester);
      final opened = await _openStore();
      final (controller, transport) = await menuRadio(
        maxChannels: 8,
        store: opened.store,
      );
      final stage = action == 'finish'
          ? OnboardingStage.finish
          : OnboardingStage.radio;
      await controller.setOnboardingStage(stage);
      if (action == 'offline skip') {
        controller.model.setConnection(RadioConnection.disconnected);
      }
      await tester.pumpWidget(_app(controller));
      await tester.pumpAndSettle();
      await opened.db.execute("""
        CREATE TRIGGER block_progress BEFORE INSERT ON meta
        WHEN NEW.key = 'onboarding' BEGIN SELECT RAISE(ABORT, 'full'); END
      """);
      final before = transport.sent.length;
      await tester.tap(switch (action) {
        'advance' => find.text(strings.onboardingKeepCurrentAction),
        'finish' => find.byKey(const ValueKey<String>('onboarding-finish')),
        'offline skip' => find.text(strings.skipOnboarding),
        _ => find.byKey(const ValueKey<String>('onboarding-skip')),
      });
      await tester.pumpAndSettle();
      expect(controller.model.onboarding, OnboardingState(stage: stage));
      expect(find.text(strings.retryInlineAction), findsOneWidget);
      await opened.db.execute('DROP TRIGGER block_progress');
      await tester.tap(find.text(strings.retryInlineAction));
      await tester.pumpAndSettle();
      final expected = switch (action) {
        'advance' => 'stage:nodeName',
        'finish' => 'completed',
        _ => 'skipped',
      };
      expect(controller.model.onboarding.toStorage(), expected);
      expect((await opened.store.loadOnboarding())!.toStorage(), expected);
      expect(transport.sent.length, before);
      await opened.store.close();
    });
  }

  testWidgets(
    'wrapped radio setup actions keep a finger gap on narrow screens',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final (controller, _) = await menuRadio(maxChannels: 8);
      await controller.setOnboardingStage(OnboardingStage.radio);
      await tester.pumpWidget(_app(controller));
      await tester.pumpAndSettle();
      final apply = find.byKey(
        const ValueKey<String>('onboarding-apply-preset'),
      );
      final keep = find.byKey(
        const ValueKey<String>('onboarding-keep-current'),
      );
      final custom = find.byKey(const ValueKey<String>('onboarding-custom'));
      await tester.ensureVisible(custom);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(keep).top - tester.getRect(apply).bottom,
        greaterThanOrEqualTo(12),
      );
      final a = tester.getRect(keep), b = tester.getRect(custom);
      expect(b.left - a.right >= 12 || b.top - a.bottom >= 12, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('radio step shows the offline snapshot and Skip writes nothing', (
    tester,
  ) async {
    _bigScreen(tester);
    final opened = await _openStore();
    final (controller, transport) = await menuRadio(
      maxChannels: 8,
      store: opened.store,
    );
    final radio = _FlowRadio()..install(transport);
    await controller.setOnboardingStage(OnboardingStage.radio);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    expect(find.text(strings.onboardingRadioTitle), findsOneWidget);
    expect(
      tester.widget<ManualHelpButton>(find.byType(ManualHelpButton)).topic,
      ManualTopic.firstRadio,
    );
    expect(find.text(strings.onboardingPresetSnapshot), findsOneWidget);
    for (final title in <String>[
      'Australia (Narrow)',
      'New Zealand (Narrow)',
      'Portugal 868',
      'USA/Canada (Recommended)',
      'India (Meshbase)',
    ]) {
      expect(find.text(title), findsOneWidget);
    }
    expect(find.text(strings.onboardingCustomAction), findsOneWidget);
    expect(find.text(strings.onboardingKeepCurrentAction), findsOneWidget);
    expect(find.byType(MainTabToolbar), findsNothing);

    final before = transport.sent.length;
    await tester.tap(find.byKey(const ValueKey<String>('onboarding-skip')));
    await tester.pumpAndSettle();

    expect(controller.model.onboarding.skipped, isTrue);
    expect((await opened.store.loadOnboarding())!.skipped, isTrue);
    expect(transport.sent.length, before, reason: 'Skip writes nothing');
    expect(radio.radioParamFrames, 0);
    await opened.store.close();
  });

  testWidgets(
    'radio preset applies, is read back and advances to the name step',
    (tester) async {
      _bigScreen(tester);
      final (controller, transport) = await menuRadio(maxChannels: 8);
      final radio = _FlowRadio()..install(transport);
      await controller.setOnboardingStage(OnboardingStage.radio);
      await tester.pumpWidget(_app(controller));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(
          const ValueKey<String>('onboarding-preset-australia-narrow'),
        ),
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey<String>('onboarding-apply-preset')),
      );
      await tester.pumpAndSettle();
      await _confirmRadioWarning(tester);

      expect(radio.radioParamFrames, 1);
      expect(radio.pathHashFrames, 0);
      expect(controller.model.device!.freqKhz, 916575);
      expect(controller.model.onboarding.stage, OnboardingStage.nodeName);
      expect(find.text(strings.onboardingNameTitle), findsOneWidget);
      expect(find.text(strings.onboardingPresetApplied), findsOneWidget);
      expect(find.byType(MainTabToolbar), findsNothing);
    },
  );

  testWidgets(
    'a radio mismatch stays on the radio step with honest read-back',
    (tester) async {
      _bigScreen(tester);
      final (controller, transport) = await menuRadio(maxChannels: 8);
      final radio = _FlowRadio()
        ..failRadioWrite = true
        ..install(transport);
      await controller.setOnboardingStage(OnboardingStage.radio);
      await tester.pumpWidget(_app(controller));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(
          const ValueKey<String>('onboarding-preset-australia-narrow'),
        ),
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey<String>('onboarding-apply-preset')),
      );
      await tester.pumpAndSettle();
      await _confirmRadioWarning(tester);

      expect(controller.model.onboarding.stage, OnboardingStage.radio);
      expect(find.text(strings.onboardingPresetNotApplied), findsOneWidget);
      expect(find.text(strings.onboardingRadioReadback), findsOneWidget);
      expect(radio.radioParamFrames, 1);
      expect(radio.pathHashFrames, 0);
      expect(controller.model.device!.freqKhz, 867200);
    },
  );

  testWidgets(
    'node name is validated, written once and followed by one advert',
    (tester) async {
      _bigScreen(tester);
      final (controller, transport) = await menuRadio(maxChannels: 8);
      final radio = _FlowRadio()..install(transport);
      await controller.setOnboardingStage(OnboardingStage.nodeName);
      await tester.pumpWidget(_app(controller));
      await tester.pumpAndSettle();

      final field = find.byKey(const ValueKey<String>('onboarding-node-name'));
      await tester.enterText(field, '');
      await tester.tap(
        find.byKey(const ValueKey<String>('onboarding-save-name')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining(strings.onboardingNameBytes), findsWidgets);
      expect(radio.advertFrames, 0);

      await tester.enterText(field, 'River');
      await tester.tap(
        find.byKey(const ValueKey<String>('onboarding-save-name')),
      );
      await tester.pumpAndSettle();

      expect(radio.nodeName, 'River');
      expect(radio.advertFrames, 1);
      expect(
        transport.sent
            .where((Uint8List f) => f[0] == Command.setAdvertName)
            .single,
        Commands.setAdvertName('River').encode(),
      );
      expect(controller.model.device!.nodeName, 'River');
      expect(controller.model.onboarding.stage, OnboardingStage.channel);
      expect(find.text(strings.onboardingNameSaved), findsOneWidget);
    },
  );

  testWidgets(
    'channel step adds Public only to a free slot and never overwrites',
    (tester) async {
      _bigScreen(tester);
      final opened = await _openStore();
      final (controller, transport) = await menuRadio(
        maxChannels: 8,
        store: opened.store,
      );
      final radio = _FlowRadio()..install(transport);
      radio.slots[0] = _Slot('Ops', List<int>.filled(16, 0x21));
      radio.slots[1] = _Slot('Other', List<int>.filled(16, 0x22));
      // Slot 2 is empty.
      await controller.setOnboardingStage(OnboardingStage.channel);
      await tester.pumpWidget(_app(controller));
      await tester.pumpAndSettle();

      expect(find.text(strings.onboardingChannelFree(2)), findsOneWidget);
      expect(find.text(strings.onboardingChannelFree(0)), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey<String>('onboarding-channel-add')),
      );
      await tester.pumpAndSettle();

      expect(radio.channelWrites, 1);
      expect(radio.slots[0].name, 'Ops');
      expect(radio.slots[0].secret, List<int>.filled(16, 0x21));
      expect(radio.slots[1].name, 'Other');
      expect(radio.slots[2].name, 'Public');
      expect(radio.slots[2].secret, const <int>[
        0x8b, 0x33, 0x87, 0xe9, 0xc5, 0xcd, 0xea, 0x6a, //
        0xc9, 0xe5, 0xed, 0xba, 0xa1, 0x15, 0xcd, 0x72,
      ]);
      expect(find.text(strings.onboardingChannelAdded), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('onboarding-channel-continue')),
      );
      await tester.pumpAndSettle();
      expect(controller.model.onboarding.stage, OnboardingStage.finish);
      expect(find.text(strings.onboardingFinishTitle), findsOneWidget);

      final beforeFinish = transport.sent.length;
      await tester.tap(find.byKey(const ValueKey<String>('onboarding-finish')));
      await tester.pumpAndSettle();
      expect(controller.model.onboarding.isDone, isTrue);
      expect(transport.sent.length, beforeFinish);
      expect((await opened.store.loadOnboarding())!.completed, isTrue);
      await opened.store.close();
    },
  );

  testWidgets('a different existing Public channel is left untouched', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio(maxChannels: 8);
    final radio = _FlowRadio()..install(transport);
    radio.slots[0] = _Slot('Public', List<int>.filled(16, 0x33));
    await controller.setOnboardingStage(OnboardingStage.channel);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    expect(find.text(strings.onboardingChannelOtherPublic(0)), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('onboarding-channel-add')),
      findsNothing,
    );
    expect(radio.channelWrites, 0);
    expect(radio.slots[0].secret, List<int>.filled(16, 0x33));
  });

  testWidgets('a channel write failure is re-read and not retried', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio(maxChannels: 8);
    final radio = _FlowRadio()
      ..failChannelWrite = true
      ..install(transport);
    await controller.setOnboardingStage(OnboardingStage.channel);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey<String>('onboarding-channel-add')),
    );
    await tester.pumpAndSettle();

    expect(radio.channelWrites, 1);
    expect(find.text(strings.onboardingChannelUnconfirmed), findsOneWidget);
    expect(controller.model.onboarding.stage, OnboardingStage.channel);
  });

  testWidgets('a live radio advances from the connect step to preset choice', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio(maxChannels: 8);
    _FlowRadio().install(transport);
    expect(controller.model.onboarding.stage, OnboardingStage.connect);

    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    expect(controller.model.onboarding.stage, OnboardingStage.radio);
    expect(find.text(strings.onboardingRadioTitle), findsOneWidget);
  });

  testWidgets('the channel step opens the existing first-contact editor', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio(maxChannels: 8);
    final radio = _FlowRadio()..install(transport);
    await controller.setOnboardingStage(OnboardingStage.channel);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey<String>('onboarding-add-contact')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ContactEditPage), findsOneWidget);
    expect(radio.channelWrites, 0);
    expect(radio.advertFrames, 0);
  });

  testWidgets('a node-name error stays on the step and is never retried', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio(maxChannels: 8);
    final radio = _FlowRadio()
      ..failNameWrite = true
      ..install(transport);
    await controller.setOnboardingStage(OnboardingStage.nodeName);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey<String>('onboarding-node-name')),
      'River',
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('onboarding-save-name')),
    );
    await tester.pumpAndSettle();

    expect(controller.model.onboarding.stage, OnboardingStage.nodeName);
    expect(find.text(strings.onboardingNameUnconfirmed), findsOneWidget);
    expect(radio.nodeName, 'drifty');
    expect(radio.advertFrames, 0);
    expect(
      transport.sent
          .where((Uint8List f) => f[0] == Command.setAdvertName)
          .length,
      1,
    );
  });

  testWidgets('path hash unsupported is shown as a partial success', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio(
      maxChannels: 8,
      firmwareCode: 9,
    );
    final radio = _FlowRadio()..install(transport, firmwareCode: 9);
    await controller.setOnboardingStage(OnboardingStage.radio);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(
        const ValueKey<String>('onboarding-preset-new-zealand-narrow'),
      ),
    );
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey<String>('onboarding-apply-preset')),
    );
    await tester.pumpAndSettle();
    await _confirmRadioWarning(tester);

    expect(controller.model.onboarding.stage, OnboardingStage.nodeName);
    expect(
      find.text(strings.onboardingPresetPathHashUnsupported),
      findsOneWidget,
    );
    expect(radio.radioParamFrames, 1);
    expect(radio.pathHashFrames, 0);
    expect(radio.freqKhz, 917375);
  });

  testWidgets(
    'onboarding Apply warns first; Cancel sends nothing and Confirm sends once',
    (tester) async {
      _bigScreen(tester);
      final (controller, transport) = await menuRadio(maxChannels: 8);
      final radio = _FlowRadio()..install(transport);
      await controller.setOnboardingStage(OnboardingStage.radio);
      await tester.pumpWidget(_app(controller));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(
          const ValueKey<String>('onboarding-preset-australia-narrow'),
        ),
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey<String>('onboarding-apply-preset')),
      );
      await tester.pumpAndSettle();

      expect(find.text(strings.radioParamsWarningTitle), findsOneWidget);
      expect(find.text(strings.radioParamsWarningBody), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('radio-params-cancel')),
      );
      await tester.pumpAndSettle();

      expect(radio.radioParamFrames, 0);
      expect(radio.pathHashFrames, 0);
      expect(controller.model.onboarding.stage, OnboardingStage.radio);
      expect(controller.model.device!.freqKhz, 867200);

      await tester.tap(
        find.byKey(const ValueKey<String>('onboarding-apply-preset')),
      );
      await tester.pumpAndSettle();
      await _confirmRadioWarning(tester);

      expect(radio.radioParamFrames, 1);
      expect(radio.pathHashFrames, 0);
      expect(controller.model.onboarding.stage, OnboardingStage.nodeName);
      expect(controller.model.device!.freqKhz, 916575);
      expect(find.text(strings.onboardingPresetApplied), findsOneWidget);
    },
  );

  testWidgets('a channel plan is re-read after reconnect to new contents', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio(maxChannels: 8);
    final radio = _FlowRadio()..install(transport);
    await controller.setOnboardingStage(OnboardingStage.channel);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();
    expect(find.text(strings.onboardingChannelFree(0)), findsOneWidget);

    // The link drops, and the next connection sees different slot contents.
    controller.model.setConnection(RadioConnection.disconnected);
    await tester.pumpAndSettle();
    radio.slots[0] = _Slot('Occupied', List<int>.filled(16, 0x41));
    controller.model.setConnection(RadioConnection.connected);
    await tester.pumpAndSettle();

    expect(find.text(strings.onboardingChannelFree(0)), findsNothing);
    expect(find.text(strings.onboardingChannelFree(1)), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey<String>('onboarding-channel-add')),
    );
    await tester.pumpAndSettle();

    expect(radio.channelWrites, 1);
    expect(radio.slots[0].name, 'Occupied');
    expect(radio.slots[0].secret, List<int>.filled(16, 0x41));
    expect(radio.slots[1].name, 'Public');
    expect(radio.slots[1].secret, meshcorePublicChannelSecret);
  });

  testWidgets('a channel plan is re-read after the radio identity changes', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio(maxChannels: 8);
    final radio = _FlowRadio()..install(transport);
    await controller.setOnboardingStage(OnboardingStage.channel);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();
    expect(find.text(strings.onboardingChannelFree(0)), findsOneWidget);

    radio.slots[0] = _Slot('Other radio slot', List<int>.filled(16, 0x42));
    controller.model.updateDevice(testModel().device!);
    await tester.pumpAndSettle();

    expect(find.text(strings.onboardingChannelFree(0)), findsNothing);
    expect(find.text(strings.onboardingChannelFree(1)), findsOneWidget);
  });

  testWidgets('the chosen slot is revalidated immediately before the write', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio(maxChannels: 8);
    final radio = _FlowRadio()..install(transport);
    await controller.setOnboardingStage(OnboardingStage.channel);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();
    expect(find.text(strings.onboardingChannelFree(0)), findsOneWidget);

    // Another client claims the slot after the scan, with no model event.
    radio.slots[0] = _Slot('Late', List<int>.filled(16, 0x43));
    await tester.tap(
      find.byKey(const ValueKey<String>('onboarding-channel-add')),
    );
    await tester.pumpAndSettle();

    expect(radio.channelWrites, 0);
    expect(radio.slots[0].name, 'Late');
    expect(radio.slots[0].secret, List<int>.filled(16, 0x43));
    expect(find.text(strings.onboardingChannelSlotTaken), findsOneWidget);
    expect(find.text(strings.onboardingChannelFree(0)), findsNothing);
    expect(find.text(strings.onboardingChannelFree(1)), findsOneWidget);
  });

  testWidgets(
    'a Public write with a lost response is reconciled from read-back',
    (tester) async {
      _bigScreen(tester);
      final opened = await _openStore();
      final (controller, transport) = await menuRadio(
        maxChannels: 8,
        store: opened.store,
      );
      final radio = _FlowRadio()
        ..loseChannelResponse = true
        ..install(transport);
      await controller.setOnboardingStage(OnboardingStage.channel);
      await tester.pumpWidget(_app(controller));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey<String>('onboarding-channel-add')),
      );
      await tester.pump();
      // The write applied on the radio, but its response never arrived.
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();

      expect(radio.channelWrites, 1);
      expect(radio.slots[0].name, 'Public');
      expect(radio.slots[0].secret, meshcorePublicChannelSecret);
      expect(find.text(strings.onboardingChannelAdded), findsOneWidget);

      final expectedHash = ChannelInfo(
        index: 0,
        name: meshcorePublicChannelName,
        secret: Uint8List.fromList(meshcorePublicChannelSecret),
      ).hash;
      expect(controller.model.channelById('0')?.hash, expectedHash);
      final stored = await opened.store.loadChannels();
      expect(stored.where((c) => c.id == '0').single.hash, expectedHash);

      await tester.tap(
        find.byKey(const ValueKey<String>('onboarding-channel-continue')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('onboarding-finish')));
      await tester.pumpAndSettle();
      expect(controller.model.onboarding.isDone, isTrue);
      expect(controller.model.channelById('0')?.hash, expectedHash);
      expect(
        (await opened.store.loadChannels())
            .where((c) => c.id == '0')
            .single
            .hash,
        expectedHash,
      );
      await opened.store.close();
    },
  );
}
