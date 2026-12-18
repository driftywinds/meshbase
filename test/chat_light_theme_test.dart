import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chat_thread_page.dart';
import 'package:meshbase/features/chats/thread_route.dart';

import 'fixtures.dart';

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.light(), home: home);

DateTime _todayAt(int hour, int minute) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, hour, minute);
}

void main() {
  testWidgets(
    'light chat bubbles, status marks and claimed-sender shield use light '
    'palette tokens',
    (tester) async {
      const light = MeshbasePalette.light;
      final time = _todayAt(12, 0);
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            title: '# public',
            isChannel: true,
            subtitle: Strings.channelWarningShort,
            messages: <ChatMessageView>[
              ChatMessageView(
                id: 'in',
                text: 'hello light',
                isOutbound: false,
                senderName: 'anna',
                time: time,
              ),
              ChatMessageView(
                id: 'out',
                text: 'reply light',
                isOutbound: true,
                status: MessageStatus.acknowledged,
                time: time.add(const Duration(minutes: 1)),
              ),
            ],
          ),
        ),
      );

      expect(
        tester.widget<Text>(find.text('hello light')).style!.color,
        light.textPrimary,
      );
      expect(
        tester.widget<Text>(find.text('hello light')).style!.color,
        isNot(MeshbasePalette.dark.textPrimary),
      );
      expect(
        tester.widget<Text>(find.text('reply light')).style!.color,
        light.onOwnBubble,
      );
      expect(
        tester.widget<Text>(find.text('anna')).style!.color,
        light.toneFor('anna').foreground,
      );
      final shield = tester.widget<Icon>(find.byIcon(Icons.gpp_bad_outlined));
      expect(shield.color, light.danger);
      expect(shield.color, isNot(MeshbasePalette.dark.danger));
      expect(
        tester.widget<Icon>(find.byIcon(Icons.done_all)).color,
        light.onOwnBubble,
      );
      final bubbleBackgrounds = tester
          .widgetList<DecoratedBox>(
            find.ancestor(
              of: find.text('hello light'),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((DecoratedBox box) => box.decoration)
          .whereType<BoxDecoration>()
          .map((BoxDecoration box) => box.color);
      expect(bubbleBackgrounds, contains(light.surfaceRaised));

      await tester.tap(find.text('hello light'));
      await tester.pump();
      expect(
        tester.widget<Text>(find.text('12:00')).style!.color,
        light.textSecondary,
      );
    },
  );

  testWidgets('the light unread divider uses the light accent tokens', (
    tester,
  ) async {
    const light = MeshbasePalette.light;
    final time = _todayAt(12, 0);
    await tester.pumpWidget(
      _app(
        ChatThreadPage(
          title: 'drifty',
          isChannel: false,
          unreadAtOpen: 1,
          unreadFirstMessageId: 'u',
          messages: <ChatMessageView>[
            ChatMessageView(
              id: 'r',
              text: 'read message',
              isOutbound: true,
              status: MessageStatus.sent,
              time: time,
            ),
            ChatMessageView(
              id: 'u',
              text: 'unread message',
              isOutbound: false,
              time: time.add(const Duration(minutes: 1)),
            ),
          ],
        ),
      ),
    );

    final pillText = tester.widget<Text>(find.text(Strings.unreadMessages(1)));
    expect(pillText.style!.color, light.onAccentContainer);
    expect(
      pillText.style!.color,
      isNot(MeshbasePalette.dark.onAccentContainer),
    );
    final dividers = tester.widgetList<Divider>(find.byType(Divider));
    expect(dividers, hasLength(2));
    for (final divider in dividers) {
      expect(divider.color, light.accent);
    }
    final pillHasLightContainer = tester
        .widgetList<Container>(
          find.ancestor(
            of: find.text(Strings.unreadMessages(1)),
            matching: find.byType(Container),
          ),
        )
        .any((Container container) {
          final decoration = container.decoration;
          return decoration is BoxDecoration &&
              decoration.color == light.accentContainer;
        });
    expect(pillHasLightContainer, isTrue);
    expect(
      tester.widget<Text>(find.text('unread message')).style!.color,
      light.textPrimary,
    );
  });

  testWidgets('the light channel info sheet uses light palette accents', (
    tester,
  ) async {
    const light = MeshbasePalette.light;
    final model = testModel();
    await tester.pumpWidget(
      _app(ThreadRoute(model: model, threadKey: 'channel:public')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(Strings.moreTooltip));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.channelInfo));
    await tester.pumpAndSettle();

    final shieldIcons = tester.widgetList<Icon>(
      find.byIcon(Icons.gpp_bad_outlined),
    );
    expect(shieldIcons.any((Icon icon) => icon.color == light.danger), isTrue);
    expect(
      tester.widget<Icon>(find.byIcon(Icons.warning_amber_outlined)).color,
      light.warning,
    );
    expect(
      tester
          .widget<Text>(find.text(Strings.channelInfoClaimedNamesBody))
          .style!
          .color,
      light.textSecondary,
    );
  });
}
