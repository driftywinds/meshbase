import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/mesh_insights.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/features/tools/insights_page.dart';

class _Store extends Fake implements AppStore {
  @override
  Future<MeshInsights> insights(DateTime now, {String? contactKey}) async =>
      MeshInsights();
}

void main() {
  testWidgets('offline insights distinguish quiet history from disconnection', (
    tester,
  ) async {
    final store = _Store();
    final radio = RadioController(AppModel(), store: store);
    tester.view.physicalSize = const Size(320, 1350);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: InsightsPage(radio: radio),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No direct sends'), findsOneWidget);
    expect(find.text('Disconnected'), findsOneWidget);
    expect(find.textContaining('A quiet history'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('missing store has a separate error state', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.light(),
        home: InsightsPage(radio: RadioController(AppModel())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t load local history'), findsOneWidget);
  });
}
