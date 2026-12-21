import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/notifications/alert_rules.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/features/settings/alert_rules_page.dart';

import 'fixtures.dart';

void main() {
  testWidgets('channel keyword fields clear instructions and counters', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 792);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final radio = RadioController(testModel());
    radio.alertRules.enabled.add('keywords');
    await tester.pumpWidget(MaterialApp(home: AlertRulesPage(radio: radio)));
    await tester.tap(find.text('Per-channel keywords'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    expect(fields.evaluate().length, greaterThan(1));
    expect(
      tester.getTopLeft(fields.first).dy -
          tester
              .getBottomLeft(find.textContaining('Muted channels stay silent'))
              .dy,
      greaterThanOrEqualTo(16),
    );
    expect(
      tester.getTopLeft(fields.at(1)).dy -
          tester
              .getBottomLeft(find.textContaining('Replace the default words'))
              .dy,
      greaterThanOrEqualTo(16),
    );
    for (var i = 2; i < fields.evaluate().length; i++) {
      expect(
        tester.getTopLeft(fields.at(i)).dy -
            tester.getBottomLeft(fields.at(i - 1)).dy,
        greaterThanOrEqualTo(16),
      );
    }
  });
  test('a channel keyword override is scoped to slot, name and hash', () {
    final key = AlertRules.scope('channel:0', 'Public', 1);
    final rules = AlertRules()
      ..words = 'anywhere'
      ..enabled.add('keywords')
      ..channelWords[key] = 'packing, pickup';
    final copy = AlertRules.parse(rules.encode());
    bool shows(String text, String scope) => copy.allows(
      'channel:0',
      DateTime(2026),
      channelScope: scope,
      channelText: text,
    );
    expect(shows('PICKUP', key), isTrue);
    expect(shows('anywhere', key), isFalse);
    expect(
      shows('pickup', AlertRules.scope('channel:0', 'Public', 2)),
      isFalse,
    );
    expect(shows('anywhere', AlertRules.scope('channel:1', 'Work', 2)), isTrue);
  });
  test('repeaters use full identities and selected-only is opt in', () {
    final rules = AlertRules();
    expect(rules.matchesRepeater('same1'), isTrue);
    rules.enabled.add('selectedRepeaters');
    expect(rules.matchesRepeater('same1'), isFalse);
    rules.repeaters.add('same1');
    final copy = AlertRules.parse(rules.encode());
    expect(copy.matchesRepeater('same1'), isTrue);
    expect(copy.matchesRepeater('same2'), isFalse);
  });
  test('overnight quiet hours and priority preserve keyword filtering', () {
    final rules = AlertRules()
      ..enabled.addAll(['quiet', 'keywords'])
      ..words = ' Aid, Check in '
      ..priority.add('friend');
    final now = DateTime(2026, 1, 1, 23);
    expect(rules.allows('channel', now, channelText: 'aid'), isFalse);
    expect(rules.allows('dm', now, peer: 'friend'), isTrue);
    final day = DateTime(2026, 1, 2, 7);
    expect(rules.allows('channel', day, channelText: 'hello'), isFalse);
    expect(rules.allows('channel', day, channelText: 'CHECK IN'), isTrue);
    expect(rules.quiet(DateTime(2026, 1, 2, 4)), isTrue);
  });
  test('cooldown scoped to event and enabled rules round trip', () {
    final rules = AlertRules()
      ..cooldown = 5
      ..enabled.add('favourite');
    final restored = AlertRules.parse(rules.encode());
    expect(restored.enabled, contains('favourite'));
    final now = DateTime(2026);
    expect(restored.allows('a', now), isTrue);
    expect(restored.allows('a', now), isFalse);
    expect(restored.allows('b', now), isTrue);
    expect(restored.allows('a', now.add(const Duration(minutes: 5))), isTrue);
  });
  testWidgets('quiet hours require an explicit save', (tester) async {
    final radio = RadioController(AppModel());
    await tester.pumpWidget(MaterialApp(home: AlertRulesPage(radio: radio)));
    await tester.tap(find.text('Quiet hours'));
    await tester.pumpAndSettle();
    expect(find.text('From'), findsOneWidget);
    expect(radio.alertRules.enabled, isEmpty);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(radio.alertRules.enabled, contains('quiet'));
  });
}
