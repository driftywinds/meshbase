import 'package:flutter/services.dart';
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
  await tester.tap(find.text(strings.saveAction));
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
    await tester.tap(find.text(strings.pinRow));
    await tester.pumpAndSettle();
    await _save(tester, '123');
    expect(find.text(strings.invalidValue), findsOneWidget);
    await _save(tester, '123456');
    expect(find.text(strings.confirmPinTitle), findsOneWidget);
    await _save(tester, '123456');
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.setPin).single,
      Commands.setPin(123456).encode(),
    );
    expect(find.text(strings.pinTakesEffectAtBoot), findsOneWidget);
    await _drainSnackbars(tester);

    // Export is disabled by this firmware build.
    await tester.tap(find.text(strings.exportPrivateKeyRow));
    await tester.pumpAndSettle();
    expect(find.text(strings.disabledFeature), findsOneWidget);
    await _drainSnackbars(tester);

    // Import validates the 64-byte key, then reports the disabled feature.
    await tester.tap(find.text(strings.importPrivateKeyRow));
    await tester.pumpAndSettle();
    await _save(tester, 'abc');
    expect(find.text(strings.invalidValue), findsOneWidget);
    await tester.tap(find.text(strings.cancelAction));
    await tester.pumpAndSettle();

    await tester.tap(find.text(strings.importPrivateKeyRow));
    await tester.pumpAndSettle();
    await _save(tester, '11' * 64);
    expect(find.text(strings.importPrivateKeyConfirmTitle), findsOneWidget);
    await tester.tap(
      find.widgetWithText(TextButton, strings.importPrivateKeyAction),
    );
    await tester.pumpAndSettle();
    expect(
      transport.sent
          .where((Uint8List f) => f[0] == Command.importPrivateKey)
          .single,
      Commands.importPrivateKey(List<int>.filled(64, 0x11)).encode(),
    );
    expect(find.text(strings.disabledFeature), findsOneWidget);
    await _drainSnackbars(tester);

    // Reboot: cancel, then confirm.
    await tester.tap(find.text(strings.rebootRow));
    await tester.pumpAndSettle();
    expect(find.text(strings.rebootConfirmTitle), findsOneWidget);
    await tester.tap(find.text(strings.cancelAction));
    await tester.pumpAndSettle();
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.reboot),
      isEmpty,
    );

    await tester.tap(find.text(strings.rebootRow));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, strings.rebootRow));
    await tester.pumpAndSettle();
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.reboot),
      hasLength(1),
    );
    expect(find.text(strings.commandSent), findsOneWidget);
    await _drainSnackbars(tester);

    // Factory reset: cancel, then confirm.
    await tester.tap(find.text(strings.factoryResetRow));
    await tester.pumpAndSettle();
    expect(find.text(strings.factoryResetConfirmTitle), findsOneWidget);
    final size = tester.view.physicalSize;
    tester.view.physicalSize = Size(
      size.width,
      320 * tester.view.devicePixelRatio,
    );
    await tester.pumpAndSettle();
    expect(find.text(strings.cancelAction).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text(strings.cancelAction));
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.factoryReset),
      isEmpty,
    );

    await tester.tap(find.text(strings.factoryResetRow));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, strings.factoryResetRow));
    await tester.pumpAndSettle();
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.factoryReset),
      hasLength(1),
    );
    expect(find.text(strings.commandSent), findsOneWidget);
  });

  testWidgets('private key export needs confirmation, lock and a reveal', (
    tester,
  ) async {
    _bigScreen(tester);
    final secureCalls = mockSecureDisplay();
    final (controller, transport) = await menuRadio();
    final base = transport.onSend!;
    transport.onSend = (Uint8List frame) {
      if (frame[0] == Command.exportPrivateKey) {
        transport.emit(<int>[
          PacketCode.privateKey,
          ...List<int>.filled(64, 0x11),
        ]);
      } else {
        base(frame);
      }
    };
    await tester.pumpWidget(
      _app(SettingsPage(model: controller.model, controller: controller)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(strings.exportPrivateKeyRow));
    await tester.pumpAndSettle();
    expect(find.text(strings.exportPrivateKeyConfirmTitle), findsOneWidget);
    expect(find.text('11' * 64), findsNothing);

    await tester.tap(
      find.widgetWithText(TextButton, strings.exportPrivateKeyAction),
    );
    await tester.pumpAndSettle();
    expect(
      secureCalls.map((MethodCall c) => c.method),
      containsAll(<String>['authenticate', 'protect']),
    );
    expect(find.text(strings.revealAction), findsOneWidget);
    expect(find.text('11' * 64), findsNothing);

    await tester.tap(find.text(strings.revealAction));
    await tester.pump();
    expect(find.textContaining('11111111 11111111'), findsOneWidget);
    await tester.tap(find.text(strings.closeAction));
    await tester.pumpAndSettle();
    expect(secureCalls.map((MethodCall c) => c.method), contains('unprotect'));
  });
}
