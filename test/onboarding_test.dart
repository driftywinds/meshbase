import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/app.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/onboarding.dart';
import 'package:meshbase/core/strings.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

Future<AppStore> _openStore() async {
  // The no-isolate factory keeps SQLite in the test's own event loop, so
  // the app's boot future can complete under FakeAsync.
  final db = await databaseFactoryFfiNoIsolate.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: AppStore.schemaVersion,
      onCreate: (Database db, int version) => AppStore.createSchema(db),
    ),
  );
  return AppStore(db);
}

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 40 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  sqfliteFfiInit();

  testWidgets('first run shows onboarding and Skip persists without a radio', (
    tester,
  ) async {
    final store = await _openStore();

    await tester.pumpWidget(MeshbaseApp(store: store));
    await _waitFor(tester, find.text(strings.connectRadio));

    expect(find.text(strings.connectRadio), findsOneWidget);
    expect(find.text(strings.scanForRadios), findsOneWidget);
    expect(find.text(strings.skipOnboarding), findsOneWidget);

    await tester.tap(find.text(strings.skipOnboarding));
    await tester.pumpAndSettle();

    expect(find.text(strings.tabChats), findsWidgets);
    expect(find.text(strings.chatsEmptyTitle), findsOneWidget);
    final saved = await store.loadOnboarding();
    expect(saved!.skipped, isTrue);
    expect(saved.isDone, isTrue);
  });

  testWidgets('a persisted skip keeps the flow closed on the next launch', (
    tester,
  ) async {
    final store = await _openStore();
    await store.saveOnboarding(const OnboardingState(skipped: true));

    await tester.pumpWidget(MeshbaseApp(store: store));
    await _waitFor(tester, find.text(strings.chatsEmptyTitle));

    expect(find.text(strings.chatsEmptyTitle), findsOneWidget);
    expect(find.text(strings.onboardingTitle), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('saved progress is shown even when a radio is already saved', (
    tester,
  ) async {
    final store = await _openStore();
    await store.saveDevice(testModel().device!);
    await store.saveOnboarding(
      const OnboardingState(stage: OnboardingStage.radio),
    );

    await tester.pumpWidget(MeshbaseApp(store: store));
    await _waitFor(tester, find.text(strings.connectRadio));

    // The radio is saved (restore loaded it), but onboarding is only driven by
    // the persisted step: it must not jump to the main tabs after a save.
    expect(find.text(strings.connectRadio), findsOneWidget);
    expect(find.text(strings.onboardingTitle), findsNothing);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('a completed onboarding state opens the main tabs', (
    tester,
  ) async {
    final store = await _openStore();
    await store.saveOnboarding(OnboardingState.completedState);

    await tester.pumpWidget(MeshbaseApp(store: store));
    await _waitFor(tester, find.text(strings.chatsEmptyTitle));

    expect(find.text(strings.chatsEmptyTitle), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(
      Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
      Brightness.dark,
    );
  });
}
