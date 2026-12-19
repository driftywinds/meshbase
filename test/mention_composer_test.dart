import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chat_thread_page.dart';
import 'package:meshbase/features/chats/composer_drafts.dart';
import 'package:meshbase/features/chats/thread_route.dart';

import 'fixtures.dart';

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: home);

final Finder _field = find.byType(TextField);

TextEditingController _controller(WidgetTester tester) =>
    tester.widget<TextField>(_field).controller!;

Finder _suggestion(int index) =>
    find.byKey(ValueKey<String>('mention-suggestion-$index'));

Finder _suggestionText(int index, String name) =>
    find.descendant(of: _suggestion(index), matching: find.text(name));

void main() {
  setUp(ComposerDrafts.clearAll);

  testWidgets('a channel composer suggests recent senders then contacts', (
    tester,
  ) async {
    final now = DateTime(2026, 1, 2, 12);
    await tester.pumpWidget(
      _app(
        ChatThreadPage(
          threadKey: 'channel:public',
          title: '# public',
          isChannel: true,
          maxTextBytes: 160,
          onSend: (_) {},
          localNodeName: 'drifty',
          mentionContacts: const <String>[
            'Alice',
            'Bob',
            'Line\u2028Break',
            'Para\u2029Break',
          ],
          messages: <ChatMessageView>[
            ChatMessageView(
              id: 'older',
              text: 'hello all',
              isOutbound: false,
              senderName: 'Zed',
              time: now.subtract(const Duration(minutes: 5)),
            ),
            ChatMessageView(
              id: 'newer',
              text: 'anyone there?',
              isOutbound: false,
              senderName: 'Anna',
              time: now,
            ),
          ],
        ),
      ),
    );

    await tester.enterText(_field, '@');
    await tester.pump();
    expect(_suggestion(0), findsOneWidget);
    expect(_suggestionText(0, 'Anna'), findsOneWidget);
    expect(_suggestionText(1, 'Zed'), findsOneWidget);
    expect(_suggestionText(2, 'Alice'), findsOneWidget);
    expect(_suggestionText(3, 'Bob'), findsOneWidget);
    // Unicode line/paragraph separators never reach the @[Name] token list.
    expect(_suggestion(4), findsNothing);

    await tester.enterText(_field, '@a');
    await tester.pump();
    expect(_suggestionText(0, 'Anna'), findsOneWidget);
    expect(_suggestionText(1, 'Alice'), findsOneWidget);
    expect(_suggestion(2), findsNothing);

    await tester.tap(_suggestionText(1, 'Alice'));
    await tester.pump();
    expect(_controller(tester).text, '@[Alice] ');
    expect(
      _controller(tester).selection,
      const TextSelection.collapsed(offset: 9),
    );
    expect(_suggestion(0), findsNothing);
    await tester.enterText(_field, '@a');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 2; i++) {
      expect(tester.getSize(_suggestion(i)).height, greaterThanOrEqualTo(48));
    }
    await tester.tapAt(const Offset(10, 10));
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      tester.getSize(find.byTooltip(Strings.sendTooltip)),
      const Size.square(48),
    );
    final send = find.ancestor(
      of: find.byTooltip(Strings.sendTooltip),
      matching: find.byType(IconButton),
    );
    await tester.tap(send);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('space, newline, brackets, selection and mid-word @ dismiss', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const ChatThreadPage(
          threadKey: 'channel:public',
          title: '# public',
          isChannel: true,
          maxTextBytes: 160,
          mentionContacts: <String>['Alice'],
        ),
      ),
    );

    Future<void> enter(String text) async {
      await tester.enterText(_field, text);
      await tester.pump();
    }

    await enter('@a');
    expect(_suggestion(0), findsOneWidget);

    await enter('@a ');
    expect(_suggestion(0), findsNothing);

    await enter('@a\n');
    expect(_suggestion(0), findsNothing);

    await enter('@a[');
    expect(_suggestion(0), findsNothing);

    await enter('@a]');
    expect(_suggestion(0), findsNothing);

    await enter('x@a');
    expect(_suggestion(0), findsNothing);

    await enter('hi @a');
    expect(_suggestion(0), findsOneWidget);

    await enter('hi\n@a');
    expect(_suggestion(0), findsOneWidget);

    await enter('@a');
    expect(_suggestion(0), findsOneWidget);
    _controller(tester).selection = const TextSelection(
      baseOffset: 0,
      extentOffset: 2,
    );
    await tester.pump();
    expect(_suggestion(0), findsNothing);
  });

  testWidgets('a direct or CLI composer has no mention suggestions', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const ChatThreadPage(
          threadKey: 'contact:drifty',
          title: 'Alice',
          isChannel: false,
          mentionContacts: <String>['Alice', 'Bob'],
          localNodeName: 'drifty',
        ),
      ),
    );
    await tester.enterText(_field, '@');
    await tester.pump();
    expect(_suggestion(0), findsNothing);

    await tester.pumpWidget(
      _app(
        const ChatThreadPage(
          threadKey: 'cli:north-repeater',
          title: 'Alice · CLI',
          isChannel: false,
          isCli: true,
          mentionContacts: <String>['Alice', 'Bob'],
        ),
      ),
    );
    await tester.enterText(_field, '@');
    await tester.pump();
    expect(_suggestion(0), findsNothing);
  });

  testWidgets('insertion keeps the text after the caret and moves the caret', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const ChatThreadPage(
          threadKey: 'channel:public',
          title: '# public',
          isChannel: true,
          maxTextBytes: 160,
          mentionContacts: <String>['Alice'],
          messages: <ChatMessageView>[],
        ),
      ),
    );

    await tester.enterText(_field, '@Alhello');
    _controller(tester).selection = const TextSelection.collapsed(offset: 3);
    await tester.pump();
    expect(_suggestion(0), findsOneWidget);

    await tester.tap(_suggestion(0));
    await tester.pump();
    expect(_controller(tester).text, '@[Alice] hello');
    expect(
      _controller(tester).selection,
      const TextSelection.collapsed(offset: 9),
    );
  });

  testWidgets('tapping an over-budget suggestion refuses and leaves the text', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const ChatThreadPage(
          threadKey: 'channel:public',
          title: '# public',
          isChannel: true,
          maxTextBytes: 11,
          mentionContacts: <String>['Alice'],
        ),
      ),
    );

    // 'ab @al' is 6 bytes; '@[Alice] ' would make it 12, and 11 would fit
    // only if the trailing space were dropped.
    await tester.enterText(_field, 'ab @al');
    await tester.pump();
    expect(_suggestion(0), findsOneWidget);
    await tester.tap(_suggestion(0));
    await tester.pump();
    expect(_controller(tester).text, 'ab @al');
    expect(
      _controller(tester).selection,
      const TextSelection.collapsed(offset: 6),
    );
  });

  testWidgets('ThreadRoute feeds recent senders, contacts and excludes self', (
    tester,
  ) async {
    final model = testModel();
    model.addMessage(
      'channel:public',
      ChatMessageView(
        id: 'self-claim',
        text: 'not me',
        isOutbound: false,
        senderName: 'drifty',
        time: DateTime(2026, 1, 2, 12, 30),
      ),
    );
    await tester.pumpWidget(
      _app(ThreadRoute(model: model, threadKey: 'channel:public')),
    );
    await tester.pumpAndSettle();

    await tester.enterText(_field, '@dri');
    await tester.pump();
    expect(_suggestion(0), findsNothing);

    await tester.enterText(_field, '@');
    await tester.pump();
    // Newest inbound sender claim from the loaded history first (the local
    // node itself is excluded), then contacts deduped case-insensitively.
    expect(_suggestionText(0, 'anne'), findsOneWidget);
    expect(_suggestionText(1, 'MC C'), findsOneWidget);
    expect(_suggestionText(2, 'North repeater'), findsOneWidget);
    expect(_suggestionText(3, 'Cabin room'), findsOneWidget);
    expect(_suggestion(4), findsNothing);
    expect(
      find.descendant(of: _suggestion(0), matching: find.text('drifty')),
      findsNothing,
    );
  });

  testWidgets('ThreadRoute budget subtracts the dynamic node-name prefix', (
    tester,
  ) async {
    final model = testModel();
    model.ensureContact(
      const ContactView(
        id: 'alice',
        name: 'Alice',
        type: ContactType.chat,
        publicKeyHex:
            'f6700e82faa3b1c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7cd',
      ),
    );
    // 160 - ('n' * 40 + ': ').length = 118 bytes.
    final old = model.device!;
    model.updateDevice(
      RadioDevice(
        name: old.name,
        firmware: old.firmware,
        nodeName: 'n' * 40,
        publicKeyHex: old.publicKeyHex,
        channelSlots: old.channelSlots,
        contactCap: old.contactCap,
        freqKhz: old.freqKhz,
        bwHz: old.bwHz,
        sf: old.sf,
        cr: old.cr,
        txPowerDbm: old.txPowerDbm,
        batteryMv: old.batteryMv,
        storageUsedKb: old.storageUsedKb,
        storageTotalKb: old.storageTotalKb,
        pathHashMode: old.pathHashMode,
      ),
    );
    await tester.pumpWidget(
      _app(ThreadRoute(model: model, threadKey: 'channel:ops')),
    );
    await tester.pumpAndSettle();

    // 110 + 1 + 3 = 114 bytes; '@[Alice] ' adds 6 more to make 120 > 118.
    await tester.enterText(_field, '${'x' * 110} @Al');
    await tester.pump();
    expect(_suggestion(0), findsOneWidget);
    await tester.tap(_suggestion(0));
    await tester.pump();
    expect(_controller(tester).text, '${'x' * 110} @Al');

    // 108 + 1 + 3 = 112 bytes; the same token lands on the exact 118 budget.
    await tester.enterText(_field, '${'x' * 108} @Al');
    await tester.pump();
    await tester.tap(_suggestion(0));
    await tester.pump();
    expect(_controller(tester).text, '${'x' * 108} @[Alice] ');
    expect(find.text(Strings.messageTooLongFor(118)), findsNothing);
  });
}
