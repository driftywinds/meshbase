import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/chat_library.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chats_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'fixtures.dart';
import 'menu_helpers.dart';

Widget _app(AppModel model) => MaterialApp(
  theme: MeshbaseTheme.dark(),
  home: ChatsPage(model: model),
);

Widget _appWithController(AppModel model, RadioController controller) =>
    MaterialApp(
      theme: MeshbaseTheme.dark(),
      home: ChatsPage(model: model, controller: controller),
    );

void main() {
  testWidgets('Unread stays close to the toolbar and first chat heading', (
    tester,
  ) async {
    final library = ChatLibrary();
    final model = testModel()..connection = RadioConnection.connected;
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ChatsPage(model: model, library: library),
      ),
    );
    final filter = tester.getRect(find.byType(FilterChip));
    expect(filter.height, greaterThanOrEqualTo(48));
    expect(
      filter.top,
      closeTo(tester.getBottomLeft(find.byType(AppBar)).dy, 0.1),
    );
    double gap(String label) =>
        tester.getTopLeft(find.text(label)).dy - filter.bottom;
    expect(
      gap(strings.channelsSection),
      inInclusiveRange(MeshbaseSpace.sm, MeshbaseSpace.md),
    );
    await library.togglePin('contact:anne');
    await tester.pumpAndSettle();
    expect(
      gap(strings.pinnedChats),
      inInclusiveRange(MeshbaseSpace.sm, MeshbaseSpace.md),
    );
    expect(gap(strings.channelsSection), greaterThan(48));
    final pinnedRow = find.ancestor(
      of: find.text('Anne'),
      matching: find.byType(ListTile),
    );
    expect(
      tester.getTopLeft(find.text(strings.channelsSection)).dy -
          tester.getBottomLeft(pinnedRow).dy,
      lessThanOrEqualTo(MeshbaseSpace.lg),
    );
  });

  testWidgets('the Unread filter stays available without a zero count', (
    tester,
  ) async {
    final model = testModel()..markRead('channel:ops');
    await tester.pumpWidget(_app(model));
    expect(find.byType(FilterChip), findsOneWidget);
    expect(find.text('Unread'), findsOneWidget);
    expect(find.text('Unread (0)'), findsNothing);
    await tester.tap(find.text('Unread'));
    await tester.pumpAndSettle();
    expect(find.text(strings.chatsAllCaughtUp), findsOneWidget);
  });

  testWidgets('returning from last unread chat offers all chats', (
    tester,
  ) async {
    await tester.pumpWidget(_app(testModel()));
    await tester.tap(find.text('Unread (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ops'));
    await tester.pumpAndSettle();
    expect(find.text(strings.unreadMessages(2)), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('All caught up'), findsOneWidget);
    await tester.tap(find.text('Show all chats'));
    await tester.pumpAndSettle();
    expect(find.text('Public'), findsOneWidget);
  });

  testWidgets(
    'unread includes marked direct chats and archived channels once',
    (tester) async {
      final library = ChatLibrary();
      await library.toggleArchive('channel:ops');
      await library.toggleMarked('contact:anne');
      await library.togglePin('contact:anne');
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: ChatsPage(model: testModel(), library: library),
        ),
      );
      await tester.tap(find.text('Unread (2)'));
      await tester.pumpAndSettle();
      expect(find.text('Public'), findsNothing);
      expect(find.text('Anne'), findsOneWidget);
      expect(find.text('Ops'), findsOneWidget);
      await library.toggleMarked('contact:anne');
      await tester.pumpAndSettle();
      expect(find.text('Unread (1)'), findsOneWidget);
      expect(find.text('Anne'), findsNothing);
    },
  );

  testWidgets(
    'long press exposes channel organization without a favourite action',
    (tester) async {
      await tester.pumpWidget(_app(testModel()));
      await tester.longPress(find.text('Public'));
      await tester.pumpAndSettle();
      expect(find.text(strings.pinChat), findsOneWidget);
      expect(find.text(strings.compactSpacing), findsOneWidget);
      expect(find.text(strings.addFavouriteAction), findsNothing);
      await tester.tap(find.text(strings.pinChat));
      await tester.pumpAndSettle();
      expect(find.text(strings.pinnedChats), findsOneWidget);
    },
  );
  testWidgets('archiving keeps chats available and reversible', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ChatsPage(model: testModel(), library: ChatLibrary()),
      ),
    );
    for (final label in [strings.archiveChat, strings.unarchiveChat]) {
      await tester.tap(find.byKey(ValueKey(strings.organizeChat('Ops'))));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      if (label == strings.archiveChat) {
        expect(find.text('Ops'), findsNothing);
        expect(find.text(strings.archivedCount(1, 2)), findsOneWidget);
        await tester.tap(find.text(strings.archivedChats));
        await tester.pumpAndSettle();
      }
      expect(find.text('Ops'), findsOneWidget);
    }
  });
  testWidgets('avatar pins and unpins a conversation without duplicating it', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ChatsPage(model: testModel(), library: ChatLibrary()),
      ),
    );
    for (final label in [strings.pinChat, strings.unpinChat]) {
      await tester.tap(find.byKey(ValueKey(strings.organizeChat('Ops'))));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(
        find.text(strings.pinnedChats),
        label == strings.pinChat ? findsOneWidget : findsNothing,
      );
      expect(find.text('Ops'), findsOneWidget);
    }
  });
  group('chat list', () {
    testWidgets(
      'the contact hint follows eligible recipients, not thread count',
      (tester) async {
        final model = AppModel(channels: [testModel().channels.first]);
        await tester.pumpWidget(_app(model));
        expect(find.text('Public'), findsOneWidget);
        expect(find.text(strings.noChatContacts), findsOneWidget);
        model.putContact(
          testModel().contacts.firstWhere((c) => c.type == ContactType.chat),
        );
        await tester.pump();
        expect(find.text(strings.noChatContacts), findsNothing);
      },
    );
    testWidgets('shows channels and direct conversations with previews', (
      tester,
    ) async {
      final model = testModel();
      await tester.pumpWidget(_app(model));

      expect(find.text(strings.channelsSection), findsOneWidget);
      expect(find.text(strings.directMessagesSection), findsOneWidget);
      expect(find.text('Public'), findsOneWidget);
      expect(find.text('Ops'), findsOneWidget);
      expect(find.text('MC C'), findsOneWidget);
      // Inbound channel previews carry the claimed sender name of the latest
      // message (the last message in Ops is Anne's).
      expect(find.text('anne: bringing the spare antenna'), findsOneWidget);
      // Own messages are marked as yours.
      expect(find.text('You: loud and clear from here'), findsOneWidget);
      // The unread badge on Ops.
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('reaction previews name the reactor and never guess identity', (
      tester,
    ) async {
      final model = testModel();
      final now = DateTime.now();
      model.addMessage(
        'contact:anne',
        ChatMessageView(
          id: 'own-reaction',
          text: '👍\nabcdefgh',
          isOutbound: true,
          time: now,
        ),
      );
      await tester.pumpWidget(_app(model));
      expect(find.text('You reacted 👍'), findsOneWidget);

      model.addMessage(
        'contact:mc-c',
        ChatMessageView(
          id: 'inbound-reaction',
          text: '😂\n12345678',
          isOutbound: false,
          time: now.add(const Duration(seconds: 1)),
        ),
      );
      await tester.pump();
      expect(find.text('MC C reacted 😂'), findsOneWidget);

      model.addMessage(
        'channel:public',
        ChatMessageView(
          id: 'channel-reaction',
          text: '@[anne]😂\nabcdefgh',
          isOutbound: false,
          senderName: 'falroth',
          time: now.add(const Duration(seconds: 2)),
        ),
      );
      await tester.pump();
      expect(find.text('falroth: Reacted 😂'), findsOneWidget);

      model.addMessage(
        'channel:public',
        ChatMessageView(
          id: 'own-channel-reaction',
          text: '@[falroth]👍\nabcdefgh',
          isOutbound: true,
          time: now.add(const Duration(seconds: 3)),
        ),
      );
      await tester.pump();
      expect(find.text('You reacted 👍'), findsNWidgets(2));

      model.addMessage(
        'contact:ghost',
        ChatMessageView(
          id: 'ghost-reaction',
          text: '👍\nabcdefgh',
          isOutbound: false,
          time: now.add(const Duration(seconds: 4)),
        ),
      );
      await tester.pump();
      expect(find.text('Reacted 👍'), findsOneWidget);
      expect(find.text('Unknown node reacted 👍'), findsNothing);
    });

    testWidgets(
      'timestamp shares the title line and the preview spans the subtitle',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final model = testModel();
        final now = DateTime.now();
        const longPreview =
            'a preview long enough to be ellipsized only when it can use the whole subtitle width';
        model.addMessage(
          'contact:anne',
          ChatMessageView(
            id: 'layout',
            text: longPreview,
            isOutbound: false,
            time: now,
          ),
        );
        await tester.pumpWidget(_app(model));

        final row = find.ancestor(
          of: find.text('Anne'),
          matching: find.byType(ListTile),
        );
        final title = find.descendant(of: row, matching: find.text('Anne'));
        final time = find.descendant(
          of: row,
          matching: find.text(formatListTimestamp(now)),
        );
        final titleRect = tester.getRect(title);
        final timeRect = tester.getRect(time);
        expect(timeRect.top, closeTo(titleRect.top, 1));
        expect(
          tester.getRect(row).right - timeRect.right,
          closeTo(MeshbaseSpace.gutter, 1),
        );
        final star = find.descendant(
          of: row,
          matching: find.byIcon(Icons.star),
        );
        expect(star, findsOneWidget);
        expect(tester.widget<Icon>(star).color, MeshbasePalette.dark.favourite);
        final preview = find.descendant(
          of: row,
          matching: find.text(longPreview),
        );
        expect(tester.getRect(preview).right, greaterThan(timeRect.left));
      },
    );

    testWidgets('a long title wraps on two lines beside the timestamp', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final model = testModel();
      model.putContact(
        model.contactById('anne')!.copyWith(name: 'Anne Long Station'),
      );
      await tester.pumpWidget(_app(model));

      final title = find.text('Anne Long Station');
      expect(title, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(title);
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(
        tester.getSize(title).height,
        greaterThan(tester.getSize(find.text('MC C')).height),
      );
      final time = find.text(
        formatListTimestamp(model.messagesFor('contact:anne').last.time),
      );
      expect(tester.getRect(time).top, closeTo(tester.getRect(title).top, 1));
    });

    testWidgets('an empty chat list offers one clear action', (tester) async {
      final model = AppModel();
      final controller = RadioController(model);
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: ChatsPage(model: model, controller: controller),
        ),
      );
      expect(find.text(strings.chatsEmptyTitle), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, strings.connectRadio),
        findsOneWidget,
      );
    });

    testWidgets('tapping a channel opens its thread and clears its unread', (
      tester,
    ) async {
      final model = testModel();
      await tester.pumpWidget(_app(model));

      await tester.tap(find.text('Ops'));
      await tester.pumpAndSettle();

      expect(find.text('north'), findsOneWidget);
      expect(find.text('Net check at 20:00'), findsOneWidget);
      expect(find.text(strings.unreadMessages(2)), findsOneWidget);
      expect(model.unreadFor('channel:ops'), 0);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('2'), findsNothing);
      expect(find.text(strings.unreadMessages(2)), findsNothing);
    });

    testWidgets('a failed latest message is marked in its row', (tester) async {
      final model = testModel();
      model.addMessage(
        'contact:mc-c',
        ChatMessageView(
          id: 'failed-row',
          text: 'did not go out',
          isOutbound: true,
          status: MessageStatus.failed,
          time: DateTime.now(),
        ),
      );
      await tester.pumpWidget(_app(model));
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.text('You: did not go out · No ACK'), findsOneWidget);
    });

    testWidgets(
      'own previews include radio acceptance and ACK, and a failed last '
      'message offers retry when the radio is connected',
      (tester) async {
        final model = testModel();
        await tester.pumpWidget(_app(model));
        for (final (status, expected) in <(MessageStatus, String)>[
          (MessageStatus.sent, 'You: Test · Sent to radio · Waiting for ACK'),
          (MessageStatus.failed, 'You: Test · No ACK'),
          (MessageStatus.acknowledged, 'You: Test'),
        ]) {
          if (status == MessageStatus.acknowledged) {
            model.updateMessageStatus(
              model.messagesFor('contact:mc-c').last.id,
              status,
            );
          } else {
            model.addMessage(
              'contact:mc-c',
              ChatMessageView(
                id: 'preview-${status.name}',
                text: 'Test',
                isOutbound: true,
                status: status,
                time: DateTime.now(),
              ),
            );
          }
          await tester.pump();
          expect(find.text(expected), findsOneWidget);
          if (status == MessageStatus.failed) {
            final retry = find.byTooltip(strings.unreadPreviewRetry);
            expect(retry, findsOneWidget);
            await tester.tap(retry);
            await tester.pumpAndSettle();
            expect(
              model.messagesFor('contact:mc-c').last.status,
              MessageStatus.failed,
            );
            await tester.tap(find.text('Send again'));
            await tester.pump();
            expect(
              model.messagesFor('contact:mc-c').last.status,
              MessageStatus.queued,
            );
          }
        }
      },
    );

    testWidgets(
      'unread badge is a compact pill that is not stretched by the trailing slot',
      (tester) async {
        await tester.pumpWidget(_app(testModel()));
        await tester.pumpAndSettle();

        final badge = find
            .ancestor(of: find.text('2'), matching: find.byType(Container))
            .first;
        final size = tester.getSize(badge);
        expect(size.height, lessThanOrEqualTo(24));
        expect(size.height, greaterThanOrEqualTo(16));
        expect(size.width, lessThan(40));
        final decoration =
            tester.widget<Container>(badge).decoration! as ShapeDecoration;
        expect(decoration.color, MeshbasePalette.dark.accent);
        expect(decoration.shape, isA<StadiumBorder>());
        final text = tester.widget<Text>(find.text('2'));
        expect(text.style?.color, MeshbasePalette.dark.onAccent);
        expect(text.style?.fontSize, 11);
        // The pill is centred on the row, not at the top of a tall slot.
        final row = tester.getRect(
          find.ancestor(of: find.text('Ops'), matching: find.byType(ListTile)),
        );
        final badgeRect = tester.getRect(badge);
        expect(badgeRect.center.dy, closeTo(row.center.dy, 1.0));
        expect(
          badgeRect.height,
          row.height > 24 ? lessThan(row.height) : row.height,
        );
      },
    );

    testWidgets('unread badge shows nothing for zero, caps large counts and '
        'keeps one semantic label per row', (tester) async {
      final semantics = tester.ensureSemantics();
      final model = AppModel();
      const thread = 'contact:buddy';
      model.putContact(
        ContactView(
          id: 'buddy',
          publicKeyHex: List<String>.filled(32, '11').join(),
          name: 'Buddy',
          type: ContactType.chat,
        ),
      );
      final count = model.unreadFor(thread);
      expect(count, 0);
      await tester.pumpWidget(_app(model));
      await tester.pump();
      // With no unread count the trailing slot is empty.
      expect(
        find.byKey(const ValueKey<String>('unread-badge-pill')),
        findsNothing,
      );
      expect(find.bySemanticsLabel(RegExp('unread message')), findsNothing);
      expect(find.text(strings.unreadCountSemantics(count)), findsNothing);

      for (final n in <int>[3, 99, 100, 1234]) {
        var previous = model.unreadFor(thread);
        while (previous < n) {
          model.addMessage(
            thread,
            ChatMessageView(
              id: 'badge-${previous + 1}',
              text: 'hello',
              isOutbound: false,
              time: DateTime.now(),
            ),
            unread: true,
          );
          previous = model.unreadFor(thread);
        }
        await tester.pump();
        expect(model.unreadFor(thread), n);
        final expected = n > 99 ? '99+' : '$n';
        expect(find.text(expected), findsOneWidget, reason: '$n');
        if (n > 99) expect(find.text('$n'), findsNothing);
        final pill = find.byKey(const ValueKey<String>('unread-badge-pill'));
        expect(pill, findsOneWidget);
        final size = tester.getSize(pill);
        expect(size.height, 20);
        // A small count stays under 40dp; the capped label stays a small
        // single-line pill too, never a stretched vertical one.
        if (n < 100) expect(size.width, lessThan(40), reason: '$n');
        expect(size.width, lessThan(60), reason: '$n');
        final text = tester.renderObject<RenderParagraph>(find.text(expected));
        expect(text.didExceedMaxLines, isFalse);
        // The centred 11sp line keeps its own glyph-height box inside the
        // 20dp pill instead of being stretched to the pill's height.
        expect(
          tester.getSize(find.text(expected)).height,
          lessThan(size.height),
        );
        expect(text.size.width, lessThanOrEqualTo(size.width - 12));
        // Existing row-level semantics: exactly one announcement of the
        // true unread count, on the row's own node, not repeated per child.
        final label = strings.unreadCountSemantics(n);
        final row = find.ancestor(
          of: find.text('Buddy'),
          matching: find.byType(ListTile),
        );
        expect(row, findsOneWidget);
        final rowSemantics = tester.getSemantics(row);
        expect(rowSemantics.label, contains(label));
        expect(label.allMatches(rowSemantics.label), hasLength(1));
        // The badge label is the row's; the count pixels add no second node.
        expect(
          find
              .bySemanticsLabel(label)
              .evaluate()
              .where(
                (e) => e.findAncestorWidgetOfExactType<ListTile>() == null,
              ),
          isEmpty,
        );
      }
      semantics.dispose();
    });

    testWidgets(
      'a repeater CLI thread gets a terminal avatar and compact badge',
      (tester) async {
        final model = testModel();
        model.addMessage(
          'cli:north-repeater',
          ChatMessageView(
            id: 'cli-1',
            text: 'OK - Advert sent',
            isOutbound: false,
            time: DateTime.now(),
          ),
        );
        await tester.pumpWidget(_app(model));

        expect(find.text('North repeater · CLI'), findsOneWidget);
        expect(find.byIcon(Icons.terminal), findsOneWidget);
        final badge = find
            .ancestor(of: find.text('2'), matching: find.byType(Container))
            .first;
        expect(tester.getSize(badge).width, lessThan(30));
      },
    );

    testWidgets('sending in a direct thread appends to the model', (
      tester,
    ) async {
      final model = testModel();
      await tester.pumpWidget(_app(model));

      await tester.tap(find.text('MC C'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'on my way');
      await tester.pump();
      await tester.tap(find.byTooltip(strings.sendTooltip));
      await tester.pump();

      expect(find.text('on my way'), findsOneWidget);
      expect(model.messagesFor('contact:mc-c').last.text, 'on my way');
    });

    testWidgets('the new-chat button starts a conversation from a contact', (
      tester,
    ) async {
      final model = testModel();
      await tester.pumpWidget(_app(model));

      await tester.tap(find.byTooltip(strings.newChatTooltip));
      await tester.pumpAndSettle();
      expect(find.text(strings.newChatTitle), findsOneWidget);

      await tester.tap(find.text('Anne').last);
      await tester.pumpAndSettle();

      expect(find.text('the new client looks good'), findsOneWidget);
    });

    testWidgets(
      'long press opens chat options and only explicit favourite toggles the radio',
      (tester) async {
        final (controller, transport) = await menuRadio();
        final model = testModel();
        await tester.pumpWidget(_appWithController(model, controller));

        await tester.longPress(find.text('MC C'));
        await tester.pumpAndSettle();

        expect(
          transport.sent.where((f) => f[0] == Command.addUpdateContact),
          isEmpty,
        );
        expect(find.text(strings.pinChat), findsOneWidget);
        expect(find.text(strings.archiveChat), findsOneWidget);
        await tester.tap(find.text(strings.addFavouriteAction));
        await tester.pumpAndSettle();
        expect(find.text(strings.favouriteAdded), findsOneWidget);
        final frames = transport.sent
            .where((f) => f[0] == Command.addUpdateContact)
            .toList();
        expect(frames, hasLength(1));
        expect(frames.single[34] & 0x01, 1);
      },
    );

    testWidgets('a contact local name titles its chat list row', (
      tester,
    ) async {
      final model = testModel();
      model.putContact(
        model.contactById('mc-c')!.copyWith(localName: 'Field team'),
      );
      await tester.pumpWidget(_app(model));

      expect(find.text('Field team'), findsOneWidget);
      expect(find.text('MC C'), findsNothing);
    });

    testWidgets('a channel preview uses the local alias of a known sender', (
      tester,
    ) async {
      final model = testModel();
      model.putContact(
        model.contactById('anne')!.copyWith(name: 'anne', localName: 'Annie'),
      );
      await tester.pumpWidget(_app(model));

      expect(find.text('Annie: bringing the spare antenna'), findsOneWidget);
    });

    testWidgets('a long contact name is not clipped on a phone-width row', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final model = testModel();
      model.putContact(
        model
            .contactById('north-repeater')!
            .copyWith(name: "drifty's MC Repeater"),
      );
      model.addMessage(
        'contact:north-repeater',
        ChatMessageView(
          id: 'long-name-row',
          text: 'hello',
          isOutbound: false,
          time: DateTime.now(),
        ),
      );
      await tester.pumpWidget(_app(model));

      final title = find.text("drifty's MC Repeater");
      expect(title, findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(
        tester.renderObject<RenderParagraph>(title).didExceedMaxLines,
        isFalse,
      );
    });

    testWidgets('a disconnected radio shows the queueing notice', (
      tester,
    ) async {
      final model = testModel();
      model.connection = RadioConnection.disconnected;
      await tester.pumpWidget(_app(model));

      expect(find.text(strings.radioDisconnectedBar), findsOneWidget);
    });

    testWidgets('a scheduled reconnect shows its countdown and Connect now', (
      tester,
    ) async {
      final model = testModel();
      model.connection = RadioConnection.disconnected;
      model.setReconnectSeconds(8);
      final controller = RadioController(model);
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: ChatsPage(model: model, controller: controller),
        ),
      );
      expect(find.text(strings.reconnectingIn(8)), findsOneWidget);
      expect(find.text(strings.connectNowAction), findsOneWidget);
    });

    testWidgets(
      'the radio button is white when disconnected, green when connected, '
      'and asks before disconnecting',
      (tester) async {
        final model = AppModel();
        final controller = RadioController(model);
        await tester.pumpWidget(
          MaterialApp(
            theme: MeshbaseTheme.dark(),
            home: ChatsPage(model: model, controller: controller),
          ),
        );

        // No radio connected: white disconnected icon.
        expect(find.byIcon(Icons.bluetooth_disabled), findsOneWidget);
        expect(
          tester.widget<Icon>(find.byIcon(Icons.bluetooth_disabled)).color,
          MeshbasePalette.dark.textPrimary,
        );

        model.setConnection(RadioConnection.connected);
        await tester.pump();

        expect(find.byIcon(Icons.bluetooth_connected), findsOneWidget);
        expect(
          tester.widget<Icon>(find.byIcon(Icons.bluetooth_connected)).color,
          MeshbasePalette.dark.accent,
        );

        await tester.tap(find.byIcon(Icons.bluetooth_connected));
        await tester.pumpAndSettle();
        expect(find.text(strings.disconnectConfirmTitle), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey<String>('radio-disconnect-confirm')),
        );
        await tester.pumpAndSettle();
        expect(model.connection, RadioConnection.disconnected);
        expect(find.byIcon(Icons.bluetooth_disabled), findsOneWidget);
      },
    );

    testWidgets('tapping the disconnected icon opens the scan screen', (
      tester,
    ) async {
      final model = AppModel();
      final controller = RadioController(model);
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: ChatsPage(model: model, controller: controller),
        ),
      );

      await tester.tap(find.byIcon(Icons.bluetooth_disabled));
      await tester.pumpAndSettle();

      expect(find.text(strings.connectRadio), findsOneWidget);
      expect(find.text(strings.scanForRadios), findsOneWidget);
    });
  });
}
