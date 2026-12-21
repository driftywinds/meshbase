import 'package:material_ui/material_ui.dart';

import '../../core/app_model.dart';

/// Only offer exact, unambiguous local destinations. A link must never
/// create a channel, reveal a key or change the selected flood scope.
Iterable<ChatChannelView> linkedChannels(
  String text,
  List<ChatChannelView> channels,
  String current,
) sync* {
  if (!text.contains('#')) return;
  final seen = <String>{};
  for (final token in text.split(RegExp(r'\s+'))) {
    final tag = token
        .replaceFirst(RegExp(r'^[("]+'), '')
        .replaceFirst(RegExp(r'[.,;!?)"]+$'), '');
    if (!tag.startsWith('#') || tag.length < 2 || !seen.add(tag)) continue;
    final matches = channels.where((c) => c.name == tag);
    if (matches.length == 1 && matches.single.key != current)
      yield matches.single;
  }
}

class MessageShortcuts extends StatelessWidget {
  const MessageShortcuts({
    super.key,
    required this.text,
    required this.channels,
    required this.current,
    required this.open,
    required this.outbound,
  });
  final String text, current;
  final List<ChatChannelView> channels;
  final ValueChanged<String>? open;
  final bool outbound;
  @override
  Widget build(BuildContext context) {
    final tags = linkedChannels(text, channels, current);
    if (open == null || tags.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        alignment: outbound ? WrapAlignment.end : WrapAlignment.start,
        spacing: 8,
        children: [
          for (final c in tags)
            ActionChip(
              avatar: const Icon(Icons.forum_outlined, size: 16),
              label: Text(c.name),
              onPressed: () => open!(c.key),
            ),
        ],
      ),
    );
  }
}
