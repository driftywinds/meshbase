import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/manual_help.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/mesh_insights.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/features/tools/insights_page.dart';

import 'fixtures.dart';

class _Store extends Fake implements AppStore {
  bool enabled = false;
  bool failSave = false;
  int parts = 0;
  int unconfirmed = 0;
  @override
  Future<void> setAckEstimates(bool value) async {
    if (failSave) throw StateError('write failed');
    enabled = value;
  }

  @override
  Future<MeshInsights> insights(DateTime now, {String? contactKey}) async =>
      MeshInsights(
        estimate: enabled
            ? AckEstimate(
                parts: parts,
                acks: parts == 0 ? 0 : 8,
                age: Duration.zero,
                span: const Duration(days: 2),
              )
            : null,
      )..unconfirmed = unconfirmed;
}

void main() {
  testWidgets('troubleshooting follows the live link and keeps retry manual', (
    tester,
  ) async {
    final store = _Store()..unconfirmed = 2;
    final model = AppModel(device: testModel().device);
    final radio = RadioController(model, store: store);
    radio.alertRules.battery = model.device!.batteryMv;
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: InsightsPage(radio: radio),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<ManualHelpButton>(find.byType(ManualHelpButton)).topic,
      ManualTopic.health,
    );
    expect(find.text('Review Outbox'), findsNothing);
    await tester.tap(find.text('Troubleshoot'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Check radio power'), findsOneWidget);
    expect(find.text('User manual'), findsOneWidget);
    expect(find.textContaining('alert threshold'), findsNothing);
    expect(find.textContaining('duplicate a message'), findsOneWidget);
    expect(find.text('Review Outbox'), findsOneWidget);
    expect(find.text('Open Signal info'), findsNothing);
    radio.model.setConnection(RadioConnection.connected);
    await tester.pumpAndSettle();
    expect(find.textContaining('Check the antenna'), findsOneWidget);
    expect(find.textContaining('alert threshold'), findsOneWidget);
    expect(find.text('Open Signal info'), findsOneWidget);
    expect(find.textContaining('Check radio power'), findsNothing);
    expect(radio.waiting, isEmpty);
  });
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
    expect(find.text('Phone disconnected from radio'), findsOneWidget);
    radio.model.setConnection(RadioConnection.connected);
    await tester.pump();
    expect(find.text('Phone connected to radio'), findsOneWidget);
    expect(find.textContaining('No radio reply'), findsOneWidget);
    expect(find.textContaining('the mesh may still be active'), findsOneWidget);
    radio.model.setConnection(RadioConnection.disconnected);
    await tester.pump();
    expect(find.text('Disconnected'), findsOneWidget);
    expect(find.textContaining('Delivery predictions'), findsNothing);
    expect(find.textContaining('a quiet history'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'contact estimates need opt-in, explain samples, refresh and turn off',
    (tester) async {
      final store = _Store();
      tester.view.physicalSize = const Size(320, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: InsightsPage(
            radio: RadioController(AppModel(), store: store),
            contact: const ContactView(
              id: 'a',
              name: 'Test',
              type: ContactType.chat,
              publicKeyHex: 'a',
            ),
          ),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.pumpAndSettle();
      final toggle = find.text('Delivery predictions · Experimental');
      expect(find.text('Mesh health'), findsNothing);
      expect(toggle, findsOneWidget);
      expect(find.text('How the estimate works'), findsNothing);
      store.failSave = true;
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('save the prediction setting'),
        findsOneWidget,
      );
      expect(store.enabled, isFalse);
      store.failSave = false;
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(store.enabled, isTrue);
      expect(find.text('Not enough recent history'), findsOneWidget);
      expect(find.textContaining('Needs 10 parts'), findsOneWidget);
      store.parts = 10;
      await tester.tap(find.byTooltip('Refresh').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('75% estimated ACK'), findsOneWidget);
      expect(find.textContaining('8 of 10 eligible parts'), findsOneWidget);
      await tester.tap(find.text('How the estimate works'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('small samples pull toward 50%'),
        findsOneWidget,
      );
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(store.enabled, isFalse);
      expect(find.textContaining('75% estimated ACK'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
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
