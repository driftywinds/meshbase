/// App-session diagnostics. Only fixed event labels are recorded, never
/// exception text, peer identifiers, payloads, locations or addresses.
enum LinkEvent {
  attached('Connected'),
  disconnected('Disconnected'),
  lost('Link lost'),
  reconnect('Reconnect attempt'),
  failed('Reconnect failed'),
  error('Session error');

  const LinkEvent(this.label);
  final String label;
}

class LinkHistory {
  final _events = <({DateTime time, LinkEvent event})>[];
  int retries = 0, losses = 0, errors = 0;
  void add(LinkEvent event) {
    if (event == LinkEvent.reconnect) retries++;
    if (event == LinkEvent.lost) losses++;
    if (event == LinkEvent.error) errors++;
    _events.insert(0, (time: DateTime.now(), event: event));
    if (_events.length > 32) _events.removeLast();
  }

  Iterable<({DateTime time, LinkEvent event})> get events => _events;
  String report({required int? protocol}) => [
    'Meshbase diagnostics · app session',
    if (protocol != null && protocol > 0) 'Protocol $protocol',
    'Link losses $losses · reconnect attempts $retries · errors $errors',
    for (final item in _events) item.event.label,
  ].join('\n');
}
