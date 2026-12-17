import '../../core/app_model.dart';

enum ContactSortField { lastHeard, name, lastModified }

class ContactSort {
  const ContactSort({
    this.field = ContactSortField.lastHeard,
    this.ascending = false,
  });

  final ContactSortField field;
  final bool ascending;

  String encode() => '${field.name}:${ascending ? 'asc' : 'desc'}';

  static ContactSort? tryParse(String? value) {
    final parts = value?.split(':');
    if (parts == null || parts.length != 2) return null;
    final field = ContactSortField.values.where(
      (ContactSortField f) => f.name == parts[0],
    );
    if (field.isEmpty || (parts[1] != 'asc' && parts[1] != 'desc')) {
      return null;
    }
    return ContactSort(field: field.first, ascending: parts[1] == 'asc');
  }
}

/// Sorts Contacts deterministically. Unknown timestamps always stay last in
/// both directions; equal values fall back to display name ascending.
List<ContactView> sortContacts(
  Iterable<ContactView> contacts,
  ContactSort sort,
) {
  final sorted = contacts.toList();
  sorted.sort((ContactView a, ContactView b) {
    if (sort.field == ContactSortField.name) {
      final byName = a.displayName.toLowerCase().compareTo(
        b.displayName.toLowerCase(),
      );
      final directed = sort.ascending ? byName : -byName;
      return directed != 0 ? directed : a.id.compareTo(b.id);
    }
    final aKnown = _knownValue(a, sort.field);
    final bKnown = _knownValue(b, sort.field);
    if (aKnown != null && bKnown == null) return -1;
    if (aKnown == null && bKnown != null) return 1;
    int byValue = 0;
    if (aKnown != null && bKnown != null) {
      byValue = aKnown.compareTo(bKnown);
      if (!sort.ascending) byValue = -byValue;
    }
    if (byValue != 0) return byValue;
    final byName = a.displayName.toLowerCase().compareTo(
      b.displayName.toLowerCase(),
    );
    return byName != 0 ? byName : a.id.compareTo(b.id);
  });
  return sorted;
}

Comparable<Object>? _knownValue(ContactView contact, ContactSortField field) {
  return switch (field) {
    ContactSortField.lastHeard => contact.lastAdvert?.millisecondsSinceEpoch,
    ContactSortField.lastModified =>
      contact.lastmod == 0 ? null : contact.lastmod,
    ContactSortField.name => null,
  };
}
