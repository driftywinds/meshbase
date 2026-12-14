import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/app.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/strings.dart';

void main() {
  group('application shell', () {
    testWidgets('starts on Chats with all four destinations present', (
      tester,
    ) async {
      await tester.pumpWidget(const MeshbaseApp());

      expect(find.byType(NavigationDestination), findsNWidgets(4));
      expect(find.text(Strings.chatsEmptyTitle), findsOneWidget);
    });

    testWidgets('each destination swaps the body', (tester) async {
      await tester.pumpWidget(const MeshbaseApp());

      await tester.tap(find.text(Strings.tabContacts));
      await tester.pumpAndSettle();
      expect(find.text(Strings.contactsEmptyTitle), findsOneWidget);

      await tester.tap(find.text(Strings.tabSettings));
      await tester.pumpAndSettle();
      expect(find.text(Strings.settingsEmptyTitle), findsOneWidget);
    });

    testWidgets('the map is an honest placeholder in v1.0', (tester) async {
      await tester.pumpWidget(const MeshbaseApp());

      await tester.tap(find.text(Strings.tabMap));
      await tester.pumpAndSettle();

      expect(find.text(Strings.mapPlaceholderTitle), findsOneWidget);
      expect(find.text(Strings.mapPlaceholderBody), findsOneWidget);
    });

    testWidgets('the interface is dark only, per ADR-0002', (tester) async {
      await tester.pumpWidget(const MeshbaseApp());

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.themeMode, ThemeMode.dark);
      expect(app.theme?.brightness, Brightness.dark);
      expect(app.scaffoldMessengerKey, isNull);
      expect(
        Theme.of(tester.element(find.byType(Scaffold).first))
            .scaffoldBackgroundColor,
        MeshbaseColors.ground,
      );
    });
  });
}
