import 'package:material_ui/material_ui.dart';

/// App-only presets for chat message body text. The default keeps the theme's
/// `bodyMedium` size; the others scale only that font size, so line height,
/// weight and colour still come from the active text style.
enum ChatTextSize {
  small('small', 0.85),
  defaultSize('default', 1),
  large('large', 1.15),
  extraLarge('extraLarge', 1.3);

  const ChatTextSize(this.storageKey, this.scale);

  /// Stable value stored in the `meta` table.
  final String storageKey;

  /// Multiplier on the theme's message body font size: 12.75, 15, 17.25 and
  /// 19.5 px with the shipped dark theme.
  final double scale;

  /// Reads a stored preset. Missing or unrecognised values are Default.
  static ChatTextSize fromStorage(Object? value) {
    for (final size in values) {
      if (size.storageKey == value) return size;
    }
    return defaultSize;
  }
}

/// The message body style for a chat bubble: the theme's `bodyMedium` with
/// its colour and preset font size. Metadata, sender headers, the composer
/// and app bars never use this style.
TextStyle chatBubbleTextStyle(
  ThemeData theme,
  ChatTextSize size, {
  required Color color,
}) {
  final base = theme.textTheme.bodyMedium!.copyWith(color: color);
  final fontSize = base.fontSize;
  if (size == ChatTextSize.defaultSize || fontSize == null) return base;
  return base.copyWith(fontSize: fontSize * size.scale);
}
