import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/features/map/map_search.dart';

ContactView _contact(
  String id,
  String name,
  String key, {
  ContactType type = ContactType.chat,
  int latE6 = 1000000,
  int lonE6 = 1000000,
  DateTime? lastAdvert,
}) => ContactView(
  id: id,
  name: name,
  type: type,
  publicKeyHex: key,
  latE6: latE6,
  lonE6: lonE6,
  lastAdvert: lastAdvert,
);

void main() {
  test('search ranks names and keys, preferring located recent contacts', () {
    final now = DateTime(2026, 12, 17);
    final model = AppModel(
      contacts: <ContactView>[
        _contact('exact', 'alpha', 'ff00', lastAdvert: now),
        _contact(
          'prefix',
          'alpha two',
          'ff11',
          lastAdvert: now.subtract(const Duration(hours: 1)),
        ),
        _contact('word', 'two alpha', 'ff22', latE6: 0, lonE6: 0),
        _contact('substring', 'thealpha', 'ff33', latE6: 0, lonE6: 0),
        _contact('key', 'zzz', 'aa11', latE6: 0, lonE6: 0),
        _contact('none', 'unrelated', 'cc33', latE6: 0, lonE6: 0),
      ],
    );
    final name = searchMapContacts(model, 'alpha');
    expect(name.map((MapSearchMatch m) => m.contact.id).toList(), <String>[
      'exact',
      'prefix',
      'word',
      'substring',
    ]);
    final key = searchMapContacts(model, '<aa11>');
    expect(key.single.contact.id, 'key');
    expect(key.single.rank, MapSearchRank.keyPrefix);
    expect(searchMapContacts(model, 'not-found'), isEmpty);
    expect(searchMapContacts(model, '   '), isEmpty);
  });
}
