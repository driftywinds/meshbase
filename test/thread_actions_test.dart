import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/result_sheet.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/contact_qr.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/thread_route.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'menu_helpers.dart';

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: home);

void _bigScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 2800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _openMenu(WidgetTester tester) async {
  await tester.tap(find.byTooltip(strings.moreTooltip));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('channel overflow actions talk to the radio and open dialogs', (
    tester,
  ) async {
    _bigScreen(tester);
    mockSecureDisplay();
    final (controller, transport) = await menuRadio();
    final model = controller.model;
    await tester.pumpWidget(
      _app(
        ThreadRoute(
          model: model,
          threadKey: 'channel:0',
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Path hash size writes the chosen mode (1-indexed on screen).
    await _openMenu(tester);
    await tester.tap(find.text(strings.pathHashSize));
    await tester.pumpAndSettle();
    expect(find.text('3 byte'), findsOneWidget);
    await tester.tap(find.text('3 byte'));
    await tester.pumpAndSettle();
    final hashFrames = transport.sent.where(
      (Uint8List f) => f[0] == Command.setPathHashMode,
    );
    expect(hashFrames, hasLength(1));
    expect(hashFrames.single[2], 2);
    expect(find.text(strings.pathHashModeSaved), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Region scope: the dialog reads the default, then sets unscoped.
    await _openMenu(tester);
    await tester.tap(find.text(strings.regionScope));
    await tester.pumpAndSettle();
    expect(find.text(strings.floodScopeAction), findsOneWidget);
    await tester.tap(find.text(strings.unscopedAction));
    await tester.pumpAndSettle();
    final scopeFrames = transport.sent.where(
      (Uint8List f) => f[0] == Command.setFloodScopeKey,
    );
    expect(scopeFrames, hasLength(1));
    expect(scopeFrames.single[1], 1);
    expect(find.text(strings.scopeApplied), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Share my LoRa contact confirms, then posts the documented contact link
    // as a normal channel message. No advert is sent.
    await _openMenu(tester);
    await tester.tap(find.text(strings.shareMyContact));
    await tester.pumpAndSettle();
    expect(find.text(strings.shareContactDialogTitle), findsOneWidget);
    await tester.tap(find.text(strings.shareAction));
    await tester.pumpAndSettle();
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.sendSelfAdvert),
      isEmpty,
    );
    final linkFrames = transport.sent
        .where((Uint8List f) => f[0] == Command.sendChannelTextMessage)
        .toList();
    expect(linkFrames, hasLength(1));
    final device = model.device!;
    final expectedLink = buildContactQrUri(
      name: device.nodeName,
      publicKeyHex: device.publicKeyHex,
      type: 1,
    );
    expect(String.fromCharCodes(linkFrames.single.sublist(7)), expectedLink);
    expect(
      find.text(strings.contactCardSubtitle(1, device.publicKeyHex)),
      findsOneWidget,
    );
    expect(find.text(strings.contactCardOwnBody), findsOneWidget);
    expect(find.text(strings.advertQueuedZeroHop), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Channel info reads the slot key and shows it.
    await _openMenu(tester);
    await tester.tap(find.text(strings.channelInfo));
    await tester.pumpAndSettle();
    expect(find.text('11' * 16), findsNothing);
    await tester.tap(find.text(strings.revealAction));
    await tester.pump();
    expect(find.text('11111111 11111111 11111111 11111111'), findsOneWidget);
    await tester.tap(find.text(strings.closeAction));
    await tester.pumpAndSettle();
  });

  testWidgets('a received contact card renders and adds after confirmation', (
    tester,
  ) async {
    _bigScreen(tester);
    mockSecureDisplay();
    final (controller, transport) = await menuRadio();
    final model = controller.model;
    final key = List<String>.filled(32, 'ab').join();
    final uri = buildContactQrUri(name: 'Alice', publicKeyHex: key, type: 1);
    model.addMessage(
      'channel:0',
      ChatMessageView(
        id: 'card-1',
        text: uri,
        isOutbound: false,
        senderName: 'Alice',
        time: DateTime(2026, 1, 2, 12, 30),
      ),
    );
    await tester.pumpWidget(
      _app(
        ThreadRoute(
          model: model,
          threadKey: 'channel:0',
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(strings.contactCardSubtitle(1, key)), findsOneWidget);
    expect(find.text(strings.contactCardReceivedBody), findsOneWidget);
    await tester.tap(find.text(strings.contactCardReceivedBody));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text(strings.addContactTitle), findsNWidgets(2));
    expect(find.text(strings.addContactFromCardBody('Alice')), findsOneWidget);
    await tester.tap(
      find.widgetWithText(TextButton, strings.addScannedContactAction),
    );
    await tester.pumpAndSettle();
    expect(
      transport.sent.where(
        (Uint8List frame) => frame[0] == Command.addUpdateContact,
      ),
      hasLength(1),
    );
    expect(find.text(strings.contactQrAdded), findsOneWidget);
  });

  testWidgets('a card with an existing name and a new key warns', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio();
    final model = controller.model;
    final key = List<String>.filled(32, 'cd').join();
    final uri = buildContactQrUri(name: 'drifty', publicKeyHex: key, type: 1);
    model.addMessage(
      'channel:0',
      ChatMessageView(
        id: 'card-name-warning',
        text: uri,
        isOutbound: false,
        senderName: 'Mallory',
        time: DateTime(2026, 1, 2, 12, 30),
      ),
    );
    await tester.pumpWidget(
      _app(
        ThreadRoute(
          model: model,
          threadKey: 'channel:0',
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(strings.contactCardReceivedBody));
    await tester.pumpAndSettle();
    expect(
      find.text(strings.contactCardSameNameWarning('drifty')),
      findsOneWidget,
    );
    expect(find.textContaining('cdcdcdcd…'), findsOneWidget);
    await tester.tap(find.text(strings.cancelAction));
    await tester.pumpAndSettle();
    expect(
      transport.sent.where(
        (Uint8List frame) => frame[0] == Command.addUpdateContact,
      ),
      isEmpty,
    );
  });

  testWidgets('a card for an existing key cannot change its type', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio();
    final model = controller.model;
    final existing = model.contacts.firstWhere(
      (ContactView c) => c.id == '010203040506',
    );
    final uri = buildContactQrUri(
      name: 'Renamed',
      publicKeyHex: existing.publicKeyHex,
      type: 2,
    );
    model.addMessage(
      'channel:0',
      ChatMessageView(
        id: 'card-type-keep',
        text: uri,
        isOutbound: false,
        senderName: 'Alice',
        time: DateTime(2026, 1, 2, 12, 30),
      ),
    );
    await tester.pumpWidget(
      _app(
        ThreadRoute(
          model: model,
          threadKey: 'channel:0',
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(strings.contactCardReceivedBody));
    await tester.pumpAndSettle();
    expect(
      find.text(strings.contactCardSameKeyUpdate('Renamed')),
      findsOneWidget,
    );
    await tester.tap(
      find.widgetWithText(TextButton, strings.addScannedContactAction),
    );
    await tester.pumpAndSettle();
    final frame = transport.sent
        .where((Uint8List f) => f[0] == Command.addUpdateContact)
        .single;
    // Byte 33 is the contact type: it must stay "chat" (1), not become 2.
    expect(frame[33], 1);
  });

  testWidgets('channel info can remove the channel after confirmation', (
    tester,
  ) async {
    _bigScreen(tester);
    mockSecureDisplay();
    final (controller, transport) = await menuRadio();
    final model = controller.model;
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (BuildContext context) => ThreadRoute(
                    model: model,
                    threadKey: 'channel:0',
                    controller: controller,
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await _openMenu(tester);
    await tester.tap(find.text(strings.channelInfo));
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.removeChannelAction));
    await tester.pumpAndSettle();
    expect(find.text(strings.removeChannelConfirmTitle), findsOneWidget);
    await tester.tap(
      find.widgetWithText(TextButton, strings.removeChannelAction),
    );
    await tester.pumpAndSettle();

    final sent = transport.sent.where(
      (Uint8List f) => f[0] == Command.setChannel,
    );
    expect(
      sent.single,
      Commands.setChannel(
        index: 0,
        name: '',
        secret: List<int>.filled(16, 0),
      ).encode(),
    );
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('a repeater CLI thread is locked until the node is logged in', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, _) = await menuRadio();
    final model = controller.model;
    model.ensureContact(
      const ContactView(
        id: '999999999999',
        name: 'North repeater',
        type: ContactType.repeater,
        publicKeyHex:
            '9999999999999999999999999999999999999999999999999999999999999999',
      ),
    );
    model.addMessage(
      'cli:999999999999',
      ChatMessageView(
        id: 'cli-locked',
        text: 'OK - Advert sent',
        isOutbound: false,
        time: DateTime(2026, 1, 2, 12, 30),
      ),
    );
    await tester.pumpWidget(
      _app(
        ThreadRoute(
          model: model,
          threadKey: 'cli:999999999999',
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(strings.cliNeedsLogin), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('direct overflow opens the telemetry, path and reset actions', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio();
    final model = controller.model;
    await tester.pumpWidget(
      _app(
        ThreadRoute(
          model: model,
          threadKey: 'contact:010203040506',
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _openMenu(tester);
    for (final item in <String>[
      strings.requestTelemetry,
      strings.setPath,
      strings.resetOutgoingPath,
      strings.pathHashSize,
      strings.fixFloodMode,
    ]) {
      expect(find.text(item), findsOneWidget);
    }

    await tester.tap(find.text(strings.requestTelemetry));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(find.byType(ResultSheet), findsOneWidget);
    expect(find.textContaining(strings.telemetryTitle), findsWidgets);
    await tester.tap(find.byTooltip(strings.closeAction));
    await tester.pumpAndSettle();

    await _openMenu(tester);
    await tester.tap(find.text(strings.setPath));
    await tester.pumpAndSettle();
    expect(find.text(strings.editContactAction), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await _openMenu(tester);
    await tester.tap(find.text(strings.resetOutgoingPath));
    await tester.pumpAndSettle();
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.resetPath),
      hasLength(1),
    );
    expect(find.text(strings.commandSent), findsOneWidget);
  });

  testWidgets('tool items refuse to run while the radio is away', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio();
    final model = controller.model;
    model.setConnection(RadioConnection.disconnected);
    await tester.pumpWidget(
      _app(
        ThreadRoute(
          model: model,
          threadKey: 'channel:0',
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final item in <String>[
      strings.pathHashSize,
      strings.regionScope,
      strings.shareMyContact,
    ]) {
      await _openMenu(tester);
      await tester.tap(find.text(item));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(strings.noRadioForTools), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    }
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.sendSelfAdvert),
      isEmpty,
    );

    await tester.pumpWidget(
      _app(
        ThreadRoute(
          model: model,
          threadKey: 'contact:010203040506',
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openMenu(tester);
    await tester.tap(find.text(strings.requestTelemetry));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(strings.noRadioForTools), findsOneWidget);
  });
}
