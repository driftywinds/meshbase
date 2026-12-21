import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chat_thread_page.dart';
import 'package:meshbase/features/chats/thread_route.dart';

import 'fixtures.dart';

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: home);

void main() {
  testWidgets('clear all messages confirms and empties the thread', (
    tester,
  ) async {
    final model = testModel();
    await tester.pumpWidget(
      _app(ThreadRoute(model: model, threadKey: 'channel:ops')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Net check at 20:00'), findsOneWidget);

    await tester.tap(find.byTooltip(Strings.moreTooltip));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.clearAllMessages));
    await tester.pumpAndSettle();
    expect(find.text(Strings.clearMessagesConfirmTitle), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, Strings.clearAllMessages));
    await tester.pumpAndSettle();

    expect(model.messagesFor('channel:ops'), isEmpty);
    expect(find.text('Net check at 20:00'), findsNothing);
  });

  testWidgets('participants lists claimed channel sender names', (
    tester,
  ) async {
    final model = testModel();
    await tester.pumpWidget(
      _app(ThreadRoute(model: model, threadKey: 'channel:public')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(Strings.participantsTooltip));
    await tester.pumpAndSettle();

    expect(find.text(Strings.participantCount(1)), findsOneWidget);
    expect(find.text('anne'), findsWidgets);
    expect(find.text(Strings.participantsClaimedNote), findsOneWidget);
  });

  testWidgets('tapping a direct chat title opens contact details', (
    tester,
  ) async {
    final model = testModel();
    await tester.pumpWidget(
      _app(ThreadRoute(model: model, threadKey: 'contact:mc-c')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('MC C'));
    await tester.pumpAndSettle();

    expect(find.text(Strings.nodeNameLabel), findsOneWidget);
    expect(find.text(Strings.messageAction), findsOneWidget);
  });

  for (final avatar in [false, true]) {
    testWidgets(
      'channel ${avatar ? "avatar" : "name"} opens channel info and returns to chat',
      (tester) async {
        final model = testModel();
        await tester.pumpWidget(
          _app(ThreadRoute(model: model, threadKey: 'channel:ops')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AppBar),
            matching: avatar ? find.byIcon(Icons.tag) : find.text('Ops'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(Strings.channelInfoClaimedNamesTitle), findsOneWidget);
        expect(find.text(Strings.channelNotificationsTitle), findsOneWidget);
        expect(find.text(Strings.nodeNameLabel), findsNothing);
        await tester.tap(find.text(Strings.closeAction));
        await tester.pumpAndSettle();
        expect(find.text('Net check at 20:00'), findsOneWidget);
      },
    );
  }

  testWidgets(
    'participants and headers use a known local alias with the claimed-name '
    'shield',
    (tester) async {
      final model = testModel();
      model.putContact(
        model.contactById('anne')!.copyWith(name: 'anne', localName: 'Annie'),
      );
      await tester.pumpWidget(
        _app(ThreadRoute(model: model, threadKey: 'channel:public')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Annie'), findsOneWidget);
      expect(find.text('anne'), findsNothing);
      expect(find.byIcon(Icons.gpp_bad_outlined), findsOneWidget);
      expect(
        find.byTooltip(Strings.channelClaimedSenderTooltip),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip(Strings.participantsTooltip));
      await tester.pumpAndSettle();
      expect(find.text('Annie'), findsWidgets);
    },
  );

  testWidgets('channel info explains claimed channel names and the absent DM '
      'verification badge', (tester) async {
    final model = testModel();
    await tester.pumpWidget(
      _app(ThreadRoute(model: model, threadKey: 'channel:public')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(Strings.moreTooltip));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.channelInfo));
    await tester.pumpAndSettle();

    expect(find.text(Strings.channelInfoClaimedNamesTitle), findsOneWidget);
    expect(find.text(Strings.channelInfoClaimedNamesBody), findsOneWidget);
    expect(find.text(Strings.channelInfoDirectNamesTitle), findsOneWidget);
    expect(find.text(Strings.channelInfoDirectNamesBody), findsOneWidget);
    expect(find.text(Strings.channelWarning), findsOneWidget);
    expect(find.byIcon(Icons.gpp_bad_outlined), findsWidgets);
    expect(find.byIcon(Icons.verified), findsNothing);
    expect(find.byIcon(Icons.gpp_good), findsNothing);
    await tester.tap(find.text(Strings.closeAction));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'a phone-width channel app bar fits the short warning subtitle and the '
    'channel info sheet carries the full warning',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final model = testModel();
      await tester.pumpWidget(
        _app(ThreadRoute(model: model, threadKey: 'channel:public')),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final subtitle = find.text(Strings.channelWarningShort);
      expect(subtitle, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(subtitle);
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(find.text(Strings.channelWarning), findsNothing);

      await tester.tap(find.byTooltip(Strings.moreTooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.channelInfo));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(Strings.channelWarning), findsOneWidget);
      await tester.tap(find.text(Strings.closeAction));
      await tester.pumpAndSettle();
    },
  );

  testWidgets('signed direct messages show their claimed sender prefix', (
    tester,
  ) async {
    final message = ChatMessageView(
      id: 'rx-1',
      text: 'hello',
      isOutbound: false,
      time: DateTime(2026, 1, 1, 10),
      txtType: 2,
      senderPrefix: 'a1b2c3d4',
    );
    await tester.pumpWidget(
      _app(
        ChatThreadPage(
          threadKey: 'contact:drifty',
          title: 'MC C',
          isChannel: false,
          messages: <ChatMessageView>[message],
        ),
      ),
    );
    expect(find.text('hello'), findsOneWidget);
    expect(find.text('${Strings.signedSenderLabel}: a1b2c3d4'), findsOneWidget);
  });

  testWidgets('signed messages menu explains the protocol limit', (
    tester,
  ) async {
    final model = testModel();
    await tester.pumpWidget(
      _app(ThreadRoute(model: model, threadKey: 'channel:public')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(Strings.moreTooltip));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.signedMessages));
    await tester.pumpAndSettle();
    expect(find.text(Strings.signedMessagesNote), findsOneWidget);
  });
}
