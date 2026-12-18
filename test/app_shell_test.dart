import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/app.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/strings.dart';

import 'fixtures.dart';
import 'map_helpers.dart';

void main() {
  group('application shell', () {
    testWidgets('starts on Chats with four destinations and live content', (
      tester,
    ) async {
      await tester.pumpWidget(MeshbaseApp(model: testModel()));

      expect(find.byType(NavigationDestination), findsNWidgets(4));
      expect(find.text('Public'), findsOneWidget);
      expect(find.text('MC C'), findsOneWidget);
    });

    testWidgets('each destination swaps the body', (tester) async {
      await tester.pumpWidget(MeshbaseApp(model: testModel()));

      await tester.tap(find.text(Strings.tabContacts));
      await tester.pumpAndSettle();
      expect(find.text('Anne'), findsOneWidget);

      await tester.tap(find.text(Strings.tabSettings));
      await tester.pumpAndSettle();
      expect(find.text(Strings.appTab), findsOneWidget);
      expect(find.text(Strings.meshCoreTab), findsOneWidget);
    });

    testWidgets('the map tab lazily loads the OSM base map', (tester) async {
      final tiles = FakeMapTileProvider();
      await tester.pumpWidget(MeshbaseApp(mapTileProvider: tiles));
      expect(tiles.requests, 0);

      await tester.tap(find.text(Strings.tabMap));
      await tester.pumpAndSettle();

      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.text(Strings.mapAttribution), findsOneWidget);
      expect(tiles.requests, greaterThan(0));
      expect(find.text(Strings.mapEmptyTitle), findsOneWidget);
    });

    testWidgets('the interface defaults to the original dark theme', (
      tester,
    ) async {
      await tester.pumpWidget(const MeshbaseApp());

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.themeMode, ThemeMode.dark);
      expect(app.darkTheme?.brightness, Brightness.dark);
      expect(
        Theme.of(tester.element(find.byType(Scaffold).first))
            .scaffoldBackgroundColor,
        MeshbasePalette.dark.ground,
      );
    });

    testWidgets('backgrounding and resuming updates the app-active state', (
      tester,
    ) async {
      final model = testModel();
      await tester.pumpWidget(MeshbaseApp(model: model));
      expect(model.appActive, isTrue);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(model.appActive, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(model.appActive, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(model.appActive, isTrue);
    });
  });
}
