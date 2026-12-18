/// How chat bubbles show the delivery state of a message.
///
/// Compact is the default and keeps the existing icons. Descriptive adds
/// explicit state labels and distinct, larger state icons.
enum DeliveryStatusDisplay {
  compact('compact'),
  descriptive('descriptive');

  const DeliveryStatusDisplay(this.storageKey);

  /// Stable value stored in the `meta` table.
  final String storageKey;

  /// Reads a stored preference. Missing or unrecognised values are Compact.
  static DeliveryStatusDisplay fromStorage(Object? value) {
    for (final display in values) {
      if (display.storageKey == value) return display;
    }
    return compact;
  }
}
