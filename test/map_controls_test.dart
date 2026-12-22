import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/map/field_layers.dart';
import 'package:meshbase/features/map/map_page.dart';
import 'package:meshbase/features/map/offline_region.dart';

import 'map_helpers.dart';

const String _key =
    '0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20';

Widget _app(MapPage page) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: page);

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
  ContactType type, {
  required int latE6,
  required int lonE6,
  DateTime? lastAdvert,
  String? name,
  String? key,
}) => ContactView(
  id: id,
  name: name ?? id,
  type: type,
  publicKeyHex: key ?? _key,
  latE6: latE6,
  lonE6: lonE6,
  lastAdvert: lastAdvert,
);

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

MapController _controller() {
  final controller = MapController();
  addTearDown(controller.dispose);
  return controller;
}

void main() {
  testWidgets('control rail zooms, fits visible markers and clamps zoom', (
    tester,
  ) async {
    final controller = _controller();
    final model = AppModel(
      contacts: <ContactView>[
        _contact('chat', ContactType.chat, latE6: -10000000, lonE6: -20000000),
        _contact(
          'repeater',
          ContactType.repeater,
          latE6: 10000000,
          lonE6: 20000000,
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

    expect(find.byKey(const ValueKey<String>('map-center-self')), findsNothing);
    final initialZoom = controller.camera.zoom;
    await tester.tap(find.byKey(const ValueKey<String>('map-zoom-in')));
    await tester.pump();
    expect(controller.camera.zoom, closeTo(initialZoom + 1, 1e-6));
    await tester.tap(find.byKey(const ValueKey<String>('map-zoom-out')));
    await tester.pump();
    expect(controller.camera.zoom, closeTo(initialZoom, 1e-6));

    controller.move(const LatLng(0, 0), 2);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('map-zoom-out')));
    await tester.pump();
    expect(controller.camera.zoom, 2);

    controller.move(const LatLng(0, 0), 18.7);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('map-zoom-in')));
    await tester.pump();
    expect(controller.camera.zoom, 19);
    await tester.tap(find.byKey(const ValueKey<String>('map-zoom-in')));
    await tester.pump();
    expect(controller.camera.zoom, 19);

    controller.move(const LatLng(60, 120), 2);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('map-fit-markers')));
    await tester.pump();
    expect(controller.camera.center.latitude, closeTo(0, 1e-4));
    expect(controller.camera.center.longitude, closeTo(0, 1e-4));
    expect(controller.camera.zoom, greaterThan(2));
    expect(controller.camera.zoom, lessThanOrEqualTo(16));
  });

  testWidgets('center-on-self appears only for a plausible self position', (
    tester,
  ) async {
    final controller = _controller();
    final model = AppModel(
      device: _selfDevice(),
      contacts: <ContactView>[
        _contact('chat', ContactType.chat, latE6: 1000000, lonE6: 2000000),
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
    expect(
      find.byKey(const ValueKey<String>('map-center-self')),
      findsOneWidget,
    );

    controller.move(const LatLng(0, 0), 5);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('map-center-self')));
    await tester.pump();
    expect(controller.camera.center.latitude, closeTo(12, 1e-5));
    expect(controller.camera.center.longitude, closeTo(77, 1e-5));
    expect(controller.camera.zoom, 14);

    controller.move(const LatLng(0, 0), 16);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('map-center-self')));
    await tester.pump();
    expect(controller.camera.center.latitude, closeTo(12, 1e-5));
    expect(controller.camera.center.longitude, closeTo(77, 1e-5));
    expect(controller.camera.zoom, 16);
  });

  testWidgets(
    'legend counts visible markers and every type toggle updates it',
    (tester) async {
      _phone(tester);
      final controller = _controller();
      final model = AppModel(
        device: _selfDevice(),
        contacts: <ContactView>[
          _contact('chat', ContactType.chat, latE6: 1000000, lonE6: 1000000),
          _contact(
            'repeater',
            ContactType.repeater,
            latE6: 2000000,
            lonE6: 2000000,
          ),
          _contact(
            'room',
            ContactType.roomServer,
            latE6: 3000000,
            lonE6: 3000000,
          ),
          _contact(
            'sensor',
            ContactType.sensor,
            latE6: 4000000,
            lonE6: 4000000,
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
      controller.move(const LatLng(2.5, 2.5), 15);
      await tester.pumpAndSettle();

      expect(find.text('5 shown'), findsOneWidget);
      expect(find.text('4 contacts · 1 self'), findsOneWidget);
      for (final label in <String>[
        'Chat 1',
        'Repeater 1',
        'Room server 1',
        'Sensor 1',
        'You 1',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      await tester.tap(find.byKey(const ValueKey<String>('map-filter-button')));
      await tester.pumpAndSettle();
      expect(find.text(strings.mapFiltersTooltip), findsOneWidget);
      expect(find.text(strings.mapFilterLastSeenHint), findsOneWidget);

      var expectedMarkers = 5;
      for (final kind in <String>['chat', 'repeater', 'roomServer', 'sensor']) {
        await tester.tap(find.byKey(ValueKey<String>('map-filter-type-$kind')));
        await tester.pumpAndSettle();
        expectedMarkers--;
        expect(mapMarkerLayerOf(tester).markers.length, expectedMarkers);
      }
      await tester.tap(find.byKey(const ValueKey<String>('map-filters-close')));
      await tester.pumpAndSettle();
      expect(find.text('1 shown'), findsOneWidget);
      expect(find.text('0 contacts · 1 self'), findsOneWidget);
      expect(find.text('You 1'), findsOneWidget);
      expect(find.text('Chat 1'), findsNothing);
      expect(find.text('Sensor 1'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('map-filter-button')),
          matching: find.text('4'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey<String>('map-filter-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('map-filters-clear')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('map-filters-close')));
      await tester.pumpAndSettle();
      expect(find.text('5 shown'), findsOneWidget);
      expect(find.text('4 contacts · 1 self'), findsOneWidget);
      expect(mapMarkerLayerOf(tester).markers.length, 5);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('map-filter-button')),
          matching: find.text('4'),
        ),
        findsNothing,
      );
    },
  );

  for (final (size, scale) in <(Size, double)>[
    (const Size(320, 480), 2),
    (const Size(640, 320), 2),
  ]) {
    testWidgets('legend and selected card keep controls clear and scroll at '
        '${size.width.toInt()}x${size.height.toInt()}, ${scale}x text', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final model = AppModel(
        device: _selfDevice(latE6: 1000000, lonE6: 2000000),
      );
      final name =
          'Very long repeater name on a narrow map with an important '
          'description and route ${'repeater ' * 20}';
      model.putContact(
        ContactView(
          id: 'long-marker',
          name: name,
          type: ContactType.repeater,
          publicKeyHex: 'a2700e82faa3b1c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7c8',
          latE6: 1000000,
          lonE6: 2000000,
          lastAdvert: DateTime(2026, 1, 1, 12, 34, 56),
          outPathLen: 2,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: MapPage(model: model, tileProvider: FakeMapTileProvider()),
        ),
      );
      await tester.pumpAndSettle();
      final legend = find.ancestor(
        of: find.text(strings.mapVisibleCount(2)),
        matching: find.byType(SingleChildScrollView),
      );
      expect(legend, findsOneWidget);
      expect(tester.getRect(legend).height, lessThanOrEqualTo(130));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final filter = find.byKey(const ValueKey<String>('map-filter-button'));
      final search = find.byKey(const ValueKey<String>('map-search-button'));
      final top = tester.getRect(legend);
      expect(top.right, lessThanOrEqualTo(tester.getRect(filter).left));
      expect(top.top, greaterThanOrEqualTo(56));
      expect(top.bottom, lessThanOrEqualTo(size.height));
      expect(top.overlaps(tester.getRect(search)), isFalse);
      expect(
        find.byKey(const ValueKey<String>('map-legend-scroll')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      final stack = mapMarkerLayerOf(tester).markers.single;
      expect(
        (stack.child as Semantics).properties.label,
        strings.mapStackSemantics(2),
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('map-stack-long-marker')),
      );
      await tester.pumpAndSettle();
      final chooser = find.byKey(
        const ValueKey<String>('map-stack-member-long-marker'),
      );
      await tester.ensureVisible(chooser);
      await tester.pumpAndSettle();
      await tester.tap(chooser);
      await tester.pumpAndSettle();
      expect(find.byKey(mapMarkerCardKey), findsOneWidget);
      final card = find.byKey(mapMarkerCardKey);
      expect(
        tester.getRect(find.text(name).first).height,
        greaterThan(60),
        reason: 'name wraps rather than truncating to two lines',
      );
      final scroll = find.ancestor(
        of: card,
        matching: find.byWidgetPredicate(
          (Widget w) => w is SingleChildScrollView,
        ),
      );
      expect(scroll, findsOneWidget);
      final position = tester
          .state<ScrollableState>(
            find.descendant(of: scroll, matching: find.byType(Scrollable)),
          )
          .position;
      expect(position.maxScrollExtent, greaterThan(0));
      final bounds = tester.getRect(scroll);
      expect(bounds.left, greaterThanOrEqualTo(MeshbaseSpace.md - 0.01));
      expect(
        bounds.right,
        lessThanOrEqualTo(size.width - MeshbaseSpace.md + 0.01),
      );
      expect(
        find.descendant(of: card, matching: find.text(name)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.byType(TextButton)),
        findsWidgets,
      );
      await tester.drag(scroll, const Offset(0, -120));
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(0));
    });
  }

  testWidgets(
    'last-seen filter hides old and missing contacts, all-time restores',
    (tester) async {
      _phone(tester);
      final controller = _controller();
      final now = DateTime.now();
      final model = AppModel(
        contacts: <ContactView>[
          _contact(
            'chat',
            ContactType.chat,
            latE6: 1000000,
            lonE6: 1000000,
            lastAdvert: now.subtract(const Duration(minutes: 30)),
          ),
          _contact(
            'repeater',
            ContactType.repeater,
            latE6: 2000000,
            lonE6: 2000000,
            lastAdvert: now.subtract(const Duration(hours: 48)),
          ),
          _contact(
            'sensor',
            ContactType.sensor,
            latE6: 3000000,
            lonE6: 3000000,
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
      controller.move(const LatLng(2, 2), 15);
      await tester.pumpAndSettle();
      expect(find.text('3 shown'), findsOneWidget);
      expect(find.text('Sensor 1'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('map-filter-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('map-filter-age-24')));
      await tester.pumpAndSettle();
      expect(mapMarkerLayerOf(tester).markers.length, 1);
      await tester.tap(find.byKey(const ValueKey<String>('map-filters-close')));
      await tester.pumpAndSettle();
      expect(find.text('1 shown'), findsOneWidget);
      expect(find.text('1 contact · 0 self'), findsOneWidget);
      expect(find.text('Chat 1'), findsOneWidget);
      expect(find.text('Repeater 1'), findsNothing);
      expect(find.text('Sensor 1'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('map-filter-button')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey<String>('map-filter-button')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('map-filter-age-168')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('map-filters-close')));
      await tester.pumpAndSettle();
      expect(find.text('2 shown'), findsOneWidget);
      expect(find.text('2 contacts · 0 self'), findsOneWidget);
      expect(find.text('Repeater 1'), findsOneWidget);
      expect(find.text('Sensor 1'), findsNothing);

      await tester.tap(find.byKey(const ValueKey<String>('map-filter-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('map-filter-age-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('map-filters-close')));
      await tester.pumpAndSettle();
      expect(find.text('3 shown'), findsOneWidget);
      expect(find.text('3 contacts · 0 self'), findsOneWidget);
      expect(find.text('Sensor 1'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('map-filter-button')),
          matching: find.text('1'),
        ),
        findsNothing,
      );
    },
  );

  testWidgets('empty-after-filter state clears filters and restores markers', (
    tester,
  ) async {
    _phone(tester);
    final controller = _controller();
    final model = AppModel(
      contacts: <ContactView>[
        _contact('chat', ContactType.chat, latE6: 1000000, lonE6: 1000000),
        _contact(
          'repeater',
          ContactType.repeater,
          latE6: 2000000,
          lonE6: 2000000,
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
    controller.move(const LatLng(1.5, 1.5), 15);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('map-filter-button')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('map-filter-type-chat')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('map-filter-type-repeater')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('map-filters-close')));
    await tester.pumpAndSettle();

    expect(mapMarkerLayerOf(tester).markers, isEmpty);
    expect(find.text(strings.mapFilteredEmptyTitle), findsOneWidget);
    expect(find.text(strings.mapFilteredEmptyBody), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('map-filtered-clear')),
      findsOneWidget,
    );
    expect(find.text(strings.mapEmptyTitle), findsNothing);
    expect(find.byKey(const ValueKey<String>('map-fit-markers')), findsNothing);
    expect(find.text('0 shown'), findsOneWidget);
    expect(find.text('0 contacts · 0 self'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('map-filtered-clear')));
    await tester.pumpAndSettle();
    expect(find.text(strings.mapFilteredEmptyTitle), findsNothing);
    expect(find.text('2 shown'), findsOneWidget);
    expect(find.text('2 contacts · 0 self'), findsOneWidget);
    expect(find.text('Chat 1'), findsOneWidget);
    expect(find.text('Repeater 1'), findsOneWidget);
    expect(mapMarkerLayerOf(tester).markers.length, 2);
  });

  testWidgets('search finds a node and centers/opens its marker', (
    tester,
  ) async {
    _phone(tester);
    final controller = _controller();
    final model = AppModel(
      contacts: <ContactView>[
        _contact(
          'Alice',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 2000000,
          name: 'Alice',
          key: 'aa11${'0' * 60}',
        ),
        _contact(
          'Alicia',
          ContactType.chat,
          latE6: 0,
          lonE6: 0,
          name: 'Alicia',
          key: 'bb22${'0' * 60}',
        ),
        _contact(
          'Bob',
          ContactType.repeater,
          latE6: 3000000,
          lonE6: 4000000,
          name: 'Bob',
          key: 'cc33${'0' * 60}',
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
    await tester.tap(find.byKey(const ValueKey<String>('map-search-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('map-search-field')),
      'alice',
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('map-search-result-Alice')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('map-search-result-Alice')),
    );
    await tester.pumpAndSettle();
    expect(find.text(strings.mapOpenChatAction), findsOneWidget);
    expect(controller.camera.center.latitude, closeTo(1, 1e-5));
    expect(controller.camera.center.longitude, closeTo(2, 1e-5));
    expect(controller.camera.zoom, 14);

    await tester.tap(find.byTooltip(strings.closeAction).first);
    await tester.pumpAndSettle();
    expect(find.text(strings.mapOpenChatAction), findsNothing);
    await tester.tap(find.byKey(const ValueKey<String>('map-search-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('map-search-field')),
      'alicia',
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('map-search-result-Alicia')),
      findsOneWidget,
    );
    expect(find.text(strings.mapSearchNoLocation), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey<String>('map-search-result-Alicia')),
    );
    await tester.pumpAndSettle();
    expect(find.text(strings.mapOpenChatAction), findsNothing);
  });

  testWidgets(
    'applied-filter bar lists active filters and removes one at a time',
    (tester) async {
      _phone(tester);
      final controller = _controller();
      final model = AppModel(
        contacts: <ContactView>[
          _contact(
            'Alice',
            ContactType.chat,
            latE6: 1000000,
            lonE6: 2000000,
            name: 'Alice',
            key: 'aa11${'0' * 60}',
            lastAdvert: DateTime.now().subtract(const Duration(minutes: 10)),
          ),
          _contact(
            'Bob',
            ContactType.repeater,
            latE6: 3000000,
            lonE6: 4000000,
            name: 'Bob',
            key: 'bb22${'0' * 60}',
            lastAdvert: DateTime.now().subtract(const Duration(minutes: 10)),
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
      expect(
        find.byKey(const ValueKey<String>('map-applied-filters')),
        findsNothing,
      );

      await tester.tap(find.byKey(const ValueKey<String>('map-filter-button')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('map-filter-type-repeater')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('map-filter-age-24')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('map-filters-close')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('map-applied-filters')),
        findsOneWidget,
      );
      expect(find.text(strings.mapAppliedFiltersLabel), findsOneWidget);
      final repeaterChip = find.byKey(
        const ValueKey<String>('map-applied-filter-kind-repeater'),
      );
      final ageChip = find.byKey(
        const ValueKey<String>('map-applied-filter-age'),
      );
      expect(repeaterChip, findsOneWidget);
      expect(ageChip, findsOneWidget);

      // Remove only the disabled type; the age window stays applied.
      await tester.tap(
        find.descendant(of: repeaterChip, matching: find.byIcon(Icons.close)),
      );
      await tester.pumpAndSettle();
      // Removing the Repeater filter brings its nodes back; the age window
      // still hides nothing else since both advertised recently.
      expect(repeaterChip, findsNothing);
      expect(ageChip, findsOneWidget);
      expect(find.text('2 shown'), findsOneWidget);

      await tester.tap(
        find.descendant(of: ageChip, matching: find.byIcon(Icons.close)),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('map-applied-filters')),
        findsNothing,
      );
      expect(find.text('2 shown'), findsOneWidget);
    },
  );

  testWidgets('key-prefix field requests a search action on the keyboard', (
    tester,
  ) async {
    _phone(tester);
    final controller = _controller();
    await tester.pumpWidget(
      _app(
        MapPage(
          model: AppModel(
            contacts: <ContactView>[
              _contact(
                'Alice',
                ContactType.chat,
                latE6: 1000000,
                lonE6: 2000000,
              ),
            ],
          ),
          tileProvider: FakeMapTileProvider(),
          mapController: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('map-filter-button')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('map-filter-keyprefix-enabled')),
    );
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey<String>('map-filter-keyprefix-field')),
    );
    expect(field.textInputAction, TextInputAction.search);
    expect(field.autocorrect, isFalse);
  });

  testWidgets('key-prefix filter validates, filters, counts and clears', (
    tester,
  ) async {
    _phone(tester);
    final controller = _controller();
    final model = AppModel(
      contacts: <ContactView>[
        _contact(
          'Alice',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 2000000,
          name: 'Alice',
          key: 'aa11${'0' * 60}',
        ),
        _contact(
          'Bob',
          ContactType.repeater,
          latE6: 3000000,
          lonE6: 4000000,
          name: 'Bob',
          key: 'bb22${'0' * 60}',
        ),
        _contact(
          'Carol',
          ContactType.sensor,
          latE6: 5000000,
          lonE6: 6000000,
          name: 'Carol',
          key: 'cc33${'0' * 60}',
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
    controller.move(const LatLng(3, 4), 15);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('map-filter-button')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('map-filter-keyprefix-enabled')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('map-filter-keyprefix-field')),
      'zz',
    );
    await tester.pumpAndSettle();
    expect(find.text(strings.mapFilterKeyPrefixInvalid), findsOneWidget);
    final prefix = find.byKey(
      const ValueKey<String>('map-filter-keyprefix-field'),
    );
    final enabled = find.byKey(
      const ValueKey<String>('map-filter-keyprefix-enabled'),
    );
    expect(
      tester.getTopLeft(prefix).dy - tester.getBottomLeft(enabled).dy,
      greaterThanOrEqualTo(12),
    );
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tester.ensureVisible(prefix);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(prefix).dy,
      lessThanOrEqualTo(
        tester.view.physicalSize.height / tester.view.devicePixelRatio - 260,
      ),
    );
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(mapMarkerLayerOf(tester).markers.length, 3);
    await tester.enterText(
      find.byKey(const ValueKey<String>('map-filter-keyprefix-field')),
      'aa11',
    );
    await tester.pumpAndSettle();
    expect(mapMarkerLayerOf(tester).markers.length, 1);
    await tester.tap(find.byKey(const ValueKey<String>('map-filters-close')));
    await tester.pumpAndSettle();
    expect(find.text('1 shown'), findsOneWidget);
    expect(find.text('Chat 1'), findsOneWidget);
    expect(find.text('Repeater 1'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('map-filter-button')),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey<String>('map-filter-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('map-filters-clear')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey<String>('map-filter-keyprefix-field')),
          )
          .controller!
          .text,
      isEmpty,
    );
    await tester.tap(find.byKey(const ValueKey<String>('map-filters-close')));
    await tester.pumpAndSettle();
    expect(find.text('3 shown'), findsOneWidget);
  });

  testWidgets('map label pills hug short text and cap long text at 140 dp', (
    tester,
  ) async {
    _phone(tester);
    final controller = _controller();
    final model = AppModel(
      device: _selfDevice(),
      contacts: <ContactView>[
        _contact(
          'long',
          ContactType.chat,
          latE6: 12010000,
          lonE6: 77010000,
          name: 'A long repeater name that is clearly wider than the You pill',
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
    controller.move(const LatLng(12.005, 77.005), 15);
    await tester.pumpAndSettle();

    Finder pill(String id) => find.descendant(
      of: find.byKey(ValueKey<String>('map-label-$id')),
      matching: find.byType(Container),
    );
    expect(pill('self'), findsOneWidget);
    expect(pill('long'), findsOneWidget);
    final shortWidth = tester.getSize(pill('self')).width;
    final longWidth = tester.getSize(pill('long')).width;
    expect(longWidth, 140);
    expect(shortWidth, lessThan(80));
    expect(longWidth - shortWidth, greaterThan(40));
  });

  testWidgets('legend count and contact summary keep a visible gap', (
    tester,
  ) async {
    final controller = _controller();
    final model = AppModel(
      device: _selfDevice(),
      contacts: <ContactView>[
        _contact('chat', ContactType.chat, latE6: 1000000, lonE6: 1000000),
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
    final shown = tester.getRect(find.text('2 shown'));
    final detail = tester.getRect(find.text('1 contact · 1 self'));
    expect((detail.center.dy - shown.center.dy).abs(), lessThan(4));
    expect(detail.left - shown.right, greaterThanOrEqualTo(MeshbaseSpace.xs));
  });

  testWidgets(
    'floating controls share one tile style and mark only active controls',
    (tester) async {
      _phone(tester);
      final controller = _controller();
      final model = AppModel(
        device: _selfDevice(),
        contacts: <ContactView>[
          _contact('chat', ContactType.chat, latE6: 1000000, lonE6: 1000000),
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
      const palette = MeshbasePalette.dark;
      ButtonStyle styleOf(String key) =>
          tester.widget<IconButton>(find.byKey(ValueKey<String>(key))).style!;
      Color? foregroundOf(String key) =>
          styleOf(key).foregroundColor!.resolve(<WidgetState>{});

      const controls = <String>[
        'map-filter-button',
        'map-search-button',
        'map-offline-button',
        'map-layers-button',
        'map-zoom-in',
        'map-zoom-out',
        'map-fit-markers',
        'map-center-self',
        'map-my-location',
      ];
      for (final key in controls) {
        final finder = find.byKey(ValueKey<String>(key));
        expect(finder, findsOneWidget, reason: key);
        final style = styleOf(key);
        expect(
          style.backgroundColor!.resolve(<WidgetState>{}),
          palette.surface,
          reason: key,
        );
        expect(foregroundOf(key), palette.textPrimary, reason: key);
        expect(style.elevation!.resolve(<WidgetState>{}), 4, reason: key);
        final shape =
            style.shape!.resolve(<WidgetState>{})! as RoundedRectangleBorder;
        expect(
          shape.borderRadius,
          BorderRadius.circular(MeshbaseRadius.md),
          reason: key,
        );
        expect(
          style.fixedSize!.resolve(<WidgetState>{}),
          const Size.square(MeshbaseTarget.minSize),
          reason: key,
        );
        expect(
          tester.getSize(finder),
          const Size.square(MeshbaseTarget.minSize),
          reason: key,
        );
      }

      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('map-center-self')),
          matching: find.byIcon(Icons.settings_input_antenna),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('map-center-self')),
          matching: find.byIcon(Icons.my_location),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('map-my-location')),
          matching: find.byIcon(Icons.my_location),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip(strings.mapCenterOnSelfTooltip), findsOneWidget);
      expect(find.byTooltip(strings.mapGoToMyLocationTooltip), findsOneWidget);
      expect(strings.mapCenterOnSelfTooltip.toLowerCase(), contains('radio'));
      expect(strings.mapGoToMyLocationTooltip.toLowerCase(), contains('phone'));

      await tester.tap(find.byKey(const ValueKey<String>('map-filter-button')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('map-filter-type-repeater')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('map-filters-close')));
      await tester.pumpAndSettle();
      expect(foregroundOf('map-filter-button'), palette.accent);

      await tester.tap(find.byKey(const ValueKey<String>('map-search-button')));
      await tester.pumpAndSettle();
      expect(foregroundOf('map-search-button'), palette.accent);
      await tester.tap(find.byKey(const ValueKey<String>('map-search-close')));
      await tester.pumpAndSettle();
      expect(foregroundOf('map-search-button'), palette.textPrimary);

      await tester.tap(find.byKey(const ValueKey<String>('map-layers-button')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(
          SwitchListTile,
          strings.fieldLayersSharedCoordinates,
        ),
      );
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(FieldLayers))).pop();
      await tester.pumpAndSettle();
      expect(foregroundOf('map-layers-button'), palette.accent);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('map-layers-button')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('an offline region makes the offline control accent', (
    tester,
  ) async {
    _phone(tester);
    final controller = _controller();
    final model = AppModel(device: _selfDevice());
    await tester.pumpWidget(
      _app(
        MapPage(
          model: model,
          tileProvider: FakeMapTileProvider(),
          mapController: controller,
          region: (
            data: const FieldRegion(<List<LatLng>>[
              <LatLng>[LatLng(12, 77), LatLng(12.01, 77.01)],
            ], <(LatLng, String)>[]),
            info: (id: 1, name: 'Offline', credit: '© Test', bytes: 1),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey<String>('map-offline-button'));
    expect(button, findsOneWidget);
    final style = tester.widget<IconButton>(button).style!;
    expect(
      style.foregroundColor!.resolve(<WidgetState>{}),
      MeshbasePalette.dark.accent,
    );
    expect(
      find.descendant(
        of: button,
        matching: find.byIcon(Icons.offline_pin_outlined),
      ),
      findsOneWidget,
    );
  });
}
