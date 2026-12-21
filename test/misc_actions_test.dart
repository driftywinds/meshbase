import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chat_thread_page.dart';
import 'package:meshbase/features/chats/chats_page.dart';
import 'package:meshbase/features/chats/cli_transcript_page.dart';
import 'package:meshbase/features/contacts/contact_edit_page.dart';
import 'package:meshbase/features/contacts/contact_qr_page.dart';
import 'package:meshbase/features/contacts/contacts_page.dart';
import 'package:meshbase/features/settings/channels_page.dart';
import 'package:meshbase/features/tools/advanced_tools_page.dart';
import 'package:meshbase/features/tools/custom_vars_page.dart';
import 'package:meshbase/features/tools/stats_page.dart';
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

Future<void> _save(WidgetTester tester, String text) async {
  final dialogField = find.descendant(
    of: find.byType(AlertDialog),
    matching: find.byType(TextField),
  );
  final field = dialogField.evaluate().isNotEmpty
      ? dialogField.first
      : find.byType(TextField).first;
  await tester.enterText(field, text);
  await tester.tap(find.text(strings.saveAction));
  await tester.pumpAndSettle();
}

Future<void> _drainSnackbars(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

String _hex(List<int> bytes) =>
    bytes.map((int b) => b.toRadixString(16).padLeft(2, '0')).join();

void main() {
  testWidgets('channel data sends validated type and payload', (tester) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio();
    await tester.pumpWidget(_app(ChannelsPage(controller: controller)));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip(strings.channelSendData));
    await tester.pumpAndSettle();
    await _save(tester, 'zz');
    expect(find.text(strings.invalidValue), findsOneWidget);
    await _drainSnackbars(tester);

    await tester.tap(find.byTooltip(strings.channelSendData));
    await tester.pumpAndSettle();
    await _save(tester, '2');
    await _save(tester, 'aabb');

    expect(
      transport.sent
          .where((Uint8List f) => f[0] == Command.sendChannelData)
          .single,
      Commands.sendChannelData(
        channelIndex: 0,
        pathLenEncoded: 0xFF,
        dataType: 2,
        payload: <int>[0xaa, 0xbb],
      ).encode(),
    );
  });

  testWidgets('raw packet validates priority and length before sending', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio();
    await tester.pumpWidget(_app(AdvancedToolsPage(controller: controller)));
    await tester.pumpAndSettle();

    await tester.tap(find.text(strings.rawPacketAction));
    await tester.pumpAndSettle();
    await _save(tester, '300');
    expect(find.text(strings.invalidValue), findsOneWidget);
    await _drainSnackbars(tester);

    await tester.tap(find.text(strings.rawPacketAction));
    await tester.pumpAndSettle();
    await _save(tester, '0');
    await _save(tester, '01');
    // The hex field keeps the draft open and names the exact problem.
    expect(find.text(strings.hexNeedAtLeast(2, 1)), findsOneWidget);
    expect(find.text(strings.invalidValue), findsNothing);
    await tester.tap(find.text(strings.cancelAction));
    await tester.pumpAndSettle();
    await _drainSnackbars(tester);

    await tester.tap(find.text(strings.rawPacketAction));
    await tester.pumpAndSettle();
    await _save(tester, '0');
    await _save(tester, '0102');
    expect(
      transport.sent
          .where((Uint8List f) => f[0] == Command.sendRawPacket)
          .single,
      Commands.sendRawPacket(priority: 0, packet: <int>[1, 2]).encode(),
    );
  });

  testWidgets('statistics and custom variables refresh their data', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio();
    Future<int> count(int command) async =>
        transport.sent.where((Uint8List f) => f[0] == command).length;

    await tester.pumpWidget(_app(StatsPage(controller: controller)));
    await tester.pumpAndSettle();
    final statsBefore = await count(Command.getStats);
    await tester.tap(find.byTooltip(strings.refreshAction));
    await tester.pumpAndSettle();
    expect(await count(Command.getStats), greaterThan(statsBefore));

    await tester.pumpWidget(_app(CustomVarsPage(controller: controller)));
    await tester.pumpAndSettle();
    final varsBefore = await count(Command.getCustomVars);
    await tester.tap(find.byTooltip(strings.refreshAction));
    await tester.pumpAndSettle();
    expect(await count(Command.getCustomVars), greaterThan(varsBefore));
  });

  testWidgets('contacts add sheet opens add-by-key and imports a packet', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio();
    await tester.pumpWidget(
      _app(ContactsPage(model: controller.model, controller: controller)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip(strings.addContactAction));
    await tester.pumpAndSettle();
    expect(find.text(strings.scanContactQr), findsOneWidget);
    expect(find.text(strings.showMyContactQr), findsOneWidget);
    expect(find.text(strings.addContactAction), findsOneWidget);
    expect(find.text(strings.importContactAction), findsOneWidget);

    await tester.tap(find.text(strings.addContactAction));
    await tester.pumpAndSettle();
    expect(find.text(strings.addContactTitle), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip(strings.addContactAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.showMyContactQr));
    await tester.pumpAndSettle();
    expect(find.text(strings.contactQrTitle), findsOneWidget);
    expect(find.byType(ContactQrImage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip(strings.addContactAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.importContactAction));
    await tester.pumpAndSettle();
    await _save(tester, 'aa');
    expect(find.text(strings.invalidValue), findsOneWidget);
    await _drainSnackbars(tester);

    final packet = List<int>.generate(98, (int i) => i & 0xFF);
    await tester.tap(find.byTooltip(strings.addContactAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.importContactAction));
    await tester.pumpAndSettle();
    await _save(tester, _hex(packet));
    expect(
      transport.sent
          .where((Uint8List f) => f[0] == Command.importContact)
          .single,
      Commands.importContact(packet).encode(),
    );
    expect(find.text(strings.importSent), findsOneWidget);
  });

  testWidgets('CLI transcript login and logout buttons drive the session', (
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
    await tester.pumpWidget(
      _app(
        CliTranscriptPage(model: model, contactId: id, controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip(strings.loginAction));
    await tester.pumpAndSettle();
    await _save(tester, 'secret');
    expect(find.text(strings.loginSuccess), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await _drainSnackbars(tester);

    await tester.tap(find.byTooltip(strings.logoutAction));
    await tester.pumpAndSettle();
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.logout),
      hasLength(1),
    );
    expect(find.text(strings.loggedOut), findsOneWidget);
  });

  testWidgets('long-press Copy puts the message text on the clipboard', (
    tester,
  ) async {
    final copied = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (
          MethodCall call,
        ) async {
          if (call.method == 'Clipboard.setData') {
            copied.add(
              (call.arguments as Map<Object?, Object?>)['text'] as String,
            );
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(
      _app(
        ChatThreadPage(
          threadKey: 'contact:drifty',
          title: 'MC C',
          isChannel: false,
          messages: <ChatMessageView>[
            ChatMessageView(
              id: 'm1',
              text: 'copy me',
              isOutbound: false,
              time: DateTime(2026, 1, 1, 10),
            ),
          ],
        ),
      ),
    );
    await tester.longPress(find.text('copy me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.copyAction));
    await tester.pumpAndSettle();
    expect(copied, <String>['copy me']);
  });

  testWidgets('the new-chat sheet explains when there is no one to chat with', (
    tester,
  ) async {
    final model = AppModel(
      contacts: const <ContactView>[
        ContactView(
          id: 'aa11aa11aa11',
          name: 'Only repeater',
          type: ContactType.repeater,
          publicKeyHex: 'aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11',
        ),
      ],
    );
    await tester.pumpWidget(_app(ChatsPage(model: model)));
    await tester.tap(find.byTooltip(strings.newChatTooltip));
    await tester.pumpAndSettle();
    expect(find.text(strings.newChatTitle), findsOneWidget);
    expect(find.text(strings.noChatContacts), findsOneWidget);
    expect(find.byType(ContactEditPage), findsNothing);
  });
}
