import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/features/chats/channel_retention.dart';

void main() {
  testWidgets('small-screen automatic deletion needs explicit confirmation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    int? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showDialog<int>(
                  context: context,
                  builder: (_) => const ChannelRetentionDialog(initial: 0),
                );
              },
              child: const Text('Edit'),
            ),
          ),
        ),
      ),
    );
    for (final action in ['Cancel', 'Enable deletion']) {
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('30 days'));
      await tester.tap(find.text('30 days'));
      await tester.pumpAndSettle();
      expect(find.textContaining('permanently deleted'), findsOneWidget);
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      expect(result, action == 'Cancel' ? null : 30);
      expect(tester.takeException(), isNull);
    }
  });
}
