import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/contacts/contact_qr_page.dart';
import 'package:meshbase/features/contacts/contact_sort.dart';
import 'package:meshbase/features/contacts/contacts_page.dart';

import 'fixtures.dart';

const String _key =
    '0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20';

ContactView _contact(
  String id,
  String name, {
  DateTime? lastAdvert,
  int lastmod = 0,
}) => ContactView(
  id: id,
  name: name,
  type: ContactType.chat,
  publicKeyHex: _key,
  lastAdvert: lastAdvert,
  lastmod: lastmod,
);

Widget _app(AppModel model) => MaterialApp(
  theme: MeshbaseTheme.dark(),
  home: ContactsPage(model: model, controller: RadioController(model)),
);

void main() {
  test('contacts sort by heard, name and modified with unknowns last', () {
    final model = AppModel(
      contacts: <ContactView>[
        _contact('zeta', 'Zeta', lastmod: 300),
        _contact('alpha', 'Alpha', lastAdvert: DateTime(2026, 12, 17, 10)),
        _contact(
          'beta',
          'Beta',
          lastAdvert: DateTime(2026, 12, 17, 11),
          lastmod: 200,
        ),
      ],
    );
    List<String> ids(ContactSort sort) => sortContacts(
      model.contacts,
      sort,
    ).map((ContactView c) => c.id).toList();

    expect(ids(const ContactSort()), <String>['beta', 'alpha', 'zeta']);
    expect(
      ids(
        const ContactSort(field: ContactSortField.lastHeard, ascending: true),
      ),
      <String>['alpha', 'beta', 'zeta'],
    );
    expect(
      ids(const ContactSort(field: ContactSortField.name, ascending: true)),
      <String>['alpha', 'beta', 'zeta'],
    );
    expect(ids(const ContactSort(field: ContactSortField.name)), <String>[
      'zeta',
      'beta',
      'alpha',
    ]);
    expect(
      ids(const ContactSort(field: ContactSortField.lastModified)),
      <String>['zeta', 'beta', 'alpha'],
    );
    expect(
      ids(
        const ContactSort(
          field: ContactSortField.lastModified,
          ascending: true,
        ),
      ),
      <String>['beta', 'zeta', 'alpha'],
    );
    expect(ContactSort.tryParse('bogus:asc'), isNull);
    expect(ContactSort.tryParse('name:asc')?.encode(), 'name:asc');
  });

  testWidgets('contacts toolbar sorts and opens Share me QR', (tester) async {
    final model = AppModel(
      device: testModel().device,
      contacts: <ContactView>[
        _contact('alpha', 'Alpha', lastmod: 100),
        _contact('beta', 'Beta', lastmod: 300),
        _contact('zeta', 'Zeta'),
      ],
    );
    await tester.pumpWidget(_app(model));
    void checkSortColours() {
      final grey = tester
          .widget<Text>(find.text(Strings.contactCount(3)))
          .style!
          .color;
      expect(grey, isNotNull);
      expect(tester.widget<Icon>(find.byIcon(Icons.sort)).color, grey);
      expect(
        tester
            .widget<Icon>(
              find.descendant(
                of: find.byKey(
                  const ValueKey<String>('contacts-sort-direction'),
                ),
                matching: find.byType(Icon),
              ),
            )
            .color,
        grey,
      );
      expect(
        tester
            .widget<Icon>(
              find
                  .descendant(
                    of: find.byType(ListTile),
                    matching: find.byIcon(Icons.more_vert),
                  )
                  .first,
            )
            .color,
        grey,
      );
    }

    checkSortColours();
    expect(find.text(Strings.shareMeAction), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('contacts-sort-menu')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('contacts-sort-direction')),
      findsOneWidget,
    );
    final sortButton = tester.widget<PopupMenuButton<ContactSortField>>(
      find.byKey(const ValueKey<String>('contacts-sort-menu')),
    );
    expect(
      sortButton.clipBehavior,
      Clip.antiAlias,
      reason: 'hover and selection ink must stay inside the rounded menu',
    );

    await tester.tap(find.byKey(const ValueKey<String>('contacts-sort-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.contactSortLastModified));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Beta')).dy,
      lessThan(tester.getTopLeft(find.text('Alpha')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Alpha')).dy,
      lessThan(tester.getTopLeft(find.text('Zeta')).dy),
    );

    await tester.tap(
      find.byKey(const ValueKey<String>('contacts-sort-direction')),
    );
    await tester.pumpAndSettle();
    checkSortColours();
    expect(
      tester.getTopLeft(find.text('Alpha')).dy,
      lessThan(tester.getTopLeft(find.text('Beta')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Beta')).dy,
      lessThan(tester.getTopLeft(find.text('Zeta')).dy),
    );

    await tester.tap(find.byKey(const ValueKey<String>('contacts-share-me')));
    await tester.pumpAndSettle();
    expect(find.byType(ContactQrPage), findsOneWidget);
    expect(find.text(Strings.myQrTab), findsOneWidget);
  });
}
