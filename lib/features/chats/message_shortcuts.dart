import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_model.dart';
import '../../core/chat_items.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../map/map_page.dart';

Future<void> previewChatLocation(
  BuildContext context,
  AppModel model,
  RadioController? controller,
  LatLng point,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) =>
        MapPage(model: model, controller: controller, messagePoint: point),
  ),
);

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
    this.preview,
    required this.outbound,
  });
  final String text, current;
  final List<ChatChannelView> channels;
  final ValueChanged<String>? open;
  final bool outbound;
  final ValueChanged<LatLng>? preview;
  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final tags = linkedChannels(text, channels, current);
    final places = preview == null || !text.contains(',')
        ? const <ChatItem>[]
        : chatItems(text).where((i) => i.kind == ChatItemKind.coordinates);
    if ((open == null || tags.isEmpty) && places.isEmpty)
      return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        alignment: outbound ? WrapAlignment.end : WrapAlignment.start,
        spacing: 8,
        children: [
          for (final item in places)
            ActionChip(
              avatar: const Icon(Icons.location_on_outlined, size: 16),
              label: Text(item.text),
              tooltip: strings.messageShortcutsPreviewOnMap,
              onPressed: () {
                final pair = item.text.split(',');
                preview!(
                  LatLng(double.parse(pair.first), double.parse(pair.last)),
                );
              },
            ),
          if (open != null)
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
