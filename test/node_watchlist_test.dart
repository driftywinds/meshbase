import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/heard_node.dart';
import 'package:meshbase/core/node_watchlist.dart';
import 'package:meshbase/core/notifications/alert_rules.dart';
import 'package:meshbase/features/contacts/watchlist_page.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

class _Watches extends Fake implements NodeWatchlist {
  final entries = <String, bool>{};
  bool fail = true;
  @override
  Future<Map<String, bool>> list(String radio) async {
    if (fail) throw StateError('read');
    return Map.of(entries);
  }

  @override
  Future<void> set(String radio, String key, {required bool? alerts}) async {
    if (alerts == null) {
      entries.remove(key);
    } else {
      entries[key] = alerts;
    }
  }
}

void main() {
  sqfliteFfiInit();
  final a = 'aa' * 32, b = 'bb' * 32, c = '${'bb' * 31}cc';
  Future<AppStore> open() async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppStore.schemaVersion,
        onCreate: (db, _) => AppStore.createSchema(db),
      ),
    );
    final store = AppStore(db);
    addTearDown(store.close);
    return store;
  }

  test(
    'scoped membership rejects self and prefixes and separates colliding nodes',
    () async {
      final list = (await open()).watchlist;
      await expectLater(list.set(a, a, alerts: false), throwsFormatException);
      await expectLater(
        list.set(a, b.substring(0, 12), alerts: true),
        throwsFormatException,
      );
      await list.set(a, b.toUpperCase(), alerts: false);
      await list.set(a, c, alerts: true);
      expect(await list.list(a.toUpperCase()), {b: false, c: true});
      expect(await list.list(c), isEmpty);
      expect(
        await list.claim(a, b, DateTime.now(), AlertRules()),
        WatchDecision.normal,
      );
      await list.set(a, b, alerts: null);
      expect(await list.list(a), {c: true});
      expect(NodeWatchlist.notificationId(a), isNot(contains(a)));
      expect(
        NodeWatchlist.notificationId(a),
        isNot(NodeWatchlist.notificationId(c)),
      );
    },
  );
  test('quiet hours and persistent per-node alert cooldown serialize duplicate adverts', () async {
    final list = (await open()).watchlist;
    await list.set(a, b, alerts: true);
    final rules = AlertRules()..enabled.add('quiet');
    final now = DateTime(2026, 3, 2, 7);
    expect(
      await list.claim(a, b, now.subtract(const Duration(minutes: 1)), rules),
      WatchDecision.suppress,
    );
    expect(
      await Future.wait([
        list.claim(a, b, now, rules),
        list.claim(a, b, now, rules),
      ]),
      unorderedEquals([WatchDecision.notify, WatchDecision.suppress]),
    );
    final reopened = NodeWatchlist(list.db);
    expect(
      await reopened.claim(a, b, now.add(const Duration(minutes: 4)), rules),
      WatchDecision.suppress,
    );
    expect(
      await reopened.claim(a, b, now.add(const Duration(minutes: 5)), rules),
      WatchDecision.notify,
    );
    rules.cooldown = 15;
    expect(
      await list.claim(a, b, now.add(const Duration(minutes: 11)), rules),
      WatchDecision.suppress,
    );
    expect(await list.claim(a, c, now, rules), WatchDecision.normal);
  });
  test('clearing Heard resets alert times for only that radio and archives reset all live times', () async {
    final store = await open();
    final list = store.watchlist;
    final now = DateTime(2026, 3, 2, 7);
    final rules = AlertRules();
    await list.set(a, b, alerts: true);
    await list.set(a, c, alerts: false);
    await list.set(c, b, alerts: true);
    await list.claim(a, b, now, rules);
    await list.claim(c, b, now, rules);
    await store.clearHeardNodes(a.toUpperCase());
    expect(await list.list(a), {b: true, c: false});
    expect(await list.claim(a, b, now, rules), WatchDecision.notify);
    expect(await list.claim(c, b, now, rules), WatchDecision.suppress);
    await store.archiveRadioData(a);
    expect(await list.list(a), {b: true, c: false});
    expect(await list.claim(a, b, now, rules), WatchDecision.notify);
    expect(await list.claim(c, b, now, rules), WatchDecision.notify);
  });

  testWidgets(
    'uncovering an older watchlist refreshes removed nodes before editing',
    (tester) async {
      final model = testModel();
      final radio = model.device!.publicKeyHex;
      final list = _Watches()..fail = false;
      list.entries[model.contacts.first.publicKeyHex] = true;
      Widget page() =>
          WatchlistPage(model: model, watchlist: list, radio: radio);
      await tester.pumpWidget(MaterialApp(home: page()));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Disable advert alerts'), findsOneWidget);
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      nav.push(MaterialPageRoute<void>(builder: (_) => page()));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Remove from watchlist'));
      await tester.pumpAndSettle();
      nav.pop();
      await tester.pumpAndSettle();
      expect(find.byTooltip('Disable advert alerts'), findsNothing);
      expect(find.text('Watching · 0'), findsOneWidget);
      expect(list.entries, isEmpty);
    },
  );
  testWidgets(
    'watch saved and unsaved nodes and display only observed push times',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final model = testModel();
      final radio = model.device!.publicKeyHex;
      final node = HeardNode(
        radioId: radio,
        publicKeyHex: b,
        name: 'Unsaved',
        firstObservedAt: 500,
        lastObservedAt: 500,
        advertTimestamp: 800,
      );
      model.putHeardNode(node);
      final list = _Watches();
      await tester.pumpWidget(
        MaterialApp(
          home: WatchlistPage(model: model, watchlist: list, radio: radio),
        ),
      );
      await tester.pumpAndSettle();
      list.fail = false;
      await tester.tap(find.textContaining('Retry'));
      await tester.pumpAndSettle();
      Future<void> search(String value) async {
        await tester.enterText(find.byType(TextField), value);
        await tester.pumpAndSettle();
      }

      Future<void> tap(String label) async {
        final button = find.byTooltip(label);
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      await search('Unsaved');
      expect(find.textContaining('No advert recorded'), findsOneWidget);
      await tap('Watch node');
      expect(list.entries[b], false);
      await tap('Enable advert alerts');
      expect(list.entries[b], true);
      model.putHeardNode(node.copyWith(appObserved: true));
      await tester.pump();
      expect(find.textContaining('Advert received'), findsOneWidget);
      await search('MC C');
      await tap('Watch node');
      expect(list.entries[model.contacts.first.publicKeyHex], false);
      await tap('Remove from watchlist');
      expect(list.entries, {b: true});
    },
  );
}
