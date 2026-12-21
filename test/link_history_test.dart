import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/radio/link_history.dart';

void main() {
  test('diagnostics bound recent events and export only labels and counts', () {
    final h = LinkHistory();
    for (var i = 0; i < 40; i++) {
      h.add(LinkEvent.lost);
    }
    h.add(LinkEvent.reconnect);
    h.add(LinkEvent.error);
    expect(h.events.length, 32);
    expect(h.events.first.event, LinkEvent.error);
    expect(h.report(protocol: 14).split('\n'), [
      'Meshbase diagnostics · app session',
      'Protocol 14',
      'Link losses 40 · reconnect attempts 1 · errors 1',
      'Session error',
      'Reconnect attempt',
      ...List.filled(30, 'Link lost'),
    ]);
    expect(h.report(protocol: 0), isNot(contains('Protocol')));
  });
}
