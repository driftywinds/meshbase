import 'dart:convert';

import 'chat_message.dart';

/// Local incoming filters, evaluated before chat insertion or notification.
class MessageFilters {
  MessageFilters({this.contacts = const {}, this.names = const {}});
  final Map<String, String> contacts;
  final Set<String> names;

  String? reason(String thread, ChatMessageView message) {
    if (message.isOutbound) return null;
    if (thread.startsWith('contact:') && contacts.containsKey(thread))
      return 'Blocked contact';
    if (!thread.startsWith('channel:')) return null;
    final name = message.senderName?.trim().toLowerCase();
    if (name != null && names.contains(name)) return 'Blocked channel name';
    return null;
  }

  String encode() =>
      jsonEncode({'contacts': contacts, 'names': names.toList()});
  factory MessageFilters.decode(String raw) {
    final obj = jsonDecode(raw) as Map<String, dynamic>;
    return MessageFilters(
      contacts: Map<String, String>.from(obj['contacts'] as Map),
      names: Set<String>.from(obj['names'] as List),
    );
  }
}
