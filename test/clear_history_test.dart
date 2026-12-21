import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/settings/settings_page.dart';

import 'fixtures.dart';

Future<void> _openClear(WidgetTester tester, AppModel model) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: MeshbaseTheme.dark(),
      home: SettingsPage(model: model, controller: RadioController(model)),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(strings.appTab));
  await tester.pumpAndSettle();
  await tester.ensureVisible(
    find.byKey(const ValueKey<String>('clear-history-setting')),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'App settings clear history confirms, cancels and preserves data',
    (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final model = testModel();
      model.setMuted('channel:public', true);
      await _openClear(tester, model);
      expect(find.text(strings.clearHistoryLabel), findsWidgets);

      await tester.tap(
        find.byKey(const ValueKey<String>('clear-history-setting')),
      );
      await tester.pumpAndSettle();
      expect(find.text(strings.clearHistoryConfirmTitle), findsOneWidget);
      await tester.tap(find.text(strings.cancelAction));
      await tester.pumpAndSettle();
      expect(model.threadKeys, isNotEmpty);

      await tester.tap(
        find.byKey(const ValueKey<String>('clear-history-setting')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('clear-history-confirm')),
      );
      await tester.pumpAndSettle();
      expect(model.threadKeys, isEmpty);
      expect(model.unreadFor('channel:public'), 0);
      expect(model.contacts, isNotEmpty);
      expect(model.channels, isNotEmpty);
      expect(model.mutedThreads, isNotEmpty);
      expect(find.text(strings.clearHistoryDone), findsOneWidget);
      expect(
        tester
            .widget<ListTile>(
              find.byKey(const ValueKey<String>('clear-history-setting')),
            )
            .enabled,
        isTrue,
      );
    },
  );

  testWidgets('a failed clear keeps history and reports the failure', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final model = testModel();
    final controller = _FailingClearController(model);
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: SettingsPage(model: model, controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.appTab));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('clear-history-setting')),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('clear-history-setting')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('clear-history-confirm')),
    );
    await tester.pumpAndSettle();
    expect(find.text(strings.clearHistoryFailed), findsOneWidget);
    expect(model.threadKeys, isNotEmpty);
    expect(find.text(strings.clearHistoryDone), findsNothing);
  });
}

class _FailingClearController extends RadioController {
  _FailingClearController(super.model);

  @override
  Future<void> clearAllHistory() async {
    throw StateError('disk full');
  }
}
