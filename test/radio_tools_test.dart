import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/settings/radio_settings_page.dart';
import 'package:meshbase/features/settings/settings_page.dart';
import 'package:meshbase/features/tools/cli_console_page.dart';
import 'package:meshbase/features/tools/custom_vars_page.dart';
import 'package:meshbase/features/tools/radio_trends_page.dart';
import 'package:meshbase/features/tools/stats_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';

import 'radio_controller_test.dart' show scriptedTransport;

List<int> le16(int value) => <int>[value & 0xFF, (value >> 8) & 0xFF];

List<int> le32(int value) => <int>[
  value & 0xFF,
  (value >> 8) & 0xFF,
  (value >> 16) & 0xFF,
  (value >> 24) & 0xFF,
];

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: home);

void _bigScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// Attaches a controller to the scripted handshake transport and layers the
/// tool/stat responses on top of it.
Future<(RadioController, FakeTransport)> _connected({
  int autoAddMask = 0x1F,
  int autoAddHops = 3,
  int rxDelay = 500,
  int airtimeFactor = 1500,
}) async {
  final controller = RadioController(AppModel());
  final transport = scriptedTransport();
  final base = transport.onSend!;
  transport.onSend = (Uint8List frame) {
    switch (frame[0]) {
      case Command.getAutoAddConfig:
        transport.emit(<int>[0x19, autoAddMask, autoAddHops]);
      case Command.getTuningParams:
        transport.emit(<int>[0x17, ...le32(rxDelay), ...le32(airtimeFactor)]);
      case Command.getDefaultFloodScope:
        transport.emit(<int>[0x1C]);
      case Command.getAllowedRepeatFreq:
        transport.emit(<int>[0x1A, ...le32(433000), ...le32(433000)]);
      case Command.runCliCommand:
        transport.emit(<int>[0x1D, ...'ver 1.19.0'.codeUnits]);
      case Command.getStats:
        if (frame[1] == 0) {
          transport.emit(<int>[
            0x18,
            0,
            ...le16(4100),
            ...le32(3600),
            ...le16(0),
            0,
          ]);
        } else if (frame[1] == 1) {
          transport.emit(<int>[
            0x18,
            1,
            ...le16(0xFFF0),
            0xBE,
            0xF4,
            ...le32(10),
            ...le32(20),
          ]);
        } else {
          transport.emit(<int>[
            0x18,
            2,
            ...le32(11),
            ...le32(22),
            ...le32(33),
            ...le32(44),
            ...le32(55),
            ...le32(66),
            ...le32(77),
          ]);
        }
      case Command.getCustomVars:
        transport.emit(<int>[0x15, ...'gps:1,gps_interval:30'.codeUnits]);
      case Command.setRadioParams:
        transport.emit(<int>[0x00]);
      default:
        base(frame);
    }
  };
  await controller.attach(transport);
  return (controller, transport);
}

