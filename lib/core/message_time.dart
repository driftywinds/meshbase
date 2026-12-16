/// 2020-01-01T00:00:00Z. Anything the mesh reports before this is a radio or
/// peer with an unset clock (the firmware's default starts at 1970), not a
/// real send time.
const int minPlausibleUnixSeconds = 1577836800;

/// A message timestamp is trustworthy only when it is after 2020 and not more
/// than a day in the future. A repeater with its factory clock would otherwise
/// put today's CLI reply in 1970.
bool isPlausibleUnixSeconds(int seconds, {int? nowSeconds}) {
  if (seconds < minPlausibleUnixSeconds) return false;
  final now = nowSeconds ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
  return seconds <= now + 86400;
}

DateTime messageTimeFromUnix(int seconds) => isPlausibleUnixSeconds(seconds)
    ? DateTime.fromMillisecondsSinceEpoch(seconds * 1000)
    : DateTime.now();

/// Uses the sender's timestamp only when it is plausible; otherwise falls
/// back to when this phone actually received the frame.
DateTime storedMessageTime(int sentAt, int receivedAt) {
  if (isPlausibleUnixSeconds(sentAt)) {
    return DateTime.fromMillisecondsSinceEpoch(sentAt * 1000);
  }
  if (isPlausibleUnixSeconds(receivedAt)) {
    return DateTime.fromMillisecondsSinceEpoch(receivedAt * 1000);
  }
  return DateTime.now();
}
