import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/mesh_widgets.dart' show MeshAvatar;
import 'package:meshbase/core/app_model.dart'
    show AppModel, ContactView, RadioConnection;
import 'package:meshbase/core/chat_library.dart';
import 'package:meshbase/core/delivery_status_display.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chat_thread_page.dart';
import 'package:meshbase/features/chats/composer_drafts.dart';
import 'package:meshbase/features/chats/thread_route.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart'
    show Command, maxDirectTextBytes;

import 'fixtures.dart';
import 'radio_controller_test.dart'
    show namedContactFrame, channelInfoFrame, scriptedTransport;

Widget _app(Widget page) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: page);

String _draft(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField)).controller!.text;

void main() {
  testWidgets('long thread names and paths stay readable and tappable at 2x', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const name = 'Hilltop emergency communications repeater';
    const path = 'Path: Ridge via northern relay station';
    var opens = 0;
    await tester.pumpWidget(
      _app(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 820),
            textScaler: TextScaler.linear(2),
          ),
          child: ChatThreadPage(
            threadKey: 'contact:hilltop',
            title: name,
            subtitle: path,
            isChannel: false,
            onTitleTap: () => opens++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final bar = tester.getRect(find.byType(AppBar));
    for (final label in [name, path]) {
      final text = find.text(label);
      expect(
        tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
        isFalse,
      );
      final bounds = tester.getRect(text);
      expect(bounds.top, greaterThanOrEqualTo(bar.top));
      expect(bounds.bottom, lessThanOrEqualTo(bar.bottom));
    }
    expect(
      tester.getBottomLeft(find.text(name)).dy,
      lessThanOrEqualTo(tester.getTopLeft(find.text(path)).dy),
    );
    await tester.tap(find.byType(MeshAvatar));
    await tester.tapAt(tester.getTopLeft(find.text(name)) + const Offset(8, 8));
    expect(opens, 2);
  });

  testWidgets('composer keyboard preferences apply only in chats', (
    tester,
  ) async {
    final library = ChatLibrary();
    await library.setFocusComposer(true);
    await library.setCapitalize(false);
    for (final cli in [false, true]) {
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            library: library,
            threadKey: cli ? 'cli:x' : 'contact:x',
            title: 'Alex',
            isChannel: false,
            isCli: cli,
          ),
        ),
      );
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.autofocus, !cli);
      expect(
        field.textCapitalization,
        cli ? TextCapitalization.sentences : TextCapitalization.none,
      );
    }
  });
  testWidgets('a fresh draft can queue while an earlier save is pending', (
    tester,
  ) async {
    final first = Completer<bool>();
    final second = Completer<bool>();
    final submissions = <String>[];
    await tester.pumpWidget(
      _app(
        ChatThreadPage(
          threadKey: 'contact:rapid',
          title: 'Rapid',
          isChannel: false,
          onAccept: (parts) {
            submissions.add(parts.single);
            return submissions.length == 1 ? first.future : second.future;
          },
        ),
      ),
    );
    final field = find.byType(TextField);
    for (final text in ['first', 'next']) {
      await tester.enterText(field, text);
      await tester.pump();
      final send = _sendButton(tester);
      expect(send.onPressed, isNotNull);
      send.onPressed!();
      await tester.pump();
      expect(_sendButton(tester).onPressed, isNull);
    }
    first.complete(true);
    await tester.pump();
    expect(tester.widget<TextField>(field).controller!.text, 'next');
    second.complete(true);
    await tester.pump();
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    expect(submissions, ['first', 'next']);
  });

  setUp(ComposerDrafts.clearAll);

  group('chat thread', () {
    testWidgets('unsent per-thread drafts survive leaving and reopening, and '
        'are discarded after a successful send', (tester) async {
      final sent = <String>[];
      ChatThreadPage page(String title, String key) => ChatThreadPage(
        threadKey: key,
        title: title,
        isChannel: false,
        onSend: sent.add,
      );

      // Type a draft, then leave thread A.
      await tester.pumpWidget(_app(page('Alice', 'contact:alice')));
      await tester.enterText(find.byType(TextField), 'half-written');
      await tester.pump();
      await tester.pumpWidget(_app(page('Bob', 'contact:bob')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      await tester.enterText(find.byType(TextField), 'for Bob');
      await tester.pump();

      // Reopen A: the draft is back, unchanged.
      await tester.pumpWidget(_app(page('Alice', 'contact:alice')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'half-written',
      );
      expect(
        find.text(strings.chatByteCounter(12, maxDirectTextBytes)),
        findsOneWidget,
      );

      // Sending A discards its draft; Bob's is untouched.
      await tester.tap(find.byTooltip(strings.sendTooltip));
      await tester.pump();
      expect(sent, <String>['half-written']);
      await tester.pumpWidget(_app(page('Bob', 'contact:bob')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'for Bob',
      );
      await tester.pumpWidget(_app(page('Alice', 'contact:alice')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
      'ThreadRoute keeps a draft with its contact after rename and collision',
      (tester) async {
        final model = AppModel();
        final radio = RadioController(model);
        final transport = scriptedTransport();
        final base = transport.onSend!;
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.getContacts) {
            transport.emit(<int>[0x02, 2, 0, 0, 0]);
            transport.emit(namedContactFrame('MC C'));
            final anneFrame = namedContactFrame('Anne');
            anneFrame[4] = 0x42;
            transport.emit(anneFrame);
            transport.emit(<int>[0x04, 5, 0, 0, 0]);
          } else if (frame[0] == Command.addUpdateContact) {
            transport.emit(<int>[0x00]);
          } else if (frame[0] == Command.getChannel) {
            if (frame[1] == 0) {
              transport.emit(
                channelInfoFrame(0, 'Public', List<int>.filled(16, 0x11)),
              );
            } else {
              transport.emit(<int>[0x01, 1]);
            }
          } else if (frame[0] == Command.syncNextMessage) {
            transport.emit(<int>[0x0A]);
          } else {
            base(frame);
          }
        };
        await tester.runAsync(() => radio.attach(transport));
        Widget route(String key) => MaterialApp(
          key: ValueKey<String>('thread:$key'),
          theme: MeshbaseTheme.dark(),
          home: ThreadRoute(model: model, threadKey: key),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: ThreadRoute(model: model, threadKey: 'contact:010203040506'),
          ),
        );
        await tester.pumpAndSettle();
        // The route owns the real contact ID, not the editable display title.
        expect(
          model.contacts.map((ContactView c) => c.name),
          containsAll(<String>['MC C', 'Anne']),
        );
        final first = model.contacts.singleWhere((c) => c.name == 'MC C');
        final second = model.contacts.singleWhere((c) => c.name == 'Anne');
        final firstKey = first.key;
        final secondKey = second.key;
        final ids = <String>[first.id, second.id];
        await tester.pumpWidget(route(firstKey));
        await tester.pumpAndSettle();
        expect(model.connection, RadioConnection.connected);
        expect(find.byType(ThreadRoute), findsOneWidget);
        expect(
          tester.widget<ChatThreadPage>(find.byType(ChatThreadPage)).threadKey,
          firstKey,
        );
        await tester.enterText(find.byType(TextField), 'only for MC C');
        await tester.pump();
        expect(ComposerDrafts.read(firstKey), 'only for MC C');
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'only for MC C',
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(route(secondKey));
        await tester.pumpAndSettle();
        // The radio rename and both local aliases change only display text.
        await radio.updateContact(
          radio.contactFrameFor(first, name: 'Renamed on the radio'),
        );
        model.putContact(
          model.contactById(ids[0])!.copyWith(localName: 'Team'),
        );
        model.putContact(
          model.contactById(ids[1])!.copyWith(localName: 'Team'),
        );

        expect(find.byType(ThreadRoute), findsOneWidget);
        expect(
          tester.widget<ChatThreadPage>(find.byType(ChatThreadPage)).threadKey,
          secondKey,
        );
        expect(_draft(tester), isEmpty);
        expect(ComposerDrafts.read(secondKey), isNull);
        await tester.enterText(find.byType(TextField), 'only for Anne');
        await tester.pump();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(route(firstKey));
        await tester.pumpAndSettle();
        expect(_draft(tester), 'only for MC C');
        expect(ComposerDrafts.read(secondKey), 'only for Anne');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
    testWidgets('a channel thread names senders with the red claimed-name '
        'shield, warns the names are claimed, and shows no delivery ticks', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            threadKey: 'channel:public',
            title: '# public',
            isChannel: true,
            subtitle: strings.channelWarningShort,
            messages: <ChatMessageView>[
              ChatMessageView(
                id: 'in-1',
                text: 'hello mesh',
                isOutbound: false,
                senderName: 'anna',
                time: DateTime(2026, 1, 1, 14, 3),
              ),
              ChatMessageView(
                id: 'out-1',
                text: 'hi there',
                isOutbound: true,
                status: MessageStatus.sent,
                time: DateTime(2026, 1, 1, 14, 2),
              ),
            ],
          ),
        ),
      );

      expect(find.text(strings.channelWarningShort), findsOneWidget);
      expect(find.text('anna'), findsOneWidget);
      expect(find.text('unverified'), findsNothing);
      final shield = find.byIcon(Icons.gpp_bad_outlined);
      expect(shield, findsOneWidget);
      expect(tester.widget<Icon>(shield).color, MeshbasePalette.dark.danger);
      expect(
        find.byTooltip(strings.channelClaimedSenderTooltip),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(strings.channelClaimedSenderSemantics),
        findsOneWidget,
      );
      // No channel message may ever carry a green verified shield.
      for (final icon in <IconData>[
        Icons.verified,
        Icons.verified_user,
        Icons.gpp_good,
        Icons.gpp_good_outlined,
      ]) {
        expect(find.byIcon(icon), findsNothing);
      }
      expect(find.text('hello mesh'), findsOneWidget);
      // Channel messages show their local send state, not a receipt.
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(find.byTooltip(strings.statusSent), findsOneWidget);
      expect(find.byTooltip(strings.statusAcknowledged), findsNothing);
      // Channel threads carry the avatar and the participants action.
      expect(find.byIcon(Icons.group_outlined), findsOneWidget);
      expect(find.byTooltip(strings.participantsTooltip), findsOneWidget);
      semantics.dispose();
    });

    testWidgets(
      'a known channel sender shows its local alias with the claimed-name '
      'shield',
      (tester) async {
        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              threadKey: 'channel:public',
              title: 'Public',
              isChannel: true,
              senderLabelFor: (String name) =>
                  name == 'goreth' ? 'headless' : name,
              messages: <ChatMessageView>[
                ChatMessageView(
                  id: 'alias-1',
                  text: 'hello',
                  isOutbound: false,
                  senderName: 'goreth',
                  time: DateTime(2026, 1, 1, 14, 3),
                ),
              ],
            ),
          ),
        );

        expect(find.text('headless'), findsOneWidget);
        expect(find.text('goreth'), findsNothing);
        expect(find.byIcon(Icons.gpp_bad_outlined), findsOneWidget);
        expect(
          find.byTooltip(strings.channelClaimedSenderTooltip),
          findsOneWidget,
        );
      },
    );

    testWidgets('a direct thread shows its lane and the delivery states', (
      tester,
    ) async {
      final now = DateTime(2026, 1, 1, 14, 0);
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            threadKey: 'contact:drifty',
            title: 'drifty',
            isChannel: false,
            subtitle: 'Path: Direct',
            messages: <ChatMessageView>[
              for (final entry in MessageStatus.values)
                ChatMessageView(
                  id: entry.name,
                  text: 'state ${entry.name}',
                  isOutbound: true,
                  status: entry,
                  time: now,
                ),
            ],
          ),
        ),
      );

      expect(find.text('Path: Direct'), findsOneWidget);
      expect(find.byTooltip(strings.statusQueued), findsOneWidget);
      expect(find.byTooltip(strings.statusSent), findsOneWidget);
      expect(find.byTooltip(strings.statusAcknowledged), findsOneWidget);
      // Compact failure keeps the cross; its semantics still name the state.
      expect(find.byIcon(Icons.close), findsOneWidget);
      final semantics = tester.ensureSemantics();
      for (final label in <String>[
        strings.statusSentSemantics,
        strings.statusAcknowledgedSemantics,
        strings.statusFailedSemantics,
      ]) {
        expect(find.bySemanticsLabel(label), findsOneWidget);
      }
      semantics.dispose();
      // Direct threads have no channel avatar and no participants action.
      expect(find.byIcon(Icons.group_outlined), findsNothing);
    });

    testWidgets('a direct thread shows no verification badge on inbound '
        'messages', (tester) async {
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            threadKey: 'contact:drifty',
            title: 'drifty',
            isChannel: false,
            messages: <ChatMessageView>[
              ChatMessageView(
                id: 'dm-in',
                text: 'hello from a direct contact',
                isOutbound: false,
                time: DateTime(2026, 1, 1, 14, 0),
              ),
            ],
          ),
        ),
      );

      expect(find.text('hello from a direct contact'), findsOneWidget);
      expect(find.byTooltip(strings.channelClaimedSenderTooltip), findsNothing);
      for (final icon in <IconData>[
        Icons.gpp_bad_outlined,
        Icons.verified,
        Icons.verified_user,
        Icons.gpp_good,
        Icons.gpp_good_outlined,
      ]) {
        expect(find.byIcon(icon), findsNothing);
      }
    });

    testWidgets('tapping a failed message asks for a retry', (tester) async {
      final retried = <String>[];
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            threadKey: 'contact:drifty',
            title: 'drifty',
            isChannel: false,
            onRetry: (ChatMessageView message) => retried.add(message.id),
            messages: <ChatMessageView>[
              ChatMessageView(
                id: 'msg-1',
                text: 'oops',
                isOutbound: true,
                status: MessageStatus.failed,
                time: DateTime(2026, 1, 1, 14, 0),
              ),
            ],
          ),
        ),
      );

      await tester.tap(find.text('oops'));
      expect(retried, <String>['msg-1']);
      expect(find.text('14:00'), findsNothing);
      expect(
        find.bySemanticsLabel(strings.statusFailedSemantics),
        findsOneWidget,
      );
      expect(find.byTooltip(strings.retryTooltip), findsOneWidget);
      expect(
        tester
            .binding
            .renderViews
            .first
            .owner!
            .semanticsOwner!
            .rootSemanticsNode!
            .toStringDeep(),
        contains('tooltip: "${strings.retryTooltip}"'),
      );
      expect(retried, <String>['msg-1']);
      semantics.dispose();
    });

    testWidgets('a failed channel message can be retried', (tester) async {
      final retried = <String>[];
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            threadKey: 'channel:public',
            title: '# public',
            isChannel: true,
            onRetry: (ChatMessageView message) => retried.add(message.id),
            messages: <ChatMessageView>[
              ChatMessageView(
                id: 'chan-fail',
                text: 'never sent',
                isOutbound: true,
                status: MessageStatus.failed,
                time: DateTime(2026, 1, 1, 14, 0),
              ),
            ],
          ),
        ),
      );
      await tester.tap(find.text('never sent'));
      expect(retried, <String>['chan-fail']);
      expect(find.text('14:00'), findsNothing);
    });

    testWidgets(
      'per-bubble timestamps start hidden and a tap reveals only the tapped '
      "bubble's time while status marks stay visible",
      (tester) async {
        final retried = <String>[];
        final time = _today(12);
        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              threadKey: 'contact:drifty',
              title: 'drifty',
              isChannel: false,
              onRetry: (ChatMessageView message) => retried.add(message.id),
              messages: <ChatMessageView>[
                ChatMessageView(
                  id: 'first',
                  text: 'first message',
                  isOutbound: false,
                  time: time,
                ),
                ChatMessageView(
                  id: 'second',
                  text: 'second message',
                  isOutbound: true,
                  status: MessageStatus.sent,
                  time: time.add(const Duration(minutes: 1)),
                ),
                ChatMessageView(
                  id: 'third',
                  text: 'third message',
                  isOutbound: true,
                  status: MessageStatus.acknowledged,
                  time: time.add(const Duration(minutes: 2)),
                ),
              ],
            ),
          ),
        );

        expect(find.text('12:00'), findsNothing);
        expect(find.text('12:01'), findsNothing);
        expect(find.text('12:02'), findsNothing);
        expect(find.text('Today'), findsOneWidget);
        expect(find.byIcon(Icons.check), findsOneWidget);
        expect(find.byIcon(Icons.done_all), findsOneWidget);
        expect(find.byTooltip(strings.statusSent), findsOneWidget);
        expect(find.byTooltip(strings.statusAcknowledged), findsOneWidget);

        await tester.tap(find.text('first message'));
        await tester.pump();
        expect(find.text('12:00'), findsOneWidget);
        expect(find.text('12:01'), findsNothing);
        expect(find.text('12:02'), findsNothing);
        expect(find.byIcon(Icons.check), findsOneWidget);
        expect(find.byIcon(Icons.done_all), findsOneWidget);
        expect(retried, isEmpty);

        await tester.tap(find.text('second message'));
        await tester.pump();
        expect(find.text('12:00'), findsNothing);
        expect(find.text('12:01'), findsOneWidget);
        expect(find.text('12:02'), findsNothing);
        expect(find.byIcon(Icons.check), findsOneWidget);
        expect(find.byIcon(Icons.done_all), findsOneWidget);
        expect(retried, isEmpty);

        await tester.longPress(find.text('third message'));
        await tester.pumpAndSettle();
        expect(find.text(strings.copyAction), findsOneWidget);
        expect(find.text(strings.messageInfoTimeLabel), findsOneWidget);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'hiding timestamps keeps every descriptive delivery state icon and '
      'label visible',
      (tester) async {
        final retried = <String>[];
        final time = _today(12);
        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              threadKey: 'contact:drifty',
              title: 'drifty',
              isChannel: false,
              deliveryStatusDisplay: DeliveryStatusDisplay.descriptive,
              onRetry: (ChatMessageView message) => retried.add(message.id),
              messages: <ChatMessageView>[
                for (final (index, status) in [
                  MessageStatus.queued,
                  MessageStatus.sent,
                  MessageStatus.acknowledged,
                  MessageStatus.failed,
                ].indexed)
                  ChatMessageView(
                    id: status.name,
                    text: 'message ${status.name}',
                    isOutbound: true,
                    status: status,
                    time: time.add(Duration(minutes: index)),
                  ),
              ],
            ),
          ),
        );

        for (final label in <String>[
          strings.statusSent,
          strings.statusAcknowledged,
          strings.statusFailed,
        ]) {
          expect(
            find.text(label),
            findsAtLeastNWidgets(1),
            reason: 'status label $label remains visible',
          );
        }
        expect(find.text(strings.statusQueued), findsNWidgets(2));
        expect(find.byIcon(Icons.hourglass_top), findsOneWidget);
        expect(find.byIcon(Icons.check), findsOneWidget);
        expect(find.byIcon(Icons.done_all), findsOneWidget);
        expect(find.byIcon(Icons.error_outline), findsOneWidget);
        for (final hidden in <String>['12:00', '12:01', '12:02', '12:03']) {
          expect(find.text(hidden), findsNothing);
        }

        await tester.tap(find.text('message sent'));
        await tester.pump();
        expect(find.text('12:01'), findsOneWidget);
        expect(find.text('12:00'), findsNothing);
        expect(find.text(strings.statusSent), findsOneWidget);

        await tester.tap(find.text('message failed'));
        await tester.pump();
        expect(retried, <String>['failed']);
        expect(find.text('12:03'), findsNothing);
        expect(find.text(strings.statusFailed), findsWidgets);
        expect(find.byIcon(Icons.error_outline), findsOneWidget);
      },
    );

    testWidgets(
      'tapping a received contact card reveals its timestamp and still offers '
      'to add the contact',
      (tester) async {
        var addContactTaps = 0;
        final uri =
            'meshcore://contact/add?name=Alice&public_key=${'ab' * 32}&type=1';
        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              threadKey: 'channel:public',
              title: '# public',
              isChannel: true,
              onContactCardTap: (_) => addContactTaps++,
              messages: <ChatMessageView>[
                ChatMessageView(
                  id: 'card-tap',
                  text: uri,
                  isOutbound: false,
                  senderName: 'Alice',
                  time: _today(12),
                ),
              ],
            ),
          ),
        );

        expect(find.text('12:00'), findsNothing);
        await tester.tap(find.text(strings.contactCardReceivedBody));
        await tester.pump();

        expect(find.text('12:00'), findsOneWidget);
        expect(addContactTaps, 1);
        expect(find.byIcon(Icons.gpp_bad_outlined), findsOneWidget);
      },
    );

    testWidgets(
      'a five-minute gap still shows its own time divider while bubble '
      'timestamps stay hidden',
      (tester) async {
        final time = _today(11);
        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              threadKey: 'contact:drifty',
              title: 'drifty',
              isChannel: false,
              messages: <ChatMessageView>[
                ChatMessageView(
                  id: 'gap-1',
                  text: 'before the pause',
                  isOutbound: false,
                  time: time,
                ),
                ChatMessageView(
                  id: 'gap-2',
                  text: 'after the pause',
                  isOutbound: false,
                  time: time.add(const Duration(minutes: 10)),
                ),
              ],
            ),
          ),
        );

        expect(find.text('11:00'), findsNothing);
        expect(find.text('11:10'), findsOneWidget);
        expect(find.text('Today'), findsOneWidget);
      },
    );

    testWidgets(
      'numbered channel messages preserve text and announce the split',
      (tester) async {
        final sent = <String>[];
        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              threadKey: 'channel:1',
              title: 'Public',
              isChannel: true,
              maxTextBytes: 118,
              onSend: sent.add,
            ),
          ),
        );
        final text = 'é' * 110;
        await tester.enterText(find.byType(TextField), text);
        await tester.pump();
        expect(find.text(strings.multipartHint(2)), findsOneWidget);
        await tester.tap(find.byTooltip(strings.sendTooltip));
        await tester.pumpAndSettle();
        expect(sent, ['[1/2] ${"é" * 56}', '[2/2] ${"é" * 54}']);
        expect(find.text(strings.multipartAccepted(2)), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty,
        );
      },
    );

    testWidgets('failed multipart acceptance keeps the entire direct draft', (
      tester,
    ) async {
      final text = 'x' * 158;
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            threadKey: 'contact:x',
            title: 'X',
            isChannel: false,
            onAccept: (parts) async {
              expect(parts, ['[1/2] ${"x" * 151}', '[2/2] ${"x" * 7}']);
              return false;
            },
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), text);
      await tester.pump();
      await tester.tap(find.byTooltip(strings.sendTooltip));
      await tester.pumpAndSettle();
      expect(find.text(strings.multipartAccepted(2)), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        text,
      );
    });

    testWidgets(
      'the composer counts UTF-8 bytes and previews multipart sends',
      (tester) async {
        await tester.pumpWidget(
          _app(
            const ChatThreadPage(
              threadKey: 'contact:drifty',
              title: 'drifty',
              isChannel: false,
            ),
          ),
        );

        final field = find.byType(TextField);
        // A short draft still shows the compact budget readout.
        await tester.enterText(field, 'hello');
        await tester.pump();
        expect(
          find.text(strings.chatByteCounter(5, maxDirectTextBytes)),
          findsOneWidget,
        );
        expect(
          find.text(strings.directBudgetExplanation(maxDirectTextBytes)),
          findsNothing,
        );

        await tester.enterText(field, 'a' * maxDirectTextBytes);
        await tester.pump();

        expect(
          find.text(
            strings.chatByteCounter(maxDirectTextBytes, maxDirectTextBytes),
          ),
          findsOneWidget,
        );
        expect(_sendButton(tester).onPressed, isNotNull);

        await tester.enterText(field, 'a' * 160);
        await tester.pump();
        expect(find.text(strings.multipartHint(2)), findsOneWidget);
        expect(_sendButton(tester).onPressed, isNotNull);

        // A multi-byte character counts for more than one byte, and the
        // draft is kept in the field.
        await tester.enterText(field, '${'a' * 159}é');
        await tester.pump();

        expect(find.text(strings.multipartHint(2)), findsOneWidget);
        expect(_sendButton(tester).onPressed, isNotNull);
        expect(
          tester.widget<TextField>(field).controller!.text,
          '${'a' * 159}é',
        );
      },
    );

    testWidgets('the placeholder is short and the field has a stable label', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          const ChatThreadPage(
            threadKey: 'channel:public',
            title: '# public',
            isChannel: true,
          ),
        ),
      );

      expect(find.text(strings.messageShortPlaceholder), findsOneWidget);
      expect(
        find.bySemanticsLabel(strings.messageFieldSemantics('# public')),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('a channel budget accounts for the sender prefix', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const ChatThreadPage(
            threadKey: 'channel:public',
            title: '# public',
            isChannel: true,
            maxTextBytes: 5,
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), '123456');
      await tester.pump();
      expect(find.text(strings.bytesOverShorten(1)), findsOneWidget);
      expect(
        find.text(strings.channelBudgetExplanation(5, 155)),
        findsOneWidget,
      );
    });

    testWidgets('tapping the always-visible counter explains the budget', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const ChatThreadPage(
            threadKey: 'contact:drifty',
            title: 'drifty',
            isChannel: false,
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'hello');
      await tester.pump();
      expect(
        find.text(strings.chatByteCounter(5, maxDirectTextBytes)),
        findsOneWidget,
      );
      expect(
        find.text(strings.directBudgetExplanation(maxDirectTextBytes)),
        findsNothing,
      );

      final counter = find.byKey(
        const ValueKey<String>('composer-byte-counter'),
      );
      expect(tester.getSize(counter).height, 24);
      expect(
        tester.getSize(counter).width,
        tester.getSize(find.byKey(const ValueKey('composer-pill'))).width,
      );
      await tester.tapAt(
        tester.getRect(counter).bottomCenter - const Offset(0, 2),
      );
      await tester.pump();
      expect(
        find.text(strings.directBudgetExplanation(maxDirectTextBytes)),
        findsOneWidget,
      );
    });

    testWidgets(
      'sending hands the message to the parent and clears the composer',
      (tester) async {
        final sent = <String>[];
        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              threadKey: 'contact:drifty',
              title: 'drifty',
              isChannel: false,
              onSend: sent.add,
            ),
          ),
        );

        // Empty: the send button is disabled.
        expect(_sendButton(tester).onPressed, isNull);

        await tester.enterText(find.byType(TextField), '  first contact   ');
        await tester.pump();
        await tester.tap(find.byTooltip(strings.sendTooltip));
        await tester.pump();

        expect(sent, <String>['first contact']);
        expect(find.text('first contact'), findsNothing);
        // The byte budget readout stays visible for the empty draft.
        expect(
          find.text(strings.chatByteCounter(0, maxDirectTextBytes)),
          findsOneWidget,
        );
      },
    );

    testWidgets('an empty thread says so by name', (tester) async {
      await tester.pumpWidget(
        _app(
          const ChatThreadPage(
            threadKey: 'channel:public',
            title: '# public',
            isChannel: true,
          ),
        ),
      );

      expect(find.text(strings.threadEmpty('# public')), findsOneWidget);
    });

    testWidgets('a disconnected radio warns without blocking the composer', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const ChatThreadPage(
            threadKey: 'contact:drifty',
            title: 'drifty',
            isChannel: false,
            connected: false,
          ),
        ),
      );

      expect(find.text(strings.radioDisconnectedBar), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('offline thread offers connect and reconnect actions', (
      tester,
    ) async {
      var actions = 0;
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            threadKey: 'contact:drifty',
            title: 'drifty',
            isChannel: false,
            connected: false,
            onConnectNow: () => actions++,
          ),
        ),
      );
      await tester.tap(find.text(strings.connectNowAction));
      expect(actions, 1);
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            threadKey: 'contact:drifty',
            title: 'drifty',
            isChannel: false,
            connected: false,
            reconnectSeconds: 8,
            queuedCount: 2,
            onConnectNow: () => actions++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(strings.reconnectingIn(8)), findsOneWidget);
      expect(find.text(strings.queuedMessagesWaiting(2)), findsNothing);
      await tester.tap(find.text(strings.reconnectNowAction));
      expect(actions, 2);
    });

    testWidgets('a scheduled retry from ThreadRoute reconnects immediately', (
      tester,
    ) async {
      final model = testModel();
      model.setConnection(RadioConnection.disconnected);
      model.setReconnectSeconds(8);
      final controller = RadioController(model);
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: ThreadRoute(
            model: model,
            threadKey: 'contact:mc-c',
            controller: controller,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(strings.reconnectingIn(8)), findsOneWidget);
      await tester.tap(find.text(strings.reconnectNowAction));
      await tester.pump();
      expect(model.reconnectSeconds, isNull);
    });

    testWidgets('a disconnected thread shows how many messages are waiting', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const ChatThreadPage(
            threadKey: 'contact:drifty',
            title: 'drifty',
            isChannel: false,
            connected: false,
            queuedCount: 2,
          ),
        ),
      );
      expect(find.text(strings.queuedMessagesWaiting(2)), findsOneWidget);
    });

    testWidgets('consecutive messages from one sender share a single name', (
      tester,
    ) async {
      final noon = _today(12);
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            threadKey: 'channel:public',
            title: '# public',
            isChannel: true,
            messages: <ChatMessageView>[
              for (var i = 0; i < 3; i++)
                ChatMessageView(
                  id: 'a$i',
                  text: 'anna says $i',
                  isOutbound: false,
                  senderName: 'anna',
                  time: noon.add(Duration(seconds: 10 * i)),
                ),
              ChatMessageView(
                id: 'b0',
                text: 'ben replies',
                isOutbound: false,
                senderName: 'ben',
                time: noon.add(const Duration(seconds: 40)),
              ),
            ],
          ),
        ),
      );

      // One header for the three-message group, one for the next sender.
      expect(find.text('anna'), findsOneWidget);
      expect(find.text('ben'), findsOneWidget);
      expect(find.text('anna says 0'), findsOneWidget);
      expect(find.text('anna says 2'), findsOneWidget);
    });

    testWidgets('each calendar day gets its own separator', (tester) async {
      final now = DateTime.now();
      final yesterday = DateTime(now.year, now.month, now.day - 1, 12);
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            threadKey: 'contact:drifty',
            title: 'drifty',
            isChannel: false,
            messages: <ChatMessageView>[
              ChatMessageView(
                id: 'old',
                text: 'from yesterday',
                isOutbound: false,
                time: yesterday,
              ),
              ChatMessageView(
                id: 'new',
                text: 'from today',
                isOutbound: false,
                time: _today(12),
              ),
            ],
          ),
        ),
      );

      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
    });

    testWidgets('a long press offers copy, and retry for a failed message', (
      tester,
    ) async {
      final retried = <String>[];
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            threadKey: 'contact:drifty',
            title: 'drifty',
            isChannel: false,
            onRetry: (ChatMessageView message) => retried.add(message.id),
            messages: <ChatMessageView>[
              ChatMessageView(
                id: 'ok',
                text: 'delivered text',
                isOutbound: true,
                status: MessageStatus.sent,
                time: _today(12),
              ),
              ChatMessageView(
                id: 'bad',
                text: 'failed text',
                isOutbound: true,
                status: MessageStatus.failed,
                time: _today(13),
              ),
            ],
          ),
        ),
      );

      await tester.longPress(find.text('delivered text'));
      await tester.pumpAndSettle();
      expect(find.text(strings.copyAction), findsOneWidget);
      expect(find.text(strings.retryInlineAction), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await tester.longPress(find.text('failed text'));
      await tester.pumpAndSettle();
      expect(find.text(strings.retryInlineAction), findsOneWidget);
      expect(find.text(strings.retrySendAction), findsOneWidget);
      await tester.tap(find.text(strings.retrySendAction));
      await tester.pumpAndSettle();
      expect(retried, <String>['bad']);
    });

    testWidgets(
      'short bubbles hug their text while the send button and Retry stay '
      '48dp actions',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final retried = <String>[];
        var sent = <String>[];
        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              threadKey: 'contact:drifty',
              title: 'drifty',
              isChannel: false,
              onSend: (String text) => sent.add(text),
              onRetry: (ChatMessageView message) => retried.add(message.id),
              messages: <ChatMessageView>[
                ChatMessageView(
                  id: 'bad',
                  text: 'failed text',
                  isOutbound: true,
                  status: MessageStatus.failed,
                  time: _today(12),
                ),
              ],
            ),
          ),
        );

        expect(find.text(strings.statusFailed), findsOneWidget);
        expect(find.text(strings.retryInlineAction), findsOneWidget);
        expect(
          tester.getSize(find.byTooltip(strings.sendTooltip)),
          const Size.square(48),
        );
        final captionRow = find.byKey(
          const ValueKey<String>('failed-message-retry'),
        );
        expect(tester.getSize(captionRow).height, greaterThanOrEqualTo(48));
        final retryRect = tester.getRect(captionRow);
        // The whole painted bubble is the tap target, but it keeps the
        // intrinsic height of its padded single line instead of 48dp.
        final bubble = find.byKey(const ValueKey<String>('message-body-bad'));
        final body = tester.getRect(bubble);
        expect(body.height, lessThan(48));
        await tester.tapAt(retryRect.center);
        expect(retried, <String>['bad']);
        await tester.tapAt(body.center);
        expect(retried, <String>['bad', 'bad']);
        await tester.enterText(find.byType(TextField), 'draft');
        await tester.pump();
        await tester.tap(find.byTooltip(strings.sendTooltip));
        await tester.pump();
        expect(sent, <String>['draft']);
        semantics.dispose();
      },
    );

    testWidgets(
      'short outgoing and incoming bubbles gain no empty minimum-height '
      'space and long messages are unaffected',
      (tester) async {
        final time = _today(12);
        const shortOut = 'Yep';
        const shortIn = "that's right";
        const longIn =
            'A long incoming message that wraps over several lines '
            'so the bubble is taller than a single touch target.';
        Widget page(List<ChatMessageView> messages) => _app(
          ChatThreadPage(
            threadKey: 'contact:drifty',
            title: 'drifty',
            isChannel: false,
            messages: messages,
          ),
        );
        ChatMessageView message(
          String id,
          String text, {
          required bool out,
          Duration offset = Duration.zero,
        }) => ChatMessageView(
          id: id,
          text: text,
          isOutbound: out,
          status: out ? MessageStatus.acknowledged : null,
          time: time.add(offset),
        );

        // One outgoing bubble and two incoming bubbles, all laid out in the
        // same viewport: the two incoming rows share a group and show the
        // tight 2dp gap, with only the normal row spacing around the outgoing
        // row. Incoming rows sit above the outgoing row in the reversed list.
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          page(<ChatMessageView>[
            message('out', shortOut, out: true),
            message('in', shortIn, out: false),
            message('long-in', longIn, out: false),
          ]),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final ids = <String>['in', 'long-in', 'out'];
        final written = <(String, String)>[
          ('in', shortIn),
          ('long-in', longIn),
          ('out', shortOut),
        ];
        // Height of the painted content as laid out without any surrounding
        // minimum-height constraint, at the width each bubble actually gets.
        double naturalPaintedHeight(Finder bubble) {
          final contentFinder = find.descendant(
            of: bubble,
            matching: find.byWidgetPredicate(
              (Widget widget) =>
                  widget is Padding &&
                  widget.child != null &&
                  widget.padding.vertical == 14,
            ),
          );
          expect(contentFinder, findsOneWidget, reason: '$bubble');
          // The body text itself (the meta row's status/time also paints
          // through a RichText); it is the first one laid out in the bubble.
          final paragraph = tester.renderObject<RenderBox>(
            find
                .descendant(of: contentFinder, matching: find.byType(RichText))
                .first,
          );
          final width = paragraph.size.width;
          final intrinsic = paragraph.getMaxIntrinsicHeight(width);
          // The single-line bubble is one intrinsic line with 8dp above and
          // 6dp below it; a wrapped bubble is intrinsically several lines.
          return intrinsic + 14;
        }

        final paintedRects = <String, Rect>{
          for (final id in ids)
            id: tester.getRect(
              find.descendant(
                of: find.byKey(ValueKey<String>('message-body-$id')),
                matching: find.byType(DecoratedBox),
              ),
            ),
        };
        for (final (id, text) in written) {
          final bubble = find.byKey(ValueKey<String>('message-body-$id'));
          final painted = paintedRects[id]!;
          final textRect = tester.getRect(find.text(text));
          // The gesture surface is exactly the painted bubble (no invisible
          // wrapper adding height).
          expect(tester.getRect(bubble), painted, reason: id);
          // Only the row rhythm separates consecutive bubbles: 2dp between
          // two incoming bubbles in one group, 6dp when a group starts.
          // Leftover forced bubble height would show up in this gap.
          // Incoming rows sit above the outgoing row in the reversed list.
          if (id == 'in') {
            expect(
              paintedRects['long-in']!.top - painted.bottom,
              2,
              reason: 'incoming in-group spacing',
            );
          }
          // The painted bubble is exactly its unconstrained natural height.
          expect(
            painted.height,
            closeTo(naturalPaintedHeight(bubble), 0.01),
            reason: '$id has no forced minimum height',
          );
          // The painted padding is 8dp above and 6dp below the text on both
          // sides of the conversation: nothing is pushed off-centre.
          expect(textRect.top - painted.top, 8, reason: id);
          expect(painted.bottom - textRect.bottom, 6, reason: id);
          if (id == 'out' || id == 'in') {
            expect(painted.height, lessThan(48), reason: id);
            expect(textRect.height, lessThan(30), reason: '$id is one line');
          } else {
            expect(painted.height, greaterThan(48), reason: id);
            expect(textRect.height, greaterThan(34), reason: '$id wraps');
          }
        }
        // Neither direction gains extra height: the two short bubbles match
        // and the long incoming bubble is taller than a touch target.
        expect(paintedRects['out']!.height, paintedRects['in']!.height);
        expect(paintedRects['long-in']!.height, greaterThan(48));
        // Outbound also confirms the same with the delivery status marks that
        // the direct chat shows next to the text (one check and two checks).
        for (final status in <MessageStatus>[
          MessageStatus.sent,
          MessageStatus.acknowledged,
        ]) {
          await tester.pumpWidget(
            page(<ChatMessageView>[
              message('status', shortOut, out: true).copyWith(status: status),
              message('status-in', shortIn, out: false),
            ]),
          );
          expect(tester.takeException(), isNull);
          for (final id in <String>['status', 'status-in']) {
            final bubble = find.byKey(ValueKey<String>('message-body-$id'));
            final painted = tester.getRect(
              find.descendant(of: bubble, matching: find.byType(DecoratedBox)),
            );
            expect(painted.height, lessThan(48), reason: '${status.name} $id');
            expect(
              painted.height,
              closeTo(naturalPaintedHeight(bubble), 0.01),
              reason: '${status.name} $id',
            );
            expect(tester.getRect(bubble), painted, reason: status.name);
          }
        }

        // The failed send keeps the failed caption and a separate 48dp Retry
        // row below a natural-size failed bubble; the whole bubble remains
        // a tap-to-retry target of its own natural size.
        final retried = <String>[];
        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              threadKey: 'contact:drifty',
              title: 'drifty',
              isChannel: false,
              onRetry: (ChatMessageView m) => retried.add(m.id),
              messages: <ChatMessageView>[
                message(
                  'failed',
                  'Yep',
                  out: true,
                ).copyWith(status: MessageStatus.failed),
              ],
            ),
          ),
        );
        final failedBubble = find.byKey(
          const ValueKey<String>('message-body-failed'),
        );
        final failedRect = tester.getRect(failedBubble);
        expect(failedRect.height, lessThan(48));
        expect(
          failedRect.height,
          closeTo(naturalPaintedHeight(failedBubble), 0.01),
        );
        expect(find.text(strings.statusFailed), findsOneWidget);
        final retry = find.byKey(
          const ValueKey<String>('failed-message-retry'),
        );
        expect(tester.getRect(retry).height, greaterThanOrEqualTo(48));
        expect(
          tester.getRect(retry).top,
          greaterThanOrEqualTo(failedRect.bottom),
        );
        await tester.tap(retry);
        expect(retried, <String>['failed']);
        await tester.tap(failedBubble);
        expect(retried, <String>['failed', 'failed']);
      },
    );

    testWidgets('thread help opens only the guide for its thread type', (
      tester,
    ) async {
      const channel = MethodChannel('com.dw.meshbase/manual');
      final messenger = tester.binding.defaultBinaryMessenger;
      final paths = <Object?>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        paths.add(call.arguments);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      for (final (type, path) in [
        ('contact', '/chats/compose/'),
        ('channel', '/chats/channels/'),
        ('cli', '/tools/console/'),
      ]) {
        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              threadKey: '$type:private',
              title: 'Private name',
              isChannel: type == 'channel',
              isCli: type == 'cli',
              onMenuSelected: (_) =>
                  fail('Help must not trigger a radio action'),
            ),
          ),
        );
        await tester.tap(find.byTooltip(strings.moreTooltip));
        await tester.pumpAndSettle();
        await tester.tap(find.text(strings.userManual));
        await tester.pumpAndSettle();
        expect(paths.single, path);
        paths.clear();
      }
    });

    testWidgets('the overflow menu offers the right actions per thread kind', (
      tester,
    ) async {
      final selected = <ThreadMenuAction>[];
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            threadKey: 'channel:public',
            title: '# public',
            isChannel: true,
            onMenuSelected: selected.add,
          ),
        ),
      );

      await tester.tap(find.byTooltip(strings.moreTooltip));
      await tester.pumpAndSettle();
      expect(find.text(strings.channelInfo), findsOneWidget);
      expect(find.text(strings.clearAllMessages), findsOneWidget);
      await tester.tap(find.text(strings.channelInfo));
      await tester.pumpAndSettle();
      expect(selected, <ThreadMenuAction>[ThreadMenuAction.channelInfo]);

      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            threadKey: 'contact:drifty',
            title: 'drifty',
            isChannel: false,
            onMenuSelected: selected.add,
          ),
        ),
      );
      await tester.tap(find.byTooltip(strings.moreTooltip));
      await tester.pumpAndSettle();
      expect(find.text(strings.requestTelemetry), findsOneWidget);
      expect(find.text(strings.fixFloodMode), findsOneWidget);
      expect(find.text(strings.channelInfo), findsNothing);
    });

    testWidgets(
      'the direct overflow menu puts mute/unmute first and keeps every '
      'existing action',
      (tester) async {
        final selected = <ThreadMenuAction>[];
        final labels = <String>[
          strings.muteConversation,
          strings.requestTelemetry,
          strings.setPath,
          strings.resetOutgoingPath,
          strings.pathHashSize,
          strings.fixFloodMode,
        ];
        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              threadKey: 'contact:drifty',
              title: 'drifty',
              isChannel: false,
              onMenuSelected: selected.add,
            ),
          ),
        );
        await tester.tap(find.byTooltip(strings.moreTooltip));
        await tester.pumpAndSettle();
        for (final label in labels) {
          expect(find.text(label), findsOneWidget);
        }
        for (var i = 0; i < labels.length - 1; i++) {
          expect(
            tester.getTopLeft(find.text(labels[i])).dy,
            lessThan(tester.getTopLeft(find.text(labels[i + 1])).dy),
            reason: '${labels[i]} must come before ${labels[i + 1]}',
          );
        }
        await tester.tap(find.text(strings.muteConversation));
        await tester.pumpAndSettle();
        expect(selected, <ThreadMenuAction>[ThreadMenuAction.muteConversation]);

        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              threadKey: 'contact:drifty',
              title: 'drifty',
              isChannel: false,
              muted: true,
              onMenuSelected: selected.add,
            ),
          ),
        );
        await tester.tap(find.byTooltip(strings.moreTooltip));
        await tester.pumpAndSettle();
        final unmute = find.text(strings.unmuteConversation);
        expect(unmute, findsOneWidget);
        expect(
          tester.getTopLeft(unmute).dy,
          lessThan(tester.getTopLeft(find.text(strings.requestTelemetry)).dy),
        );
        expect(find.text(strings.muteConversation), findsNothing);
        await tester.tap(unmute);
        await tester.pumpAndSettle();
        expect(selected.last, ThreadMenuAction.unmuteConversation);
      },
    );

    testWidgets(
      'jump to latest appears only beyond 480 dp and returns to the newest '
      'message',
      (tester) async {
        final base = _today(12);
        final messages = <ChatMessageView>[
          for (var i = 0; i < 80; i++)
            ChatMessageView(
              id: 'jump-$i',
              text: 'jump message $i',
              isOutbound: i.isOdd,
              status: i.isOdd ? MessageStatus.sent : null,
              time: base.add(Duration(seconds: i * 10)),
            ),
        ];
        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              threadKey: 'contact:drifty',
              title: 'drifty',
              isChannel: false,
              messages: messages,
            ),
          ),
        );
        await tester.pump();

        final scrollable = tester.state<ScrollableState>(
          find.descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          ),
        );
        AnimatedOpacity jumpOpacity() => tester
            .widgetList<AnimatedOpacity>(
              find.ancestor(
                of: find.byTooltip(strings.jumpToLatestTooltip),
                matching: find.byType(AnimatedOpacity),
              ),
            )
            .firstWhere(
              (AnimatedOpacity opacity) =>
                  opacity.duration == const Duration(milliseconds: 160),
            );

        expect(scrollable.position.pixels, 0);
        expect(jumpOpacity().opacity, 0);

        scrollable.position.jumpTo(479);
        await tester.pump();
        expect(jumpOpacity().opacity, 0);

        scrollable.position.jumpTo(481);
        await tester.pump();
        expect(scrollable.position.pixels, 481);
        expect(jumpOpacity().opacity, 1);

        await tester.tap(find.byTooltip(strings.jumpToLatestTooltip));
        await tester.pumpAndSettle();
        expect(scrollable.position.pixels, 0);
        expect(jumpOpacity().opacity, 0);
      },
    );
  });
}

/// Today at [hour]:00, so a "Today" label holds whenever the test runs.
DateTime _today(int hour) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, hour);
}

IconButton _sendButton(WidgetTester tester) {
  return tester.widget<IconButton>(
    find.ancestor(
      of: find.byTooltip(strings.sendTooltip),
      matching: find.byType(IconButton),
    ),
  );
}
