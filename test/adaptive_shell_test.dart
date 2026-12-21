import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/shell/home_shell.dart';
import 'package:meshbase/app/shell/usable_screen.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/strings.dart';

import 'fixtures.dart';

void main() {
  testWidgets(
    'narrow high-scale layout keeps all four named targets reachable',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 820);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.7),
                disableAnimations: true,
              ),
              child: HomeShell(model: testModel()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final nav = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(nav.labelBehavior, NavigationDestinationLabelBehavior.alwaysHide);
      expect(nav.animationDuration, Duration.zero);
      for (final label in [
        Strings.tabMap,
        Strings.tabContacts,
        Strings.tabChats,
        Strings.tabSettings,
      ]) {
        final target = find.byWidgetPredicate(
          (widget) =>
              widget is NavigationDestination && widget.tooltip == label,
        );
        expect(target.hitTestable(), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp(label)), findsWidgets);
      }
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'foldable chooses the larger pane for routes and their media size',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(920, 700);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, nav) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              displayFeatures: const [
                ui.DisplayFeature(
                  bounds: Rect.fromLTWH(380, 0, 20, 700),
                  type: ui.DisplayFeatureType.hinge,
                  state: ui.DisplayFeatureState.unknown,
                ),
              ],
            ),
            child: Builder(builder: (context) => usableScreen(context, nav)),
          ),
          home: HomeShell(model: testModel()),
        ),
      );
      final home = find.byType(HomeShell);
      expect(tester.getRect(home), const Rect.fromLTWH(400, 0, 520, 700));
      expect(MediaQuery.sizeOf(tester.element(home)), const Size(520, 700));
      expect(find.byType(NavigationBar), findsOneWidget);
    },
  );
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
