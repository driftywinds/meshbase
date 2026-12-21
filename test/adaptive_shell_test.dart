import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/shell/home_shell.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/strings.dart';

import 'fixtures.dart';

void main() {
  testWidgets(
    'tablet rail switches to bottom bar and keeps active destination',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1100, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.light(),
          home: HomeShell(model: testModel()),
        ),
      );
      final rail = find.byType(NavigationRail);
      expect(rail, findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      await tester.tap(
        find.descendant(of: rail, matching: find.text(Strings.tabContacts)),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<NavigationRail>(rail).selectedIndex, 1);
      tester.view.physicalSize = const Size(390, 840);
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        1,
      );
      tester.view.physicalSize = const Size(760, 360);
      await tester.pumpAndSettle();
      expect(tester.widget<NavigationRail>(rail).selectedIndex, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
