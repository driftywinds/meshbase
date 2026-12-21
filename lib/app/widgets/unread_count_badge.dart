import 'package:material_ui/material_ui.dart';

import '../../core/strings.dart';
import '../theme/meshbase_theme.dart';

/// Largest unread count drawn in full; larger counts collapse to `99+`.
///
/// This is a deliberate app display cap (like M3 `Badge.count`'s default
/// `999+`), not a protocol limit: it keeps the badge narrow on both the chat
/// list row and the navigation bar. The true count is still what
/// [strings.unreadCountSemantics] announces on the chat-list row.
const int _maxUnreadCount = 99;

/// The visible label for an unread count badge.
String formatUnreadCount(int count) =>
    count > _maxUnreadCount ? '$_maxUnreadCount+' : '$count';

/// The count label shared by [UnreadCountBadge] (chat-list rows) and the
/// Material 3 [Badge] on the Chats destination, so both badges show the same
/// digits in the same single-line, tabular, bold style.
///
/// The 1.0 line height and the trimmed ascent/descent make the text's box the
/// glyph box; the parent can then centre the glyphs optically instead of
/// aligning an untrimmed line box.
class UnreadCountLabel extends StatelessWidget {
  const UnreadCountLabel({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Text(
      formatUnreadCount(count),
      maxLines: 1,
      textAlign: TextAlign.center,
      textHeightBehavior: const TextHeightBehavior(
        applyHeightToFirstAscent: false,
        applyHeightToLastDescent: false,
      ),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: context.palette.onAccent,
        fontWeight: FontWeight.bold,
        fontSize: 11,
        height: 1.0,
        letterSpacing: 0,
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      ),
    );
  }
}

/// A compact, non-interactive unread-count pill for a chat-list row.
///
/// It is handed to the [ListTile] as `trailing`, a loose-height slot; nothing
/// in here may expand to fill that slot. The row already announces
/// [strings.unreadCountSemantics] in its own semantics node, so the count text
/// is excluded from semantics and only the pill carries the full-count label.
///
/// The pill is 20dp high and at least 20dp wide with 6dp of horizontal
/// padding: one digit fits inside the minimum as a circle, while two or more
/// digits (or `99+`) grow into a pill. The label is centred on both axes.
class UnreadCountBadge extends StatelessWidget {
  const UnreadCountBadge({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Material(
      // Transparency avoids an extra opaque surface, but inherits the
      // Material 3 default elevation tint; elevation 0 keeps the token colour.
      type: MaterialType.transparency,
      elevation: 0,
      child: Semantics(
        container: false,
        label: strings.unreadCountSemantics(count),
        child: Container(
          key: const ValueKey<String>('unread-badge-pill'),
          height: 20,
          constraints: const BoxConstraints(minWidth: 20),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: ShapeDecoration(
            color: context.palette.accent,
            shape: const StadiumBorder(),
          ),
          child: Center(
            widthFactor: 1,
            child: ExcludeSemantics(child: UnreadCountLabel(count: count)),
          ),
        ),
      ),
    );
  }
}
