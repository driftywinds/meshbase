import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/app.dart';
import 'package:meshbase/core/app_model.dart';

import 'fixtures.dart';

void main() {
  testWidgets(
    'Back at root asks only while connected and OK disconnects and exits once',
    (tester) async {
      final model = testModel();
      var exits = 0;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemNavigator.pop') exits++;
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(MeshbaseApp(model: model));
      await tester.pumpAndSettle();
      Future<void> back() async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      final nav = Navigator.of(tester.element(find.byType(NavigationBar)));
      nav.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Inner')),
        ),
      );
      await tester.pumpAndSettle();
      await back();
      expect(find.text('Exit Meshbase?'), findsNothing);
      await back();
      expect(
        find.textContaining('stop the connection service'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await back();
      await back();
      expect(find.text('Exit Meshbase?'), findsNothing);
      expect(exits, 0);
      expect(model.connection, RadioConnection.connected);
      await back();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(exits, 1);
      expect(model.connection, RadioConnection.disconnected);
    },
  );
  testWidgets('a remembered radio or reconnect attempt never prompts', (
    tester,
  ) async {
    final model = testModel();
    for (final state in [
      RadioConnection.disconnected,
      RadioConnection.connecting,
    ]) {
      model.setConnection(state);
      await tester.pumpWidget(MeshbaseApp(model: model));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Exit Meshbase?'), findsNothing);
    }
  });
}
