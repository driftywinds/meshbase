import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/map/map_page.dart';

import 'fixtures.dart';
import 'map_helpers.dart';

Widget _app(MapPage page) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: page);

void main() {
  testWidgets('renders OSM tiles with dark filter and visible attribution', (
    tester,
  ) async {
    final tiles = FakeMapTileProvider();
    final model = testModel();
    await tester.pumpWidget(_app(MapPage(model: model, tileProvider: tiles)));
    await tester.pumpAndSettle();

    expect(find.byType(FlutterMap), findsOneWidget);
    final layer = tester.widget<TileLayer>(find.byType(TileLayer));
    expect(layer.urlTemplate, 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');
    expect(
      layer.tileProvider.headers['User-Agent'],
      'flutter_map (com.dw.meshbase)',
    );
    expect(layer.maxZoom, 19);
    expect(layer.tileProvider, same(tiles));
    expect(tiles.requests, greaterThan(0));
    expect(find.byType(SimpleAttributionLayer), findsOneWidget);
    expect(find.text(Strings.mapAttribution), findsOneWidget);
    expect(find.text(Strings.mapCopyrightUrl), findsOneWidget);
    expect(
      find.ancestor(
        of: find.byType(TileLayer),
        matching: find.byType(ColorFiltered),
      ),
      findsOneWidget,
    );
    expect(find.text(Strings.mapEmptyTitle), findsNothing);
  });

  test('the production tile provider identifies Meshbase in User-Agent', () {
    final provider = MapPage.defaultTileProvider();
    expect(
      provider.headers['User-Agent'],
      'Meshbase (+https://github.com/driftywinds/meshbase)',
    );
    provider.dispose();
  });

  testWidgets('empty state explains that no node has reported coordinates', (
    tester,
  ) async {
    final model = AppModel(
      contacts: <ContactView>[
        const ContactView(
          id: 'zero',
          name: 'Zero',
          type: ContactType.chat,
          publicKeyHex: '010203040506',
          latE6: 0,
          lonE6: 0,
        ),
      ],
    );
    await tester.pumpWidget(
      _app(MapPage(model: model, tileProvider: FakeMapTileProvider())),
    );
    await tester.pumpAndSettle();

    expect(find.text(Strings.mapEmptyTitle), findsOneWidget);
    expect(find.text(Strings.mapEmptyBody), findsOneWidget);
  });

  testWidgets('tile failure shows an error banner and Retry reloads tiles', (
    tester,
  ) async {
    final tiles = FakeMapTileProvider(fail: true);
    await tester.pumpWidget(
      _app(MapPage(model: testModel(), tileProvider: tiles)),
    );
    await tester.pumpAndSettle();

    expect(find.text(Strings.mapTileError), findsOneWidget);
    expect(find.text(Strings.mapRetryAction), findsOneWidget);

    tiles.fail = false;
    final before = tiles.requests;
    await tester.tap(find.text(Strings.mapRetryAction));
    await tester.pumpAndSettle();

    expect(tiles.requests, greaterThan(before));
    expect(find.text(Strings.mapTileError), findsNothing);
  });
}
