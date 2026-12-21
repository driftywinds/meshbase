import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/contacts/telemetry_history_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

class _History implements AppStore {
  final rows = <TelemetrySample>[];
  bool fail = false;
  @override
  Future<List<TelemetrySample>> loadTelemetry(String radio, String node) async {
    if (fail) throw StateError('offline');
    return rows;
  }

  @override
  Future<void> clearTelemetry(String radio, String node) async {
    expect([radio, node], ['r', 'n']);
    rows.clear();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'history plots scalar readings separately and confirms clearing $brightness',
      (tester) async {
        final history = _History();
        // Derived from the temperature/voltage LPP fixture.
        for (var i = 1; i >= 0; i--) {
          history.rows.add((
            time: DateTime(2026, 12, 20, 12, i),
            entries: parseCayenneLpp(
              Uint8List.fromList([1, 103, 0x02, 0x26, 3, 116, 0x0c, 0x0e]),
            ),
          ));
        }
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: brightness == Brightness.dark
                ? MeshbaseTheme.dark()
                : MeshbaseTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: TelemetryHistoryPage(
              store: history,
              radio: 'r',
              node: 'n',
              name: 'test sensor',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final compare = find.widgetWithText(TextButton, 'Compare readings');
        final alert = find.widgetWithText(TextButton, 'Sensor alert');
        expect(
          tester.getTopLeft(alert).dy - tester.getBottomLeft(compare).dy,
          greaterThanOrEqualTo(12),
        );
        expect(find.byKey(const ValueKey('telemetry-plot')), findsOneWidget);
        expect(find.textContaining('55 °C'), findsWidgets);
        await tester.tap(find.byKey(const ValueKey('telemetry-metric')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('ch 3 voltage').last);
        await tester.pumpAndSettle();
        expect(find.textContaining('30.86 V'), findsWidgets);
        await tester.tap(find.byTooltip(strings.clearHistoryConfirmAction));
        await tester.pumpAndSettle();
        await tester.tap(find.text(strings.cancelAction));
        await tester.pumpAndSettle();
        expect(history.rows, hasLength(2));
        await tester.tap(find.byTooltip(strings.clearHistoryConfirmAction));
        await tester.pumpAndSettle();
        await tester.tap(find.text(strings.clearHistoryConfirmAction));
        await tester.pumpAndSettle();
        expect(find.text(strings.telemetryNoHistory), findsOneWidget);
        expect(history.rows, isEmpty);
      },
    );
  }
  testWidgets('history errors allow retry', (tester) async {
    final history = _History()..fail = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: TelemetryHistoryPage(
          store: history,
          radio: 'r',
          node: 'n',
          name: 'test sensor',
        ),
      ),
    );
    await tester.pumpAndSettle();
    history.fail = false;
    await tester.tap(find.text(strings.refreshAction));
    await tester.pumpAndSettle();
    expect(find.text(strings.telemetryNoHistory), findsOneWidget);
  });
}
