import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/settings/settings_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'menu_helpers.dart';

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: home);

void _bigScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 5200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _drainSnackbars(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.tap(find.text(Strings.saveAction));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('maintenance rows open their dialogs and send commands', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio();
    await tester.pumpWidget(
      _app(SettingsPage(model: controller.model, controller: controller)),
    );
    await tester.pumpAndSettle();

    // BLE PIN: invalid first, then a six-digit value.
    await tester.tap(find.text(Strings.pinRow));
    await tester.pumpAndSettle();
    await _save(tester, '123');
    expect(find.text(Strings.invalidValue), findsOneWidget);
    await _drainSnackbars(tester);

    await tester.tap(find.text(Strings.pinRow));
    await tester.pumpAndSettle();
    await _save(tester, '123456');
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.setPin).single,
      Commands.setPin(123456).encode(),
    );
    expect(find.text(Strings.pinTakesEffectAtBoot), findsOneWidget);
    await _drainSnackbars(tester);

    // Export is disabled by this firmware build.
    await tester.tap(find.text(Strings.exportPrivateKeyRow));
    await tester.pumpAndSettle();
    expect(find.text(Strings.disabledFeature), findsOneWidget);
    await _drainSnackbars(tester);

    // Import validates the 64-byte key, then reports the disabled feature.
    await tester.tap(find.text(Strings.importPrivateKeyRow));
    await tester.pumpAndSettle();
    await _save(tester, 'abc');
    expect(find.text(Strings.invalidValue), findsOneWidget);
    await _drainSnackbars(tester);

    await tester.tap(find.text(Strings.importPrivateKeyRow));
    await tester.pumpAndSettle();
    await _save(tester, '11' * 64);
    expect(
      transport.sent
          .where((Uint8List f) => f[0] == Command.importPrivateKey)
          .single,
      Commands.importPrivateKey(List<int>.filled(64, 0x11)).encode(),
    );
    expect(find.text(Strings.disabledFeature), findsOneWidget);
    await _drainSnackbars(tester);

    // Reboot: cancel, then confirm.
    await tester.tap(find.text(Strings.rebootRow));
    await tester.pumpAndSettle();
    expect(find.text(Strings.rebootConfirmTitle), findsOneWidget);
    await tester.tap(find.text(Strings.cancelAction));
    await tester.pumpAndSettle();
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.reboot),
      isEmpty,
    );

    await tester.tap(find.text(Strings.rebootRow));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, Strings.rebootRow));
    await tester.pumpAndSettle();
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.reboot),
      hasLength(1),
    );
    expect(find.text(Strings.commandSent), findsOneWidget);
    await _drainSnackbars(tester);

    // Factory reset: cancel, then confirm.
    await tester.tap(find.text(Strings.factoryResetRow));
    await tester.pumpAndSettle();
    expect(find.text(Strings.factoryResetConfirmTitle), findsOneWidget);
    await tester.tap(find.text(Strings.cancelAction));
    await tester.pumpAndSettle();
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.factoryReset),
      isEmpty,
    );

    await tester.tap(find.text(Strings.factoryResetRow));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, Strings.factoryResetRow));
    await tester.pumpAndSettle();
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.factoryReset),
      hasLength(1),
    );
    expect(find.text(Strings.commandSent), findsOneWidget);
  });
}
