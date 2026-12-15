import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/settings/settings_page.dart';

Widget _app(AppModel model) => MaterialApp(
  theme: MeshbaseTheme.dark(),
  home: SettingsPage(model: model),
);

void main() {
  group('settings', () {
    testWidgets('the MeshCore tab shows the radio, battery and network data', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final model = AppModel.demo();
      await tester.pumpWidget(_app(model));
      await tester.pumpAndSettle();

      await tester.tap(find.text(Strings.meshCoreTab));
      await tester.pumpAndSettle();

      expect(find.text('Heltec V3 (demo)'), findsOneWidget);
      expect(find.text('v1.19.0'), findsOneWidget);
      expect(find.text('drifty'), findsOneWidget);
      expect(find.text('867.200 MHz'), findsOneWidget);
      expect(find.text('62.5 kHz'), findsOneWidget);
      expect(find.text('SF7'), findsOneWidget);
      expect(find.text('5/5'), findsOneWidget);
      expect(find.text('22 dBm'), findsOneWidget);
      expect(find.text('4.15 V'), findsOneWidget);
      expect(find.text('128 / 2048 KB'), findsOneWidget);
      expect(find.text('8'), findsOneWidget);
      expect(find.text('100'), findsOneWidget);
    });

    testWidgets('the App tab shows the theme and about rows', (tester) async {
      final model = AppModel.demo();
      await tester.pumpWidget(_app(model));

      expect(find.text(Strings.themeLabel), findsOneWidget);
      expect(find.text(Strings.themeDark), findsOneWidget);
      expect(find.text(Strings.versionLabel), findsOneWidget);
      expect(find.text(SettingsPage.appVersion), findsOneWidget);
      expect(find.text(Strings.licencesLabel), findsOneWidget);
    });

    testWidgets('a disconnected radio is stated plainly', (tester) async {
      final model = AppModel.demo();
      model.connection = RadioConnection.disconnected;
      await tester.pumpWidget(_app(model));
      await tester.pumpAndSettle();

      await tester.tap(find.text(Strings.meshCoreTab));
      await tester.pumpAndSettle();
      expect(find.text(Strings.radioDisconnectedBar), findsOneWidget);
    });

    testWidgets('a demo model shows the demo banner', (tester) async {
      final model = AppModel.demo();
      await tester.pumpWidget(_app(model));
      await tester.pumpAndSettle();

      await tester.tap(find.text(Strings.meshCoreTab));
      await tester.pumpAndSettle();

      expect(find.text(Strings.demoRadioNote), findsOneWidget);
    });

    testWidgets(
      'a connected real radio hides the demo banner and offers disconnect',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final model = AppModel.demo();
        model.demoMode = false;
        final controller = RadioController(model);
        await tester.pumpWidget(
          MaterialApp(
            theme: MeshbaseTheme.dark(),
            home: SettingsPage(model: model, controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(Strings.meshCoreTab));
        await tester.pumpAndSettle();

        expect(find.text(Strings.demoRadioNote), findsNothing);
        expect(
          find.text(Strings.connectedTo(model.device.name)),
          findsOneWidget,
        );
        expect(find.text(Strings.disconnectAction), findsOneWidget);
        expect(find.text(Strings.connectRadio), findsNothing);
      },
    );
  });
}