void main() {
  test(
    'radio summaries exclude unavailable readings and retain negative values',
    () {
      expect(trendSummary([null, null]), isNull);
      expect(trendSummary([-16, null, -14]), (
        low: -16,
        high: -14,
        mean: -15.0,
      ));
      expect(trendSummary([4100]), (low: 4100, high: 4100, mean: 4100.0));
    },
  );
  test(
    'auto-add config uses the documented bit words and keeps raw unknowns',
    () {
      String label(int mask, int hops, {bool manualAdd = true}) =>
          autoAddConfigLabel(mask, hops, manualAdd: manualAdd);
      // BaseChatMesh.cpp:167: 0 = no limit, 1 = direct, N = up to N-1 hops.
      expect(label(0, 0), 'None · no hop limit');
      expect(label(0x1F, 3), 'All types · overwrite oldest · up to 2 hops');
      expect(label(6, 2), 'Chat, repeater · up to 1 hop');
      expect(label(0x02, 1), 'Chat · direct only');
      expect(label(0x20, 2), 'mask 32, hop value 2');
      // MyMesh::shouldAutoAddContactType ignores the type bits here.
      expect(label(0, 0, manualAdd: false), 'All types · no hop limit');
    },
  );
  group('radio settings and tools', () {
    testWidgets('the MeshCore tab lists the tools once a radio is connected', (
      tester,
    ) async {
      _bigScreen(tester);
      final (controller, _) = (await tester.runAsync(_connected))!;
      await tester.pumpWidget(
        _app(SettingsPage(model: controller.model, controller: controller)),
      );
      await tester.tap(find.text(strings.meshCoreTab));
      await tester.pumpAndSettle();

      expect(find.text(strings.radioSettingsTitle), findsOneWidget);
      expect(find.text(strings.cliConsoleTitle), findsOneWidget);
      expect(find.text(strings.statsTitle), findsOneWidget);
      expect(find.text(strings.customVarsTitle), findsOneWidget);

      await tester.tap(find.text(strings.cliConsoleTitle));
      await tester.pumpAndSettle();
      expect(find.textContaining(strings.cliWelcome), findsOneWidget);
    });

    testWidgets('radio settings loads the extras and writes new frequency', (
      tester,
    ) async {
      _bigScreen(tester);
      final (controller, transport) = (await tester.runAsync(_connected))!;
      await tester.pumpWidget(_app(RadioSettingsPage(controller: controller)));
      await tester.pumpAndSettle();

      expect(find.textContaining('up to 2 hops'), findsOneWidget);
      expect(
        find.textContaining('RX delay 500, airtime factor 1500'),
        findsOneWidget,
      );
      expect(find.textContaining('433.000 MHz'), findsOneWidget);

      await tester.tap(find.text(strings.frequencyLabel));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '868.000');
      await tester.tap(find.text(strings.saveAction));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('radio-params-confirm')),
      );
      await tester.pumpAndSettle();

      final setFrames = transport.sent
          .where((Uint8List f) => f[0] == Command.setRadioParams)
          .toList();
      expect(setFrames, isNotEmpty);
      expect(
        setFrames.last,
        Commands.setRadioParams(
          freqKhz: 868000,
          bandwidthHz: 62500,
          spreadingFactor: 7,
          codingRate: 5,
          repeat: false,
        ).encode(),
      );
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('radio settings spells out zero auto-add and tuning values', (
      tester,
    ) async {
      _bigScreen(tester);
      final (controller, _) = (await tester.runAsync(
        () => _connected(
          autoAddMask: 0,
          autoAddHops: 0,
          rxDelay: 0,
          airtimeFactor: 1000,
        ),
      ))!;
      await tester.pumpWidget(_app(RadioSettingsPage(controller: controller)));
      await tester.pumpAndSettle();

      expect(find.textContaining('no hop limit'), findsOneWidget);
      expect(
        find.textContaining('RX delay 0, airtime factor 1000'),
        findsOneWidget,
      );
    });

    testWidgets('spreading factor takes one prompt and writes the new value', (
      tester,
    ) async {
      _bigScreen(tester);
      final (controller, transport) = (await tester.runAsync(_connected))!;
      await tester.pumpWidget(_app(RadioSettingsPage(controller: controller)));
      await tester.pumpAndSettle();
      final device = controller.model.device!;

      await tester.tap(find.text(strings.spreadingFactorLabel));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '8');
      await tester.tap(find.text(strings.saveAction));
      await tester.pumpAndSettle();
      expect(find.text(strings.radioParamsWarningTitle), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('radio-params-confirm')),
      );
      await tester.pumpAndSettle();

      final sent = transport.sent
          .where((Uint8List f) => f[0] == Command.setRadioParams)
          .single;
      expect(
        sent,
        Commands.setRadioParams(
          freqKhz: device.freqKhz,
          bandwidthHz: device.bwHz,
          spreadingFactor: 8,
          codingRate: device.cr,
          repeat: device.repeat,
        ).encode(),
      );
      // The nested prompt is gone: we are back on the settings list.
      expect(find.text(strings.spreadingFactorLabel), findsOneWidget);
    });

    testWidgets('radio settings refuses an out-of-range frequency', (
      tester,
    ) async {
      _bigScreen(tester);
      final (controller, transport) = (await tester.runAsync(_connected))!;
      await tester.pumpWidget(_app(RadioSettingsPage(controller: controller)));
      await tester.pumpAndSettle();
      final before = transport.sent
          .where((Uint8List f) => f[0] == Command.setRadioParams)
          .length;

      await tester.tap(find.text(strings.frequencyLabel));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '3000.000');
      await tester.tap(find.text(strings.saveAction));
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(
        field.decoration!.helperText,
        'MHz, 150.000 to 2500.000 · now 867.200',
      );
      expect(field.decoration!.errorText, strings.invalidValue);
      expect(field.controller!.text, '3000.000');
      expect(
        transport.sent
            .where((Uint8List f) => f[0] == Command.setRadioParams)
            .length,
        before,
      );
    });

    testWidgets('radio settings refuses repeat outside the allowed ranges', (
      tester,
    ) async {
      _bigScreen(tester);
      final (controller, transport) = (await tester.runAsync(_connected))!;
      await tester.pumpWidget(_app(RadioSettingsPage(controller: controller)));
      await tester.pumpAndSettle();
      final before = transport.sent
          .where((Uint8List f) => f[0] == Command.setRadioParams)
          .length;

      await tester.tap(find.widgetWithText(SwitchListTile, strings.repeatRow));
      await tester.pumpAndSettle();

      expect(find.text(strings.repeatNeedsAllowedFrequency), findsOneWidget);
      expect(
        transport.sent
            .where((Uint8List f) => f[0] == Command.setRadioParams)
            .length,
        before,
      );
    });

    testWidgets('the CLI console shows the reply', (tester) async {
      final (controller, _) = (await tester.runAsync(_connected))!;
      await tester.pumpWidget(_app(CliConsolePage(controller: controller)));

      await tester.enterText(find.byType(TextField), 'ver');
      await tester.tap(find.text(strings.sendAction));
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('ver 1.19.0'), findsOneWidget);
    });

    testWidgets('CLI console enforces the UTF-8 160-byte budget', (
      tester,
    ) async {
      final (controller, transport) = (await tester.runAsync(_connected))!;
      await tester.pumpWidget(_app(CliConsolePage(controller: controller)));
      int cliFrames() => transport.sent
          .where((Uint8List f) => f[0] == Command.runCliCommand)
          .length;
      final before = cliFrames();

      // 160 ASCII bytes fit exactly and are sent whole.
      final fits = 'a' * maxTextLength;
      await tester.enterText(find.byType(TextField), fits);
      await tester.pump();
      expect(
        find.text(strings.messageByteCounter(maxTextLength, maxTextLength)),
        findsOneWidget,
      );
      await tester.tap(find.text(strings.sendAction));
      await tester.pump();
      expect(cliFrames(), before + 1);
      final frame = transport.sent.lastWhere(
        (Uint8List f) => f[0] == Command.runCliCommand,
      );
      expect(frame.length - 1, maxTextLength);

      // Multi-byte characters count by UTF-8 bytes: 157 ASCII + 🛰 (4 bytes)
      // is 161 bytes, over budget. Send is disabled and the draft is kept.
      final tooLong = '${'a' * 157}🛰';
      await tester.enterText(find.byType(TextField), tooLong);
      await tester.pump();
      expect(find.text(strings.bytesOverShorten(1)), findsOneWidget);
      final send = tester.widget<TextButton>(
        find.widgetWithText(TextButton, strings.sendAction),
      );
      expect(send.onPressed, isNull);
      await tester.tap(find.text(strings.sendAction), warnIfMissed: false);
      await tester.pump();
      expect(cliFrames(), before + 1);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        tooLong,
      );

      // Two bytes left gives the shortened warning with the unsent draft.
      final near = '${'a' * 154}🛰';
      await tester.enterText(find.byType(TextField), near);
      await tester.pump();
      expect(find.text(strings.bytesLeftShorten(2)), findsOneWidget);
    });

    testWidgets('statistics renders core, radio and packet values', (
      tester,
    ) async {
      _bigScreen(tester);
      final (controller, _) = (await tester.runAsync(_connected))!;
      await tester.pumpWidget(_app(StatsPage(controller: controller)));
      await tester.pumpAndSettle();

      expect(find.text('4.10 V'), findsOneWidget);
      expect(find.text('1h 0m'), findsOneWidget);
      expect(find.text('-3.00 dB'), findsOneWidget);
      expect(find.text('77'), findsOneWidget);
      expect(find.text(strings.batteryLiveStatsLabel), findsOneWidget);
      expect(find.text('10s'), findsOneWidget);
      expect(find.text('20s'), findsOneWidget);
    });

    testWidgets('radio trends are opt-in, serial and stop on leaving', (
      tester,
    ) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final (controller, transport) = (await tester.runAsync(_connected))!;
      await tester.pumpWidget(_app(StatsPage(controller: controller)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Live radio trends'));
      await tester.pumpAndSettle();
      final start = transport.sent.length;
      List<int> requests() => transport.sent
          .skip(start)
          .where((f) => f.first == Command.getStats)
          .map((f) => f[1])
          .toList();
      await tester.pump(const Duration(seconds: 12));
      expect(requests(), isEmpty);
      await tester.tap(find.text('Start sampling'));
      await tester.pumpAndSettle();
      expect(requests(), [1, 0]);
      expect(find.text('4100 mV'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(requests(), [1, 0, 1, 0]);
      await tester.tap(find.text('Stop sampling'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 12));
      expect(requests(), hasLength(4));
      await tester.tap(find.text('Start new session'));
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 12));
      expect(requests(), hasLength(6));
      expect(find.textContaining('became inactive'), findsOneWidget);
      await tester.tap(find.text('Start new session'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 12));
      expect(requests(), hasLength(8));
    });

    testWidgets(
      'radio switch while reading noise cancels the battery request',
      (tester) async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        final (controller, transport) = (await tester.runAsync(_connected))!;
        await tester.pumpWidget(_app(StatsPage(controller: controller)));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Live radio trends'));
        await tester.pumpAndSettle();
        final base = transport.onSend!;
        final requests = <int>[];
        transport.onSend = (frame) {
          if (frame.first == Command.getStats) {
            requests.add(frame[1]);
            controller.model.setConnection(RadioConnection.disconnected);
          }
          base(frame);
        };
        await tester.tap(find.text('Start sampling'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 12));
        expect(requests, [1]);
        expect(find.textContaining('Connection changed'), findsOneWidget);
        expect(find.text('4100 mV'), findsNothing);
      },
    );

    testWidgets('custom variables lists values from the radio', (tester) async {
      final (controller, _) = (await tester.runAsync(_connected))!;
      await tester.pumpWidget(_app(CustomVarsPage(controller: controller)));
      await tester.pumpAndSettle();

      expect(find.text('gps'), findsOneWidget);
      expect(find.text('gps_interval'), findsOneWidget);
      expect(find.text('30'), findsOneWidget);
    });
  });
}
