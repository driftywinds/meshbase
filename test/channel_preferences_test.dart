import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/channel_notifications.dart';
import 'package:meshbase/core/message_filters.dart';
import 'package:meshbase/features/chats/channel_preferences.dart';

import 'fixtures.dart';

class _OfflineStore extends Fake implements AppStore {
  @override
  Future<MessageFilters> loadFilters() async => MessageFilters();
  @override
  Future<List<HiddenMessage>> hiddenMessages() async => [];
  @override
  Future<int> channelRetention(ChatChannelView channel) async => 30;
}

void main() {
  testWidgets(
    'manage alerts, retention and filters offline without fetching a channel key',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final model = testModel();
      final channel = model.channelById('ops')!;
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: ChannelPreferences(
            model: model,
            store: _OfflineStore(),
            channel: channel,
            setMode: (value) async =>
                model.setNotificationMode(channel.key, value),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mentions only'));
      await tester.pumpAndSettle();
      expect(
        model.notificationModeFor(channel.key),
        ChannelNotificationMode.mentionsOnly,
      );
      await tester.scrollUntilVisible(find.text('Message filters'), 160);
      await tester.pumpAndSettle();
      expect(find.text('30 days'), findsOneWidget);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Message filters'));
      await tester.pumpAndSettle();
      expect(find.text('Hidden messages'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      model.putChannel(
        ChatChannelView(id: 'ops', name: 'Renamed', hash: channel.hash),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('channel has changed'), findsOneWidget);
      model.putChannel(const ChatChannelView(id: 'ops', name: 'Ops', hash: 5));
      await tester.pumpAndSettle();
      expect(find.textContaining('channel has changed'), findsOneWidget);
      expect(find.text('Message filters'), findsNothing);
    },
  );
}
