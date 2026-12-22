import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chats_page.dart';
import 'package:meshbase/features/contacts/contacts_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'fixtures.dart';
import 'menu_helpers.dart';
import 'radio_controller_test.dart' show scriptedTransport;

Future<void> _openTopBarMenu(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(AppBar),
      matching: find.byTooltip(strings.advertActionsTooltip),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          SystemChannels.platform,
          (MethodCall call) async => null,
        );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('the Chats top bar sends adverts and copies the contact link', (
    tester,
  ) async {
    final model = testModel();
    final controller = RadioController(model);
    final transport = scriptedTransport();
    final base = transport.onSend!;
    transport.onSend = (Uint8List frame) {
      if (frame[0] == Command.sendSelfAdvert) {
        transport.emit(<int>[0x00]);
      } else {
        base(frame);
      }
    };
    await controller.attach(transport);
    String? copied;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (
          MethodCall call,
        ) async {
          if (call.method == 'Clipboard.setData') {
            copied =
                (call.arguments as Map<Object?, Object?>)['text'] as String?;
          }
          return null;
        });
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ChatsPage(model: model, controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    await _openTopBarMenu(tester);
    expect(find.text(strings.advertZeroHopOption), findsOneWidget);
    expect(find.text(strings.advertZeroHopSubtitle), findsOneWidget);
    expect(find.text(strings.advertFloodRoutedOption), findsOneWidget);
    expect(find.text(strings.advertFloodRoutedSubtitle), findsOneWidget);
    expect(find.text(strings.advertToClipboardOption), findsOneWidget);
    expect(find.byTooltip(strings.moreTooltip), findsNothing);

    await tester.tap(find.text(strings.advertZeroHopOption));
    await tester.pumpAndSettle();
    expect(find.text(strings.advertQueuedZeroHop), findsOneWidget);
    expect(find.text(strings.advertQueuedZeroHopBody), findsOneWidget);
    expect(find.textContaining('Advert Sent'), findsNothing);
    expect(
      transport.sent.lastWhere((frame) => frame[0] == Command.sendSelfAdvert),
      <int>[Command.sendSelfAdvert],
    );

    await _openTopBarMenu(tester);
    await tester.tap(find.text(strings.advertFloodRoutedOption));
    await tester.pumpAndSettle();
    expect(
      find.text(strings.advertQueuedFlood(strings.advertFloodScope)),
      findsOneWidget,
    );
    expect(find.text(strings.advertQueuedFloodBody), findsOneWidget);
    final adverts = transport.sent
        .where((frame) => frame[0] == Command.sendSelfAdvert)
        .toList();
    expect(adverts.last, hasLength(2));
    expect(adverts.last[1], 1);

    await _openTopBarMenu(tester);
    await tester.tap(find.text(strings.advertToClipboardOption));
    await tester.pumpAndSettle();
    expect(find.text(strings.clipboardSuccessBody), findsOneWidget);
    expect(copied, startsWith('meshcore://contact/add?'));
    expect(copied, contains(model.device!.publicKeyHex));
  });

  testWidgets('the Contacts top bar exposes the same advert menu', (
    tester,
  ) async {
    final (controller, _) = await menuRadio();
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ContactsPage(model: controller.model, controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    await _openTopBarMenu(tester);
    expect(find.text(strings.advertZeroHopOption), findsOneWidget);
    expect(find.text(strings.advertZeroHopSubtitle), findsOneWidget);
    expect(find.text(strings.advertFloodRoutedOption), findsOneWidget);
    expect(find.text(strings.advertFloodRoutedSubtitle), findsOneWidget);
    expect(find.text(strings.advertToClipboardOption), findsOneWidget);
  });
}
