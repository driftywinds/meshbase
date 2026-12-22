import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chat_thread_page.dart';
import 'package:meshbase/features/contacts/contact_detail_page.dart';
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
  DateTime? lastAdvert,
  int outPathLen = 0,
}) => ContactView(
  id: id,
  name: name,
  type: type,
  publicKeyHex: _key,
  latE6: latE6,
  lonE6: lonE6,
  lastAdvert: lastAdvert,
  outPathLen: outPathLen,
);

void main() {
  testWidgets('a chat pin opens centred without adding a contact', (
    tester,
  ) async {
    final model = testModel();
    final count = model.contacts.length;
    final controller = MapController();
    const point = LatLng(12.345, -44.321);
    await tester.pumpWidget(
      _app(
        MapPage(
          model: model,
          mapController: controller,
          tileProvider: FakeMapTileProvider(),
          messagePoint: point,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(controller.camera.center.latitude, closeTo(point.latitude, .0001));
    expect(controller.camera.center.longitude, closeTo(point.longitude, .0001));
    expect(find.byIcon(Icons.location_pin), findsWidgets);
    expect(model.contacts.length, count);
  });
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
    expect(find.text(strings.mapAttribution), findsOneWidget);
    expect(
      tester
          .getSize(find.byKey(const ValueKey<String>('map-attribution')))
          .height,
      lessThan(32),
      reason: 'the credit stays one line so it covers as little as possible',
    );
    expect(
      find.ancestor(
        of: find.byType(TileLayer),
        matching: find.byType(ColorFiltered),
      ),
      findsOneWidget,
    );
    expect(find.text(strings.mapEmptyTitle), findsNothing);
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

    expect(find.text(strings.mapEmptyTitle), findsOneWidget);
    expect(find.text(strings.mapEmptyBody), findsOneWidget);
  });

  testWidgets('plots each contact type with distinct styling and self on top', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final controller = MapController();
    addTearDown(controller.dispose);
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
      _app(
        MapPage(
          model: model,
          tileProvider: FakeMapTileProvider(),
          mapController: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The initial world-scale fit clusters these distant markers. Move the
    // camera to each one so its individual styling is asserted at the zoom
    // where decluttering expands contacts. Labels live in a separate layer.
    final cases =
        <
          ({
            String id,
            LatLng point,
            String semantics,
            IconData icon,
            Color color,
          })
        >[
          (
            id: 'chat',
            point: const LatLng(1, 2),
            semantics: 'Chat node, Chat',
            icon: Icons.person,
            color: MeshbasePalette.dark.mapChat,
          ),
          (
            id: 'repeater',
            point: const LatLng(3, 4),
            semantics: 'Repeater, Repeater',
            icon: Icons.router,
            color: MeshbasePalette.dark.mapRepeater,
          ),
          (
            id: 'room',
            point: const LatLng(5, 6),
            semantics: 'Room, Room server',
            icon: Icons.meeting_room,
            color: MeshbasePalette.dark.mapRoomServer,
          ),
          (
            id: 'sensor',
            point: const LatLng(7, 8),
            semantics: 'Sensor, Sensor',
            icon: Icons.sensors,
            color: MeshbasePalette.dark.mapSensor,
          ),
        ];
    for (final markerCase in cases) {
      controller.move(markerCase.point, 15);
      await tester.pumpAndSettle();
      final markerKey = ValueKey<String>('map-marker-${markerCase.id}');
      expect(find.bySemanticsLabel(markerCase.semantics), findsOneWidget);
      expect(find.byKey(markerKey), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(markerKey),
          matching: find.byIcon(markerCase.icon),
        ),
        findsOneWidget,
      );
      final container = tester.widget<Container>(find.byKey(markerKey));
      expect((container.decoration! as BoxDecoration).color, markerCase.color);
    }

    controller.move(const LatLng(12, 77), 15);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(strings.mapSelfLabel), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('map-marker-self')),
        matching: find.byIcon(Icons.person_pin_circle),
      ),
      findsOneWidget,
    );
    final selfContainer = tester.widget<Container>(
      find.byKey(const ValueKey<String>('map-marker-self')),
    );
    expect(
      (selfContainer.decoration! as BoxDecoration).color,
      MeshbasePalette.dark.surface,
    );

    final layer = mapMarkerLayerOf(tester);
    expect(layer.markers, hasLength(5));
    expect(
      find.descendant(
        of: find.byWidget(layer.markers.last.child),
        matching: find.byKey(const ValueKey<String>('map-marker-self')),
      ),
      findsOneWidget,
    );
    final self = tester.widget<Icon>(
      find.descendant(
        of: find.byKey(const ValueKey<String>('map-marker-self')),
        matching: find.byType(Icon),
      ),
    );
    expect(self.color, MeshbasePalette.dark.accent);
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

    expect(mapMarkerLayerOf(tester).markers, isEmpty);
    expect(find.text(strings.mapEmptyTitle), findsOneWidget);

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
    expect(mapMarkerLayerOf(tester).markers, hasLength(1));
    expect(
      find.byKey(const ValueKey<String>('map-marker-added')),
      findsOneWidget,
    );
    expect(find.text(strings.mapEmptyTitle), findsNothing);

    model.updateDevice(_selfDevice());
    await tester.pump();
    expect(mapMarkerLayerOf(tester).markers, hasLength(2));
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

    expect(find.text(strings.mapTileError), findsOneWidget);
    expect(find.text(strings.mapRetryAction), findsOneWidget);

    tiles.fail = false;
    final before = tiles.requests;
    await tester.tap(find.text(strings.mapRetryAction));
    await tester.pumpAndSettle();

    expect(tiles.requests, greaterThan(before));
    expect(find.text(strings.mapTileError), findsNothing);
  });

  testWidgets('pending tiles show a loading indicator and a distinct surface', (
    tester,
  ) async {
    final tiles = FakeMapTileProvider(pending: true);
    await tester.pumpWidget(
      _app(MapPage(model: testModel(), tileProvider: tiles)),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text(strings.mapTileLoading), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('map-tile-loading')), findsOne);
    expect(find.text(strings.mapTileError), findsNothing);
    // Pending squares draw a hatched surface instead of transparent land.
    final pendingSurfaces = find.byWidgetPredicate(
      (Widget w) =>
          w is DecoratedBox &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).color ==
              MeshbasePalette.dark.surfaceHigh,
    );
    expect(pendingSurfaces, findsWidgets);

    // Once the tiles resolve the indicator goes away.
    tiles.resolvePending();
    await tester.runAsync(tiles.finishPending);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text(strings.mapTileLoading), findsNothing);
  });

  testWidgets('tapping a contact marker opens its info card and closes it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final lastAdvert = DateTime.now().subtract(
      const Duration(hours: 2, minutes: 5),
    );
    final model = AppModel(
      contacts: <ContactView>[
        _contact(
          'chat',
          'Chat node',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 2000000,
          lastAdvert: lastAdvert,
        ),
      ],
    );
    await tester.pumpWidget(
      _app(MapPage(model: model, tileProvider: FakeMapTileProvider())),
    );
    await tester.pumpAndSettle();
    expect(find.text(strings.mapOpenChatAction), findsNothing);
    final markerKey = find.byKey(const ValueKey<String>('map-marker-chat'));
    final markerHitbox = tester.getRect(
      find
          .ancestor(of: markerKey, matching: find.byType(GestureDetector))
          .first,
    );
    expect(tester.getRect(markerKey).size, const Size(36, 36));
    expect(markerHitbox.size, const Size(48, 48));
    expect(markerHitbox.center, tester.getRect(markerKey).center);

    await tester.tapAt(markerHitbox.topLeft + const Offset(2, 2));
    await tester.pumpAndSettle();

    // At the initial zoom 12 the selected contact's unconditional label is
    // also on screen, so assert the card's own title explicitly.
    expect(
      find.descendant(
        of: find.byKey(mapMarkerCardKey),
        matching: find.text('Chat node'),
      ),
      findsOneWidget,
    );
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text(strings.positionLabel), findsOneWidget);
    expect(find.text('1.00000, 2.00000'), findsOneWidget);
    expect(find.text(strings.lastHeardLabel), findsOneWidget);
    expect(find.text(formatAge(lastAdvert)), findsOneWidget);
    expect(find.text(strings.connectionLabel), findsOneWidget);
    expect(find.text('Path: Direct'), findsOneWidget);
    expect(find.text(strings.mapOpenChatAction), findsOneWidget);
    expect(find.text(strings.contactDetailsSection), findsOneWidget);
    expect(find.text(strings.mapCenterAction), findsOneWidget);
    expect(find.text(strings.copyAction), findsOneWidget);
    expect(
      tester
              .getTopLeft(find.widgetWithText(TextButton, strings.copyAction))
              .dy -
          tester
              .getBottomLeft(
                find.widgetWithText(TextButton, strings.mapCenterAction),
              )
              .dy,
      greaterThanOrEqualTo(12),
    );
    expect(find.byType(SimpleAttributionLayer), findsOneWidget);
    expect(find.text(strings.mapAttribution), findsOneWidget);

    await tester.tap(find.byTooltip(strings.closeAction));
    await tester.pumpAndSettle();
    expect(find.text(strings.mapOpenChatAction), findsNothing);
    expect(find.text(strings.contactDetailsSection), findsNothing);
  });

  testWidgets('contact card Open chat and Details use existing routes', (
    tester,
  ) async {
    final chat = _contact(
      'chat',
      'Chat node',
      ContactType.chat,
      latE6: 1000000,
      lonE6: 2000000,
    );
    final model = AppModel(contacts: <ContactView>[chat]);
    await tester.pumpWidget(
      _app(MapPage(model: model, tileProvider: FakeMapTileProvider())),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('map-marker-chat')));
    await tester.pumpAndSettle();

    await tester.tap(find.text(strings.mapOpenChatAction));
    await tester.pumpAndSettle();
    expect(find.byType(ChatThreadPage), findsOneWidget);
    expect(find.text('Chat node'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.contactDetailsSection));
    await tester.pumpAndSettle();
    expect(find.byType(ContactDetailPage), findsOneWidget);
    expect(find.text('Chat node'), findsWidgets);
  });

  testWidgets('repeater and sensor cards open their CLI transcript thread', (
    tester,
  ) async {
    for (final type in <ContactType>[
      ContactType.repeater,
      ContactType.sensor,
    ]) {
      final model = AppModel(
        contacts: <ContactView>[
          _contact('node', 'Node', type, latE6: 1000000, lonE6: 2000000),
        ],
      );
      await tester.pumpWidget(
        _app(
          MapPage(
            key: ValueKey<ContactType>(type),
            model: model,
            tileProvider: FakeMapTileProvider(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('map-marker-node')));
      await tester.pumpAndSettle();
      expect(find.text('Node · CLI'), findsNothing);
      await tester.tap(find.text(strings.mapOpenChatAction));
      await tester.pumpAndSettle();
      expect(find.byType(ChatThreadPage), findsOneWidget);
      expect(find.text('Node · CLI'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('room server card opens its contact thread', (tester) async {
    final model = AppModel(
      contacts: <ContactView>[
        _contact(
          'room',
          'Room',
          ContactType.roomServer,
          latE6: 1000000,
          lonE6: 2000000,
        ),
      ],
    );
    await tester.pumpWidget(
      _app(MapPage(model: model, tileProvider: FakeMapTileProvider())),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('map-marker-room')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.mapOpenChatAction));
    await tester.pumpAndSettle();
    expect(find.byType(ChatThreadPage), findsOneWidget);
    expect(find.text('Room'), findsOneWidget);
    expect(find.text('Room · CLI'), findsNothing);
  });

  testWidgets('self card shows only radio info, Center and Copy', (
    tester,
  ) async {
    final copied = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (
      MethodCall call,
    ) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map<Object?, Object?>)['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final mapController = MapController();
    addTearDown(mapController.dispose);
    final model = AppModel(device: _selfDevice());
    await tester.pumpWidget(
      _app(
        MapPage(
          model: model,
          tileProvider: FakeMapTileProvider(),
          mapController: mapController,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('map-marker-self')));
    await tester.pumpAndSettle();

    expect(find.text('drifty'), findsOneWidget);
    expect(find.text(strings.mapSelfLabel), findsOneWidget);
    expect(find.text('12.00000, 77.00000'), findsOneWidget);
    expect(find.text(strings.mapOpenChatAction), findsNothing);
    expect(find.text(strings.contactDetailsSection), findsNothing);
    expect(find.text(strings.mapCenterAction), findsOneWidget);
    expect(find.text(strings.copyAction), findsOneWidget);

    await tester.tap(find.text(strings.copyAction));
    await tester.pump();
    expect(copied, <String>['12.00000, 77.00000']);
    expect(find.text(strings.copiedToClipboard), findsOneWidget);

    await tester.tap(find.text(strings.mapCenterAction));
    await tester.pump();
    expect(mapController.camera.center.latitude, closeTo(12, 1e-5));
    expect(mapController.camera.center.longitude, closeTo(77, 1e-5));
    expect(mapController.camera.zoom, 14);
  });
}
