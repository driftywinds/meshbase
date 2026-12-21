import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/backup_store.dart';
import 'package:meshbase/features/settings/backup_page.dart';

class _Backups extends Fake implements BackupStore {}

void main() {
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
