import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/app/app.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/strings.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  testWidgets('first run shows onboarding and can be skipped', (tester) async {
    // The no-isolate factory keeps SQLite in the test's own event loop, so
    // the app's boot future can complete under FakeAsync.
    final db = await databaseFactoryFfiNoIsolate.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (Database db, int version) => AppStore.createSchema(db),
      ),
    );
    final store = AppStore(db);

    await tester.pumpWidget(MeshbaseApp(store: store));
    // The store runs on SQLite's real worker; give it real time to boot.
    for (
      var i = 0;
      i < 40 && find.text(Strings.connectRadio).evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(find.text(Strings.connectRadio), findsOneWidget);
    expect(find.text(Strings.scanForRadios), findsOneWidget);
    expect(find.text(Strings.skipOnboarding), findsOneWidget);

    await tester.tap(find.text(Strings.skipOnboarding));
    await tester.pumpAndSettle();

    expect(find.text(Strings.tabChats), findsWidgets);
    expect(find.text(Strings.chatsEmptyTitle), findsOneWidget);
  });
}
