import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/settings/channels_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'menu_helpers.dart' show mockSecureDisplay;
import 'radio_controller_test.dart'
    show channelInfoFrame, deviceInfoFrame, scriptedTransport;

void main() {
  testWidgets('edit a channel name and key and add a new channel', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final model = AppModel();
    final controller = RadioController(model);
    final transport = scriptedTransport();
    final base = transport.onSend!;
    String lastName = 'Public';
    int lastIndex = 0;
    List<int> lastSecret = List<int>.filled(16, 0x11);
    transport.onSend = (Uint8List frame) {
      if (frame[0] == Command.setChannel) {
        lastIndex = frame[1];
        lastName = utf8.decode(
          frame.sublist(2, 34).takeWhile((int b) => b != 0).toList(),
        );
        lastSecret = frame.sublist(34, 50);
        transport.emit(<int>[0x00]);
      } else if (frame[0] == Command.getChannel) {
        final index = frame[1];
        final name = index == 0
            ? lastName
            : index == 1 && lastIndex == 1
            ? lastName
            : '';
        transport.emit(channelInfoFrame(index, name, lastSecret));
      } else if (frame[0] == Command.deviceQuery) {
        transport.emit(deviceInfoFrame(maxContactsRaw: 50, maxChannels: 8));
      } else {
        base(frame);
      }
    };
    await controller.attach(transport);

    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ChannelsPage(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Public'), findsOneWidget);

    // Edit channel 0's name; the editor starts with the key hidden and does
    // not pre-fill the secret. Screen-lock confirmation is required.
    final firstSecure = mockSecureDisplay();
    await tester.tap(find.text('Public'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('11' * 16), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('channel-key-field')),
      findsNothing,
    );
    expect(find.text(strings.channelKeyStoredHint), findsOneWidget);
    expect(find.text(strings.replaceChannelKeyAction), findsOneWidget);
    expect(firstSecure.map((MethodCall c) => c.method), <String>[
      'authenticate',
      'protect',
    ]);
    await tester.enterText(find.byType(TextField).first, 'Ops');
    await tester.tap(find.text(strings.saveAction));
    await tester.pumpAndSettle();

    expect(lastName, 'Ops');
    expect(find.text('Ops'), findsOneWidget);
    expect(find.text('11' * 16), findsNothing);
    expect(firstSecure.last.method, 'unprotect');

    // UTF-8 name bytes are counted, not UTF-16 code units: 17 emoji are
    // 34 UTF-8 bytes (17 code units) and are refused before any frame is
    // sent; 16 emoji = 32 bytes stays at the CMD_SET_CHANNEL field limit.
    final nameBefore = transport.sent
        .where((Uint8List frame) => frame[0] == Command.setChannel)
        .length;
    final secondSecure = mockSecureDisplay();
    await tester.tap(find.text('Ops'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '😀' * 17);
    await tester.pump();
    await tester.tap(find.text(strings.saveAction));
    await tester.pump();
    expect(find.text(strings.invalidChannelName), findsOneWidget);
    expect(
      transport.sent
          .where((Uint8List frame) => frame[0] == Command.setChannel)
          .length,
      nameBefore,
    );
    await tester.tap(find.text(strings.cancelAction));
    await tester.pumpAndSettle();
    expect(secondSecure.last.method, 'unprotect');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Add a new channel on the next free slot. No stored key exists, so no
    // screen-lock confirmation is needed; the typed key is obscured.
    await tester.tap(find.byTooltip(strings.addChannelAction));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Field');
    await tester.tap(find.text(strings.generateKeyAction));
    await tester.tap(find.text(strings.saveAction));
    await tester.pumpAndSettle();

    expect(lastIndex, 1);
    expect(lastName, 'Field');
    expect(lastSecret.any((int b) => b != 0), isTrue);
    expect(find.text('Field'), findsOneWidget);

    // A hashtag channel derives its key from the name.
    mockSecureDisplay();
    await tester.tap(find.text('Field'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '#test');
    await tester.tap(find.text(strings.hashtagKeyAction));
    await tester.pumpAndSettle();
    final derived = tester
        .widget<TextField>(find.byType(TextField).at(1))
        .controller!
        .text;
    expect(
      hashtagChannelKey('#test')
          .map((int b) => b.toRadixString(16).padLeft(2, '0'))
          .join(),
      derived,
    );
    await tester.tap(find.text(strings.saveAction));
    await tester.pumpAndSettle();
    expect(lastName, '#test');
    expect(lastSecret, hashtagChannelKey('#test'));

    // Removing clears the radio slot with an empty name and zero key.
    await tester.tap(find.byTooltip(strings.removeChannelAction).last);
    await tester.pumpAndSettle();
    expect(find.text(strings.removeChannelConfirmTitle), findsOneWidget);
    await tester.tap(
      find.widgetWithText(TextButton, strings.removeChannelAction),
    );
    await tester.pumpAndSettle();
    expect(lastName, '');
    expect(lastSecret, List<int>.filled(16, 0));
    expect(find.text('#test'), findsNothing);
  });

  testWidgets(
    'channel key editor starts blank, is obscured and requires the lock flow',
    (tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final model = AppModel();
      final controller = RadioController(model);
      final transport = scriptedTransport();
      final base = transport.onSend!;
      var secret = List<int>.filled(16, 0x11);
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.setChannel) {
          secret = frame.sublist(34, 50);
          transport.emit(<int>[0x00]);
        } else if (frame[0] == Command.getChannel) {
          transport.emit(channelInfoFrame(frame[1], 'Public', secret));
        } else if (frame[0] == Command.deviceQuery) {
          transport.emit(deviceInfoFrame(maxContactsRaw: 50, maxChannels: 8));
        } else {
          base(frame);
        }
      };
      await controller.attach(transport);
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: ChannelsPage(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      // A failed screen-lock check never opens the editor or shows the key.
      final denied = mockSecureDisplay(authenticated: false);
      await tester.tap(find.text('Public').first);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('11' * 16), findsNothing);
      expect(find.text(strings.screenLockFailed), findsOneWidget);
      expect(denied.map((MethodCall c) => c.method), <String>['authenticate']);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Allowed: the dialog opens with the key hidden and no clear text in
      // either the field or the widget tree. The typed replacement field is
      // obscured and excluded from suggestions, autocorrect and autofill.
      final secure = mockSecureDisplay();
      await tester.tap(find.text('Public').first);
      await tester.pumpAndSettle();
      expect(secure.map((MethodCall c) => c.method), <String>[
        'authenticate',
        'protect',
      ]);
      expect(find.text('11' * 16), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('channel-key-field')),
        findsNothing,
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('channel-key-replace')),
      );
      await tester.pumpAndSettle();
      final fieldFinder = find.byKey(
        const ValueKey<String>('channel-key-field'),
      );
      expect(
        tester.getTopLeft(fieldFinder).dy -
            tester
                .getBottomLeft(
                  find.byKey(const ValueKey<String>('channel-name-field')),
                )
                .dy,
        greaterThanOrEqualTo(16),
      );
      expect(
        tester
                .getTopLeft(
                  find.widgetWithText(TextButton, strings.generateKeyAction),
                )
                .dy -
            tester.getBottomLeft(fieldFinder).dy,
        greaterThanOrEqualTo(12),
      );
      final field = tester.widget<TextField>(fieldFinder);
      expect(field.controller!.text, isEmpty);
      expect(field.obscureText, isTrue);
      expect(field.enableSuggestions, isFalse);
      expect(field.autocorrect, isFalse);
      expect(field.enableIMEPersonalizedLearning, isFalse);
      expect(field.autofillHints, isEmpty);
      await tester.enterText(fieldFinder, '22' * 16);
      await tester.tap(find.text(strings.saveAction));
      await tester.pumpAndSettle();
      expect(secret, List<int>.filled(16, 0x22));
      expect(secure.last.method, 'unprotect');
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Stored key stays viewable only after another screen-lock check:
      // protected, then the key is shown read-only and protection released.
      final reveal = mockSecureDisplay();
      await tester.tap(find.text('Public').first);
      await tester.pumpAndSettle();
      expect(reveal.map((MethodCall c) => c.method), <String>[
        'authenticate',
        'protect',
      ]);
      await tester.tap(
        find.byKey(const ValueKey<String>('channel-key-reveal')),
      );
      await tester.pumpAndSettle();
      expect(reveal.map((MethodCall c) => c.method), <String>[
        'authenticate',
        'protect',
        'authenticate',
      ]);
      expect(find.text('22222222 22222222 22222222 22222222'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('channel-key-field')),
        findsNothing,
      );
      await tester.tap(find.text(strings.cancelAction));
      await tester.pumpAndSettle();
      expect(reveal.last.method, 'unprotect');
      expect(find.text('22222222 22222222 22222222 22222222'), findsNothing);
      expect(secret, List<int>.filled(16, 0x22));
    },
  );
}
