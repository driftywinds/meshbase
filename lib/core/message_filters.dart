import 'dart:convert';

import 'chat_message.dart';

/// Local incoming filters, evaluated before chat insertion or notification.
class MessageFilters {
  // Existing hidden-message records use these strings as persistent keys.
  static const blockedContact = 'Blocked contact';
  static const blockedChannelName = 'Blocked channel name';
  static const filteredPhrase = 'Filtered phrase';
  static const repeatedMessage = 'Repeated message';

  MessageFilters({
    this.contacts = const {},
    this.names = const {},
    this.phrases = const {},
    this.repeats = false,
  });
  final Map<String, String> contacts;
  final Set<String> names;
  final Set<String> phrases;
  final bool repeats;
  final _recent = <(String, String, String), DateTime>{};

  String? reason(
    String thread,
    ChatMessageView message, {
    DateTime? receivedAt,
  }) {
    if (message.isOutbound) return null;
    if (thread.startsWith('contact:') && contacts.containsKey(thread))
      return blockedContact;
    if (!thread.startsWith('channel:')) return null;
    final name = message.senderName?.trim().toLowerCase();
    if (name != null && names.contains(name)) return blockedChannelName;
    final text = message.text.trim().toLowerCase();
    if (phrases.any(text.contains)) return filteredPhrase;
    if (repeats && name != null && name.isNotEmpty && receivedAt != null) {
      final key = (thread, name, message.text);
      final previous = _recent.remove(key);
      if (_recent.length >= 256) _recent.remove(_recent.keys.first);
      _recent[key] = receivedAt;
      if (previous != null &&
          !previous.isAfter(receivedAt) &&
          receivedAt.difference(previous) < const Duration(minutes: 1))
        return repeatedMessage;
    }
    return null;
  }

  String encode() => jsonEncode({
    'contacts': contacts,
    'names': names.toList(),
    'phrases': phrases.toList(),
    'repeats': repeats,
  });
  factory MessageFilters.decode(String raw) {
    final obj = jsonDecode(raw) as Map<String, dynamic>;
    return MessageFilters(
      phrases: Set<String>.from(obj['phrases'] as List? ?? []),
      repeats: obj['repeats'] == true,
      contacts: Map<String, String>.from(obj['contacts'] as Map),
      names: Set<String>.from(obj['names'] as List),
    );
  }
}
