import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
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
      await tester.tap(find.text(Strings.refreshContactAction));
      await tester.pumpAndSettle();
      expect(
        transport.sent.where((Uint8List f) => f[0] == Command.getContactByKey),
        hasLength(1),
      );
      expect(find.text(Strings.changeApplied), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Telemetry.
      await tester.tap(find.text(Strings.telemetryAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.text(Strings.telemetryTitle), findsOneWidget);
      await tester.tap(find.text(Strings.cancelAction));
      await tester.pumpAndSettle();

      // Trace without a known path says why.
      await tester.tap(find.text(Strings.tracePathAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(Strings.tracePathNeedsPath), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Path discovery opens its dialog; cancel leaves the contact alone.
      await tester.tap(find.text(Strings.pathDiscoveryAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.textContaining(Strings.pathOutLabel), findsOneWidget);
      await tester.tap(find.text(Strings.cancelAction));
      await tester.pumpAndSettle();

      // Cached advert path dialog.
      await tester.tap(find.text(Strings.advertPathAction));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(Strings.advertPathReceivedLabel),
        findsOneWidget,
      );
      await tester.tap(find.text(Strings.cancelAction));
      await tester.pumpAndSettle();

      // Binary and anonymous requests validate hex, then show the reply.
      for (final action in <String>[Strings.binaryAction, Strings.anonAction]) {
        await tester.tap(find.text(action));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'zz');
        await tester.tap(find.text(Strings.saveAction));
        await tester.pumpAndSettle();
        expect(find.text(Strings.invalidValue), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        await tester.tap(find.text(action));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '0102');
        await tester.tap(find.text(Strings.saveAction));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle();
        expect(find.textContaining('pong'), findsOneWidget);
        await tester.tap(find.text(Strings.cancelAction));
        await tester.pumpAndSettle();
      }

      // Share and export.
      await tester.tap(find.text(Strings.shareContactAction));
      await tester.pumpAndSettle();
      expect(
        transport.sent.where((Uint8List f) => f[0] == Command.shareContact),
        hasLength(1),
      );
      expect(find.text(Strings.sharedAction), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await tester.tap(find.text(Strings.exportContactAction));
      await tester.pumpAndSettle();
      expect(find.text(Strings.exportedContactTitle), findsOneWidget);
      await tester.tap(find.text(Strings.cancelAction));
      await tester.pumpAndSettle();
    },
  );

  testWidgets('repeater tools run status, login, CLI and logout', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio();
    final model = controller.model;
    const id = 'aa11aa11aa11';
    model.ensureContact(
      const ContactView(
        id: id,
        name: 'Admin repeater',
        type: ContactType.repeater,
        publicKeyHex:
            'aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11',
      ),
    );
    await _pumpContact(
      tester,
      model: model,
      contactId: id,
      controller: controller,
    );

    // Request status.
    await tester.tap(find.text(Strings.statusAction));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(find.textContaining('ok'), findsOneWidget);
    await tester.tap(find.text(Strings.cancelAction));
    await tester.pumpAndSettle();

    // Log in, which unlocks the transcript composer.
    await tester.tap(find.text(Strings.loginAction));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'secret');
    await tester.tap(find.text(Strings.saveAction));
    await tester.pumpAndSettle();
    expect(find.text(Strings.loginSuccess), findsOneWidget);
    expect(controller.isLoggedIn('aa11aa11aa11'), isTrue);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // CLI transcript opens for an infrastructure node.
    await tester.tap(find.text(Strings.cliTranscriptAction));
    await tester.pumpAndSettle();
    expect(
      find.text('Admin repeater · ${Strings.cliPageTitle}'),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Log out again.
    await tester.tap(find.text(Strings.logoutAction));
    await tester.pumpAndSettle();
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.logout),
      hasLength(1),
    );
    expect(controller.isLoggedIn('aa11aa11aa11'), isFalse);
    expect(find.text(Strings.loggedOut), findsOneWidget);
  });

  testWidgets('edit contact opens from the detail app bar', (tester) async {
    _bigScreen(tester);
    final (controller, _) = await menuRadio();
    await _pumpContact(
      tester,
      model: controller.model,
      contactId: '010203040506',
      controller: controller,
    );
    await tester.tap(find.byTooltip(Strings.editContactAction));
    await tester.pumpAndSettle();
    expect(find.text(Strings.editContactAction), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
  });
}
