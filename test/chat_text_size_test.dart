import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/chat_text_size.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chat_thread_page.dart';
import 'package:meshbase/features/chats/thread_route.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: home);

DateTime _todayAt(int hour, int minute) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, hour, minute);
}

/// On the default 800 px test surface the bubble is capped at 560 logical px;
/// its horizontal padding (13 + 11) leaves this much room for the content.
const double _bubbleTextWidth = 536;

void main() {
  sqfliteFfiInit();

  group('chat text size presets', () {
    testWidgets('contact-card instructions stay UI chrome at every preset', (
      tester,
    ) async {
      final base = MeshbaseTheme.dark().textTheme.bodyMedium!.fontSize;
      final uri =
          'meshcore://contact/add?name=Alice&public_key=${'ab' * 32}&type=1';
      for (final preset in ChatTextSize.values) {
        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              threadKey: 'contact:drifty',
              title: 'drifty',
              isChannel: false,
              chatTextSize: preset,
              messages: <ChatMessageView>[
                ChatMessageView(
                  id: 'card',
                  text: uri,
                  isOutbound: false,
                  time: _todayAt(12, 0),
                ),
              ],
            ),
          ),
        );
        await tester.pump();
        final instruction = tester.widget<Text>(
          find.text(Strings.contactCardReceivedBody),
        );
        expect(
          instruction.style!.fontSize,
          closeTo(base!, 0.001),
          reason: 'card instructions must not follow ${preset.storageKey}',
        );
        expect(find.text('Alice'), findsOneWidget);
      }
    });

    for (final preset in ChatTextSize.values) {
      testWidgets(
        '${preset.storageKey} scales only the message body in direct, '
        'channel and CLI bubbles',
        (tester) async {
          final theme = MeshbaseTheme.dark();
          final base = theme.textTheme.bodyMedium!;
          final expectedSize = base.fontSize! * preset.scale;
          final time = _todayAt(12, 0);

          for (final variant
              in <
                ({
                  String name,
                  String title,
                  bool isChannel,
                  String incoming,
                  String outgoing,
                  int incomingType,
                  int outgoingType,
                })
              >[
                (
                  name: 'direct',
                  title: 'drifty',
                  isChannel: false,
                  incoming: 'hello mesh',
                  outgoing: 'hi there',
                  incomingType: 0,
                  outgoingType: 0,
                ),
                (
                  name: 'channel',
                  title: '# public',
                  isChannel: true,
                  incoming: 'hello channel',
                  outgoing: 'hi channel',
                  incomingType: 0,
                  outgoingType: 0,
                ),
                (
                  name: 'CLI',
                  title: 'North repeater · CLI',
                  isChannel: false,
                  incoming: 'Uptime: 10s',
                  outgoing: 'ver',
                  incomingType: 1,
                  outgoingType: 3,
                ),
              ]) {
            await tester.pumpWidget(
              MaterialApp(
                key: ValueKey<String>(variant.name),
                theme: theme,
                home: ChatThreadPage(
                  threadKey: variant.name == 'CLI'
                      ? 'cli:north-repeater'
                      : variant.isChannel
                      ? 'channel:public'
                      : 'contact:drifty',
                  title: variant.title,
                  isChannel: variant.isChannel,
                  chatTextSize: preset,
                  messages: <ChatMessageView>[
                    ChatMessageView(
                      id: 'in',
                      text: variant.incoming,
                      isOutbound: false,
                      senderName: variant.isChannel ? 'anna' : null,
                      txtType: variant.incomingType,
                      time: time,
                    ),
                    ChatMessageView(
                      id: 'out',
                      text: variant.outgoing,
                      isOutbound: true,
                      status: MessageStatus.sent,
                      txtType: variant.outgoingType,
                      time: time.add(const Duration(seconds: 30)),
                    ),
                  ],
                ),
              ),
            );
            await tester.pump();

            final incoming = tester.widget<Text>(find.text(variant.incoming));
            expect(
              incoming.style!.fontSize,
              closeTo(expectedSize, 0.001),
              reason: '${variant.name} incoming body at ${preset.storageKey}',
            );
            expect(incoming.style!.color, MeshbasePalette.dark.textPrimary);
            expect(incoming.style!.height, base.height);
            final outgoing = tester.widget<Text>(find.text(variant.outgoing));
            expect(
              outgoing.style!.fontSize,
              closeTo(expectedSize, 0.001),
              reason: '${variant.name} outgoing body at ${preset.storageKey}',
            );
            expect(outgoing.style!.color, MeshbasePalette.dark.onOwnBubble);
            expect(outgoing.style!.height, base.height);
          }
        },
      );

      testWidgets(
        '${preset.storageKey} wraps by its scaled measurement and keeps '
        'bubble taps and long presses working',
        (tester) async {
          const longText =
              'The quick brown fox jumps over the lazy dog while the mesh '
              'keeps every message on this phone.';
          final time = _todayAt(12, 34);
          final retried = <String>[];
          await tester.pumpWidget(
            _app(
              ChatThreadPage(
                threadKey: 'contact:drifty',
                title: 'drifty',
                isChannel: false,
                chatTextSize: preset,
                onRetry: (ChatMessageView message) => retried.add(message.id),
                messages: <ChatMessageView>[
                  ChatMessageView(
                    id: 'in-long',
                    text: longText,
                    isOutbound: false,
                    time: time,
                  ),
                  ChatMessageView(
                    id: 'out-failed',
                    text: 'retry target',
                    isOutbound: true,
                    status: MessageStatus.failed,
                    time: time.add(const Duration(minutes: 1)),
                  ),
                ],
              ),
            ),
          );

          final body = find.text(longText);
          final paragraph = tester.renderObject<RenderParagraph>(body);
          final style = paragraph.text.style!;
          expect(style.fontSize, closeTo(15 * preset.scale, 0.001));

          final direction = Directionality.of(tester.element(body));
          final scaler = MediaQuery.textScalerOf(tester.element(body));
          final measured = TextPainter(
            text: TextSpan(text: longText, style: style),
            textDirection: direction,
            textScaler: scaler,
          )..layout(maxWidth: _bubbleTextWidth);
          addTearDown(measured.dispose);

          expect(measured.computeLineMetrics().length, greaterThan(1));
          expect(
            paragraph.size.height,
            closeTo(measured.height, 0.01),
            reason: 'wrapped height at ${preset.storageKey}',
          );
          expect(paragraph.didExceedMaxLines, isFalse);
          expect(paragraph.size.width, lessThanOrEqualTo(_bubbleTextWidth));

          await tester.tap(find.text('retry target'));
          expect(retried, <String>['out-failed']);

          await tester.longPress(body);
          await tester.pumpAndSettle();
          expect(find.text(Strings.copyAction), findsOneWidget);
          await tester.tapAt(const Offset(10, 10));
          await tester.pumpAndSettle();
        },
      );
    }

    testWidgets(
      'metadata keeps its size and moves below the text when the scaled body '
      'no longer leaves room for it',
      (tester) async {
        const text = '12345678901234567890123456';
        expect(text.length, 26);
        final time = _todayAt(12, 34);

        for (final preset in ChatTextSize.values) {
          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey<String>(preset.storageKey),
              theme: MeshbaseTheme.dark(),
              home: ChatThreadPage(
                threadKey: 'contact:drifty',
                title: 'drifty',
                isChannel: false,
                chatTextSize: preset,
                messages: <ChatMessageView>[
                  ChatMessageView(
                    id: 'in',
                    text: text,
                    isOutbound: false,
                    time: time,
                  ),
                ],
              ),
            ),
          );
          await tester.pump();
          expect(
            find.text('12:34'),
            findsNothing,
            reason:
                'per-bubble timestamps start hidden at ${preset.storageKey}',
          );
          await tester.tap(find.text(text));
          await tester.pump();

          final bodyRect = tester.getRect(find.text(text));
          final bodyParagraph = tester.renderObject<RenderParagraph>(
            find.text(text),
          );
          final timeFinder = find.text('12:34');
          final timeRect = tester.getRect(timeFinder);
          final meta = tester.widget<Text>(timeFinder);
          expect(meta.style!.fontSize, 11.5);
          expect(meta.style!.color, MeshbasePalette.dark.textSecondary);
          expect(bodyParagraph.didExceedMaxLines, isFalse);
          expect(
            bodyRect.height,
            closeTo(15 * preset.scale * 1.35, 0.5),
            reason: 'single-line height at ${preset.storageKey}',
          );

          if (preset == ChatTextSize.extraLarge) {
            expect(timeRect.top, greaterThanOrEqualTo(bodyRect.bottom));
          } else {
            expect(timeRect.left, greaterThanOrEqualTo(bodyRect.right));
            expect(timeRect.bottom, closeTo(bodyRect.bottom, 0.5));
          }
        }
      },
    );

    testWidgets(
      'timestamps, sender header, composer and app bar keep their sizing at '
      'every preset',
      (tester) async {
        final theme = MeshbaseTheme.dark();
        final time = _todayAt(12, 0);
        for (final preset in ChatTextSize.values) {
          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey<String>(preset.storageKey),
              theme: theme,
              home: ChatThreadPage(
                threadKey: 'channel:public',
                title: '# public',
                isChannel: true,
                subtitle: Strings.channelWarningShort,
                chatTextSize: preset,
                messages: <ChatMessageView>[
                  ChatMessageView(
                    id: 'in',
                    text: 'hello mesh',
                    isOutbound: false,
                    senderName: 'anna',
                    time: time,
                  ),
                  ChatMessageView(
                    id: 'out',
                    text: 'hi mesh',
                    isOutbound: true,
                    status: MessageStatus.sent,
                    time: time.add(const Duration(minutes: 1)),
                  ),
                ],
              ),
            ),
          );
          await tester.pump();
          expect(find.text('12:00'), findsNothing);
          expect(find.text('12:01'), findsNothing);

          final title = tester.widget<Text>(find.text('# public'));
          expect(
            title.style!.fontSize,
            theme.textTheme.titleMedium!.fontSize,
            reason: 'app bar at ${preset.storageKey}',
          );
          expect(
            tester
                .widget<Text>(find.text(Strings.channelWarningShort))
                .style!
                .fontSize,
            theme.textTheme.bodySmall!.fontSize,
            reason: 'lane subtitle at ${preset.storageKey}',
          );
          expect(
            tester.widget<Text>(find.text('anna')).style!.fontSize,
            theme.textTheme.labelLarge!.fontSize,
            reason: 'sender header at ${preset.storageKey}',
          );
          final shield = tester.widget<Icon>(
            find.byIcon(Icons.gpp_bad_outlined),
          );
          expect(shield.size, 15, reason: 'claimed-name shield');
          expect(shield.color, MeshbasePalette.dark.danger);
          expect(
            tester.widget<Text>(find.text('Today')).style!.fontSize,
            theme.textTheme.labelMedium!.fontSize,
            reason: 'day separator at ${preset.storageKey}',
          );
          final field = tester.widget<TextField>(find.byType(TextField));
          expect(field.style, isNull, reason: 'composer uses theme style');
          final editable = tester.widget<EditableText>(
            find.byType(EditableText),
          );
          expect(
            editable.style.fontSize,
            theme.textTheme.bodyLarge!.fontSize,
            reason: 'composer at ${preset.storageKey}',
          );
          expect(
            tester.widget<Icon>(find.byIcon(Icons.arrow_upward)).size,
            24,
            reason: 'send glyph at ${preset.storageKey}',
          );
          await tester.tap(find.text('hello mesh'));
          await tester.pump();
          expect(find.text('12:00'), findsOneWidget);
          expect(find.text('12:01'), findsNothing);
          final incomingTime = tester.widget<Text>(find.text('12:00')).style!;
          expect(incomingTime.fontSize, 11.5);
          expect(incomingTime.color, MeshbasePalette.dark.textSecondary);

          await tester.tap(find.text('hi mesh'));
          await tester.pump();
          expect(find.text('12:00'), findsNothing);
          expect(find.text('12:01'), findsOneWidget);
          final outgoingTime = tester.widget<Text>(find.text('12:01')).style!;
          expect(outgoingTime.fontSize, 11.5);
          expect(outgoingTime.color, MeshbasePalette.dark.onOwnBubbleMuted);
          // A channel frame carries no per-recipient ACK, so the old
          // `acknowledged` fixture on this channel bubble is impossible
          // firmware state. The bubble shows the plain sent check.
          expect(find.byIcon(Icons.done_all), findsNothing);
          final statusIcon = tester.widget<Icon>(find.byIcon(Icons.check));
          expect(statusIcon.size, 14);
          expect(statusIcon.color, MeshbasePalette.dark.onOwnBubbleMuted);
        }
      },
    );

    testWidgets(
      'an open thread follows a preference change through the model',
      (tester) async {
        final db = await databaseFactoryFfiNoIsolate.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: AppStore.schemaVersion,
            onCreate: (Database db, int version) => AppStore.createSchema(db),
          ),
        );
        final store = AppStore(db);
        final model = testModel();
        final controller = RadioController(model, store: store);
        await tester.pumpWidget(
          _app(
            ThreadRoute(
              model: model,
              threadKey: 'contact:mc-c',
              controller: controller,
            ),
          ),
        );
        await tester.pumpAndSettle();

        const message = 'hey, are you on the mesh?';
        expect(
          tester.widget<Text>(find.text(message)).style!.fontSize,
          closeTo(15, 0.001),
        );
        var notifications = 0;
        void onChange() => notifications++;
        model.addListener(onChange);

        await tester.runAsync(
          () => controller.setChatTextSize(ChatTextSize.extraLarge),
        );
        await tester.pump();

        expect(notifications, 1);
        expect(
          tester.widget<Text>(find.text(message)).style!.fontSize,
          closeTo(19.5, 0.001),
        );
        expect(await store.loadChatTextSize(), ChatTextSize.extraLarge);
        model.removeListener(onChange);
        await tester.pumpWidget(const SizedBox.shrink());
        await store.close();
      },
    );
  });
}
