import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/result_sheet.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/contacts/contact_detail_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'menu_helpers.dart';

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: home);

void _bigScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 3600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpContact(
  WidgetTester tester, {
  required AppModel model,
  required String contactId,
  required dynamic controller,
}) async {
  await tester.pumpWidget(
    _app(
      ContactDetailPage(
        model: model,
        contactId: contactId,
        controller: controller,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'contact details make radio-reported raw fields directly copyable',
    (tester) async {
      _bigScreen(tester);
      final model = AppModel();
      model.ensureContact(
        const ContactView(
          id: '010203040506',
          name: 'Copied field',
          type: ContactType.chat,
          publicKeyHex: '0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20',
          flags: 0x11,
          outPathHex: 'aa11bb22cc33',
          outPathLen: 2,
          latE6: 30788380,
          lonE6: 76736760,
        ),
      );
      await _pumpContact(
        tester,
        model: model,
        contactId: '010203040506',
        controller: null,
      );
      for (final row in tester.widgetList<RawValueRow>(
        find.byType(RawValueRow),
      )) {
        if (row.label != strings.publicKeyLabel) {
          expect(row.caption, isNotNull, reason: row.label);
        }
      }
      expect(
        find.text(
          '0102 0304 0506 0708 090a 0b0c 0d0e 0f10 '
          '1112 1314 1516 1718 191a 1b1c 1d1e 1f20',
        ),
        findsOneWidget,
      );
      expect(find.text('aa11 bb22 cc33'), findsOneWidget);
      expect(find.text('Favourite, Allow remote CLI'), findsOneWidget);
      expect(find.text('30.78838, 76.73676'), findsOneWidget);

      final copied = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (
        MethodCall call,
      ) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      for (final label in <String>[
        strings.pathBytesLabel,
        strings.flagsLabel,
        strings.positionLabel,
        strings.publicKeyLabel,
      ]) {
        final copy = find.byTooltip(strings.copyFieldValue(label));
        expect(copy, findsOneWidget, reason: label);
        await tester.tap(copy);
        await tester.pump();
      }
      expect(copied, <String>[
        'aa11bb22cc33',
        'Favourite, Allow remote CLI',
        '30.78838, 76.73676',
        '0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20',
      ]);
    },
  );

  testWidgets(
    'chat contact tools run refresh, telemetry, path, binary and share',
    (tester) async {
      _bigScreen(tester);
      final (controller, transport) = await menuRadio();
      final model = controller.model;
      await _pumpContact(
        tester,
        model: model,
        contactId: '010203040506',
        controller: controller,
      );

      // Refresh from radio.
      await tester.tap(find.text(strings.refreshContactAction));
      await tester.pumpAndSettle();
      expect(
        transport.sent.where((Uint8List f) => f[0] == Command.getContactByKey),
        hasLength(1),
      );
      expect(find.text(strings.changeApplied), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Telemetry.
      await tester.tap(find.text(strings.telemetryAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.textContaining(strings.telemetryTitle), findsWidgets);
      expect(find.byType(ResultSheet), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('result-copy-all')),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip(strings.closeAction));
      await tester.pumpAndSettle();

      // Trace without a known path says why.
      await tester.tap(find.text(strings.tracePathAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(strings.tracePathNeedsPath), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Path discovery opens its dialog; cancel leaves the contact alone.
      await tester.tap(find.text(strings.pathDiscoveryAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.textContaining(strings.pathOutLabel), findsOneWidget);
      await tester.tap(find.text(strings.cancelAction));
      await tester.pumpAndSettle();

      // Cached advert path dialog.
      await tester.tap(find.text(strings.advertPathAction));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(strings.advertPathReceivedLabel),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip(strings.closeAction));
      await tester.pumpAndSettle();

      // Binary and anonymous requests validate hex, then show the reply.
      for (final action in <String>[strings.binaryAction, strings.anonAction]) {
        await tester.tap(find.text(action));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'zz');
        await tester.tap(find.text(strings.saveAction));
        await tester.pumpAndSettle();
        expect(find.text(strings.invalidValue), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        await tester.tap(find.text(action));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '0102');
        await tester.tap(find.text(strings.saveAction));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle();
        expect(find.textContaining('pong'), findsOneWidget);
        await tester.tap(find.byTooltip(strings.closeAction));
        await tester.pumpAndSettle();
      }

      // Share and export.
      await tester.tap(find.text(strings.shareContactAction));
      await tester.pumpAndSettle();
      expect(
        transport.sent.where((Uint8List f) => f[0] == Command.shareContact),
        hasLength(1),
      );
      expect(find.text(strings.sharedAction), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await tester.tap(find.text(strings.exportContactAction));
      await tester.pumpAndSettle();
      expect(find.textContaining(strings.exportedContactTitle), findsOneWidget);
      expect(find.byType(ResultSheet), findsOneWidget);
      await tester.tap(find.byTooltip(strings.closeAction));
      await tester.pumpAndSettle();
    },
  );

  testWidgets('repeater admin tools unlock only after a successful login', (
    tester,
  ) async {
    _bigScreen(tester);
    final passwords = MemoryAdminPasswordStore();
    final (controller, transport) = await menuRadio(passwords: passwords);
    final model = controller.model;
    const id = 'aa11aa11aa11';
    const pubKey =
        'aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11';
    model.ensureContact(
      const ContactView(
        id: id,
        name: 'Admin repeater',
        type: ContactType.repeater,
        publicKeyHex: pubKey,
      ),
    );
    await _pumpContact(
      tester,
      model: model,
      contactId: id,
      controller: controller,
    );

    // Locked: the non-admin tools stay, but login is the only admin row.
    expect(find.text(strings.loginAction), findsOneWidget);
    expect(find.text(strings.logoutAction), findsNothing);
    expect(find.text(strings.statusAction), findsNothing);
    expect(find.text(strings.cliTranscriptAction), findsNothing);
    expect(find.text(strings.binaryAction), findsNothing);
    expect(find.text(strings.anonAction), findsNothing);
    expect(find.text(strings.telemetryAction), findsOneWidget);

    // Remember the password on a successful login.
    await tester.tap(find.text(strings.loginAction));
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(AlertDialog, strings.loginAction),
      findsOneWidget,
    );
    expect(find.text(strings.rememberPasswordLabel), findsOneWidget);
    final rememberRow = find.widgetWithText(
      SwitchListTile,
      strings.rememberPasswordLabel,
    );
    expect(
      tester.getTopLeft(rememberRow).dy -
          tester.getBottomLeft(find.byType(TextField)).dy,
      greaterThanOrEqualTo(12),
    );
    expect(
      tester.widget<AlertDialog>(find.byType(AlertDialog)).scrollable,
      isTrue,
    );
    await tester.enterText(find.byType(TextField), 'secret');
    await tester.tap(find.text(strings.rememberPasswordLabel));
    await tester.pump();
    await tester.tap(find.text(strings.saveAction));
    await tester.pumpAndSettle();
    expect(find.text(strings.loginSuccess), findsOneWidget);
    expect(controller.isLoggedIn(id), isTrue);
    expect(passwords.values[pubKey], 'secret');
    expect(find.text(strings.loginAction), findsNothing);
    expect(find.text(strings.logoutAction), findsOneWidget);
    expect(find.text(strings.statusAction), findsOneWidget);
    expect(find.text(strings.cliTranscriptAction), findsOneWidget);
    expect(find.text(strings.binaryAction), findsOneWidget);
    expect(find.text(strings.anonAction), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Request status.
    await tester.tap(find.text(strings.statusAction));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(find.textContaining('ok'), findsOneWidget);
    await tester.tap(find.byTooltip(strings.closeAction));
    await tester.pumpAndSettle();

    // CLI transcript opens for an infrastructure node.
    await tester.tap(find.text(strings.cliTranscriptAction));
    await tester.pumpAndSettle();
    expect(
      find.text('Admin repeater · ${strings.cliPageTitle}'),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Log out again.
    await tester.tap(find.text(strings.logoutAction));
    await tester.pumpAndSettle();
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.logout),
      hasLength(1),
    );
    expect(controller.isLoggedIn(id), isFalse);
    expect(find.text(strings.loggedOut), findsOneWidget);
    expect(find.text(strings.loginAction), findsOneWidget);
    expect(find.text(strings.logoutAction), findsNothing);
    expect(find.text(strings.statusAction), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // A future login dialog is prefilled with the remembered password.
    await tester.tap(find.text(strings.loginAction));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'secret');
    final remember = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
    expect(remember.value, isTrue);
    await tester.tap(find.text(strings.cancelAction));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'a rejected login keeps admin tools hidden and does not save the password',
    (tester) async {
      _bigScreen(tester);
      final passwords = MemoryAdminPasswordStore();
      final (controller, transport) = await menuRadio(passwords: passwords);
      final base = transport.onSend!;
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.sendLogin) {
          final prefix = frame.sublist(1, 7);
          transport.emit(<int>[0x06, 0, ...le32(0x55), ...le32(1000)]);
          transport.emit(<int>[PushCode.loginFail, 0, ...prefix]);
        } else {
          base(frame);
        }
      };
      const id = 'aa11aa11aa11';
      const pubKey =
          'aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11';
      controller.model.ensureContact(
        const ContactView(
          id: id,
          name: 'Admin repeater',
          type: ContactType.repeater,
          publicKeyHex: pubKey,
        ),
      );
      await _pumpContact(
        tester,
        model: controller.model,
        contactId: id,
        controller: controller,
      );
      await tester.tap(find.text(strings.loginAction));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'wrong');
      await tester.tap(find.text(strings.rememberPasswordLabel));
      await tester.pump();
      await tester.tap(find.text(strings.saveAction));
      await tester.pumpAndSettle();

      expect(find.text(strings.loginFailed), findsOneWidget);
      expect(controller.isLoggedIn(id), isFalse);
      expect(passwords.values.containsKey(pubKey), isFalse);
      expect(find.text(strings.loginAction), findsOneWidget);
      expect(find.text(strings.statusAction), findsNothing);
      expect(find.text(strings.logoutAction), findsNothing);
    },
  );

  testWidgets('edit contact opens from the detail app bar', (tester) async {
    _bigScreen(tester);
    final (controller, _) = await menuRadio();
    await _pumpContact(
      tester,
      model: controller.model,
      contactId: '010203040506',
      controller: controller,
    );
    await tester.tap(find.byTooltip(strings.editContactAction));
    await tester.pumpAndSettle();
    expect(find.text(strings.editContactAction), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
  });
}
