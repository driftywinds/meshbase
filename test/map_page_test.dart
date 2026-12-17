import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/map/map_page.dart';

import 'fixtures.dart';
import 'map_helpers.dart';

Widget _app(MapPage page) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: page);

const String _key =
    '0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20';

RadioDevice _selfDevice({int latE6 = 12000000, int lonE6 = 77000000}) =>
    RadioDevice(
      name: 'Heltec V3',
      firmware: 'v1.19.0',
      nodeName: 'drifty',
      publicKeyHex: _key,
      channelSlots: 8,
      contactCap: 100,
      freqKhz: 867200,
      bwHz: 62500,
      sf: 7,
      cr: 5,
      txPowerDbm: 22,
      batteryMv: 4150,
      storageUsedKb: 128,
      storageTotalKb: 2048,
      pathHashMode: 0,
      latE6: latE6,
      lonE6: lonE6,
    );

ContactView _contact(
  String id,
  String name,
  ContactType type, {
  int? latE6,
  int? lonE6,
}) => ContactView(
  id: id,
  name: name,
  type: type,
  publicKeyHex: _key,
  latE6: latE6,
  lonE6: lonE6,
);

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

  testWidgets('plots each contact type with distinct styling and self on top', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final model = AppModel(
      device: _selfDevice(),
      contacts: <ContactView>[
        _contact(
          'chat',
          'Chat node',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 2000000,
        ),
        _contact(
          'repeater',
          'Repeater',
          ContactType.repeater,
          latE6: 3000000,
          lonE6: 4000000,
        ),
        _contact(
          'room',
          'Room',
          ContactType.roomServer,
          latE6: 5000000,
          lonE6: 6000000,
        ),
        _contact(
          'sensor',
          'Sensor',
          ContactType.sensor,
          latE6: 7000000,
          lonE6: 8000000,
        ),
      ],
    );
    await tester.pumpWidget(
      _app(MapPage(model: model, tileProvider: FakeMapTileProvider())),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Chat node, Chat'), findsOneWidget);
    expect(find.bySemanticsLabel('Repeater, Repeater'), findsOneWidget);
    expect(find.bySemanticsLabel('Room, Room server'), findsOneWidget);
    expect(find.bySemanticsLabel('Sensor, Sensor'), findsOneWidget);
    expect(find.bySemanticsLabel(Strings.mapSelfLabel), findsOneWidget);
    expect(find.byIcon(Icons.person), findsOneWidget);
    expect(find.byIcon(Icons.router), findsOneWidget);
    expect(find.byIcon(Icons.meeting_room), findsOneWidget);
    expect(find.byIcon(Icons.sensors), findsOneWidget);
    expect(find.byIcon(Icons.person_pin_circle), findsOneWidget);

    Color? markerColor(String id) {
      final container = tester.widget<Container>(
        find.byKey(ValueKey<String>('map-marker-$id')),
      );
      return (container.decoration! as BoxDecoration).color;
    }

    expect(markerColor('chat'), MeshbaseMapColors.chat);
    expect(markerColor('repeater'), MeshbaseMapColors.repeater);
    expect(markerColor('room'), MeshbaseMapColors.roomServer);
    expect(markerColor('sensor'), MeshbaseMapColors.sensor);
    expect(markerColor('self'), MeshbaseColors.surface);

    final layer = tester.widget<MarkerLayer>(find.byType(MarkerLayer));
    expect(layer.markers, hasLength(5));
    final self = tester.widget<Icon>(
      find.descendant(
        of: find.byKey(const ValueKey<String>('map-marker-self')),
        matching: find.byType(Icon),
      ),
    );
    expect(self.color, MeshbaseColors.accent);
    semantics.dispose();
  });

  testWidgets('removes invalid plots and refreshes live with the model', (
    tester,
  ) async {
    final model = AppModel(
      device: _selfDevice(latE6: 0, lonE6: 0),
      contacts: <ContactView>[
        _contact('zero', 'Zero', ContactType.chat, latE6: 0, lonE6: 0),
        _contact('high-lat', 'High lat', ContactType.chat, latE6: 91000000),
        _contact('high-lon', 'High lon', ContactType.chat, lonE6: 181000000),
        _contact('missing', 'Missing', ContactType.chat),
      ],
    );
    await tester.pumpWidget(
      _app(MapPage(model: model, tileProvider: FakeMapTileProvider())),
    );
    await tester.pumpAndSettle();

    expect(
      tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers,
      isEmpty,
    );
    expect(find.text(Strings.mapEmptyTitle), findsOneWidget);

    model.ensureContact(
      _contact(
        'added',
        'Added node',
        ContactType.chat,
        latE6: 1000000,
        lonE6: 2000000,
      ),
    );
    await tester.pump();
    expect(
      tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers,
      hasLength(1),
    );
    expect(
      find.byKey(const ValueKey<String>('map-marker-added')),
      findsOneWidget,
    );
    expect(find.text(Strings.mapEmptyTitle), findsNothing);

    model.updateDevice(_selfDevice());
    await tester.pump();
    expect(
      tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers,
      hasLength(2),
    );
    expect(
      find.byKey(const ValueKey<String>('map-marker-self')),
      findsOneWidget,
    );
  });

  testWidgets('initial camera fits points and falls back cleanly', (
    tester,
  ) async {
    final empty = AppModel();
    await tester.pumpWidget(
      _app(MapPage(model: empty, tileProvider: FakeMapTileProvider())),
    );
    await tester.pumpAndSettle();
    var options = tester.widget<FlutterMap>(find.byType(FlutterMap)).options;
    expect(options.initialCenter, const LatLng(0, 0));
    expect(options.initialZoom, 2);
    expect(options.initialCameraFit, isNull);

    final single = AppModel(
      contacts: <ContactView>[
        _contact(
          'only',
          'Only',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 2000000,
        ),
      ],
    );
    await tester.pumpWidget(
      _app(
        MapPage(
          key: const ValueKey<String>('single'),
          model: single,
          tileProvider: FakeMapTileProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    options = tester.widget<FlutterMap>(find.byType(FlutterMap)).options;
    expect(options.initialCenter, const LatLng(1, 2));
    expect(options.initialZoom, 12);
    expect(options.initialCameraFit, isNull);

    final multiple = AppModel(
      device: _selfDevice(),
      contacts: <ContactView>[
        _contact('a', 'A', ContactType.chat, latE6: 1000000, lonE6: 2000000),
        _contact(
          'b',
          'B',
          ContactType.repeater,
          latE6: 3000000,
          lonE6: 4000000,
        ),
      ],
    );
    await tester.pumpWidget(
      _app(
        MapPage(
          key: const ValueKey<String>('multiple'),
          model: multiple,
          tileProvider: FakeMapTileProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    options = tester.widget<FlutterMap>(find.byType(FlutterMap)).options;
    expect(options.initialCameraFit, isA<FitCoordinates>());
    expect(
      (options.initialCameraFit! as FitCoordinates).coordinates,
      containsAll(<LatLng>[
        const LatLng(1, 2),
        const LatLng(3, 4),
        const LatLng(12, 77),
      ]),
    );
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
