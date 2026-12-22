import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/manual_help.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/settings/radio_settings_page.dart';
import 'package:meshbase/features/tools/stats_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'menu_helpers.dart';

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: home);

void _bigScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 5600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets(
    'radio settings keeps the optional rows it can read when one fails',
    (tester) async {
      _bigScreen(tester);
      final (controller, transport) = await menuRadio();
      final base = transport.onSend!;
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.getAutoAddConfig) {
          transport.emit(<int>[PacketCode.error, ErrorCode.notFound]);
        } else {
          base(frame);
        }
      };
      await tester.pumpWidget(_app(RadioSettingsPage(controller: controller)));
      await tester.pumpAndSettle();

      expect(
        tester.widget<ManualHelpButton>(find.byType(ManualHelpButton)).topic,
        ManualTopic.tuning,
      );
      expect(find.textContaining('433.000 MHz'), findsOneWidget);
      expect(
        find.textContaining('RX delay 500, airtime factor 1500'),
        findsOneWidget,
      );
      expect(find.textContaining('All types'), findsNothing);
      expect(find.textContaining(strings.loadFailed), findsNothing);
    },
  );

  testWidgets('stats marks one unavailable section instead of failing all', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio();
    final base = transport.onSend!;
    transport.onSend = (Uint8List frame) {
      if (frame[0] == Command.getStats && frame[1] == 1) {
        transport.emit(<int>[PacketCode.error, ErrorCode.unsupportedCommand]);
      } else {
        base(frame);
      }
    };
    await tester.pumpWidget(_app(StatsPage(controller: controller)));
    await tester.pumpAndSettle();

    expect(find.textContaining('4.10 V'), findsOneWidget);
    expect(find.text(strings.notAvailableOnFirmware), findsOneWidget);
    expect(find.text(strings.loadFailed), findsNothing);
  });
}
