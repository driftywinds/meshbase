import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/mesh_alert_dialog.dart';

void main() {
  testWidgets('moving the actions preserves keyboard focus and unsaved input', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.light(),
        home: const Scaffold(
          body: MeshAlertDialog(
            title: Text('Edit'),
            content: TextField(),
            actions: [
              TextButton(onPressed: null, child: Text('Cancel')),
              FilledButton(onPressed: null, child: Text('Save')),
            ],
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Unfinished note');
    for (final inset in [420.0, 0.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: inset);
      await tester.pumpAndSettle();
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.controller.text, 'Unfinished note');
      expect(field.focusNode.hasFocus, isTrue);
      expect(tester.takeException(), isNull);
    }
  });

  for (final keyboard in [0.0, 420.0]) {
    testWidgets(
      'stacked actions keep their gap with keyboard inset $keyboard',
      (tester) async {
        tester.view.physicalSize = const Size(320, 680);
        tester.view.devicePixelRatio = 1;
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
        addTearDown(tester.view.reset);
        var saved = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: MeshbaseTheme.dark(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: Scaffold(
              body: MeshAlertDialog(
                title: const Text('Save changes'),
                content: const Text('Review your settings before continuing.'),
                actions: [
                  OutlinedButton(
                    onPressed: () {},
                    child: const Text('Keep editing'),
                  ),
                  FilledButton(
                    onPressed: () {
                      saved = true;
                    },
                    child: const Text('Save changes locally'),
                  ),
                ],
              ),
            ),
          ),
        );
        final first = find.byType(OutlinedButton);
        final last = find.byType(FilledButton);
        expect(
          tester.getRect(last).top - tester.getRect(first).bottom,
          greaterThanOrEqualTo(12),
        );
        await tester.ensureVisible(last);
        await tester.pumpAndSettle();
        expect(tester.getRect(last).bottom, lessThanOrEqualTo(680 - keyboard));
        await tester.tap(last);
        expect(saved, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
