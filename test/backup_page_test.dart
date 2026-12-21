import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/backup_store.dart';
import 'package:meshbase/features/settings/backup_page.dart';

class _Backups extends Fake implements BackupStore {}

void main() {
  for (final scale in [1.0, 1.5]) {
    testWidgets('backup actions keep a 12dp gap at 360dp and scale $scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 792);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(360, 792),
              textScaler: TextScaler.linear(scale),
            ),
            child: BackupPage(owner: 'ab' * 32, backups: _Backups()),
          ),
        ),
      );
      final save = find.widgetWithText(FilledButton, 'Create encrypted backup');
      final restore = find.widgetWithText(OutlinedButton, 'Restore from file');
      await tester.scrollUntilVisible(
        restore,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      final first = tester.getRect(save);
      final second = tester.getRect(restore);
      expect(second.top - first.bottom, closeTo(12, 0.01));
      expect(first.width, second.width);
      expect(first.left, second.left);
      expect(first.height, greaterThanOrEqualTo(48));
      expect(second.height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'cancel passphrase leaves sections untouched and no selection disables export',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.light(),
          home: BackupPage(owner: 'ab' * 32, backups: _Backups()),
        ),
      );
      final save = find.text('Create encrypted backup');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Backup passphrase'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      for (final section in BackupSection.values) {
        final label = find.text(section.label);
        await tester.ensureVisible(label);
        await tester.tap(label);
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Backup passphrase'), findsNothing);
    },
  );
}
