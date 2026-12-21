// Only scheduling metadata is stored here. Text and delivery state remain
// authoritative in messages. No radio command or timing depends on this file.
import 'dart:convert';

import '../chat_message.dart';

typedef PendingSend = (String, ChatMessageView);

String batchOf(String id) => id.split('/').first;

class OutboxPlan {
  OutboxPlan({
    this.paused = false,
    List<String>? order,
    Map<String, int>? deadlines,
  }) : order = order ?? [],
       deadlines = deadlines ?? {};
  bool paused;
  final List<String> order;
  final Map<String, int> deadlines;

  factory OutboxPlan.parse(String? raw) {
    if (raw == null) return OutboxPlan();
    final json = jsonDecode(raw) as Map;
    return OutboxPlan(
      paused: json['paused'] as bool,
      order: List<String>.from(json['order'] as List),
      deadlines: Map<String, int>.from(json['deadlines'] as Map),
    );
  }
  String encode() =>
      jsonEncode({'paused': paused, 'order': order, 'deadlines': deadlines});
  void prune(Set<String> ids) {
    order.removeWhere((id) => !ids.contains(id));
    deadlines.removeWhere((id, _) => !ids.contains(id));
  }

  bool expired(String id, DateTime now) {
    final time = deadlines[id];
    return time != null && time <= now.millisecondsSinceEpoch;
  }

  List<PendingSend> sorted(Iterable<PendingSend> entries) {
    final ranks = {for (final (i, id) in order.indexed) id: i};
    final items = entries.toList();
    items.sort((a, b) {
      final rank = (ranks[a.$2.id] ?? order.length).compareTo(
        ranks[b.$2.id] ?? order.length,
      );
      if (rank != 0) return rank;
      final time = a.$2.time.compareTo(b.$2.time);
      if (time != 0) return time;
      // SQLite timestamps are in seconds. Local IDs preserve finer order.
      final first = a.$2.id.split('-');
      final second = b.$2.id.split('-');
      if (first.length == 3 && second.length == 3 && first[1] == second[1]) {
        return (int.tryParse(first.last.split('/').first) ?? 0).compareTo(
          int.tryParse(second.last.split('/').first) ?? 0,
        );
      }
      return a.$2.id.compareTo(b.$2.id);
    });
    return items;
  }
}
