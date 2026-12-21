import 'package:flutter/gestures.dart' show HitTestResult;
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/map/map_declutter.dart';
import 'package:meshbase/features/map/map_page.dart';

import 'map_helpers.dart';

const String _key =
    '0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20';

String _hex(String prefix) => prefix.padRight(64, '0');

Widget _app(MapPage page) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: page);

RadioDevice _selfDevice({
  int latE6 = 0,
  int lonE6 = 0,
  String nodeName = 'drifty',
  int pathHashMode = 0,
}) => RadioDevice(
  name: 'Heltec V3',
  firmware: 'v1.19.0',
  nodeName: nodeName,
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
  pathHashMode: pathHashMode,
  latE6: latE6,
  lonE6: lonE6,
);

ContactView _contact(
  String id,
  String name,
  ContactType type, {
  required int latE6,
  required int lonE6,
  String? key,
}) => ContactView(
  id: id,
  name: name,
  type: type,
  publicKeyHex: key ?? _key,
  latE6: latE6,
  lonE6: lonE6,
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

Future<void> _moveCamera(
  WidgetTester tester,
  MapController controller,
  LatLng center,
  double zoom,
) async {
  controller.move(center, zoom);
  await tester.pumpAndSettle();
}

MarkerLayer _labelLayer(WidgetTester tester) =>
    tester.widget<MarkerLayer>(find.byKey(mapLabelLayerKey));

Marker _labelMarker(WidgetTester tester, String id) => _labelLayer(tester)
    .markers
    .firstWhere(
      (Marker marker) => marker.child.key == ValueKey<String>('map-label-$id'),
    );

String _labelText(WidgetTester tester, String id) => tester
    .widget<Text>(
      find.descendant(
        of: find.byKey(ValueKey<String>('map-label-$id')),
        matching: find.byType(Text),
      ),
    )
    .data!;

bool _lastMarkerHasKey(WidgetTester tester, String key) {
  final layer = mapMarkerLayerOf(tester);
  return find
      .descendant(
        of: find.byWidget(layer.markers.last.child),
        matching: find.byKey(ValueKey<String>(key)),
      )
      .evaluate()
      .isNotEmpty;
}

Color _markerBorderColor(WidgetTester tester, String id) {
  final container = tester.widget<Container>(
    find.byKey(ValueKey<String>('map-marker-$id')),
  );
  final decoration = container.decoration! as BoxDecoration;
  return (decoration.border! as Border).top.color;
}

Color _stackBorderColor(WidgetTester tester, Key stackKey) {
  final container = tester.widget<Container>(find.byKey(stackKey));
  final decoration = container.decoration! as BoxDecoration;
  return (decoration.border! as Border).top.color;
}

ValueKey<String> _clusterKey(LatLng point, double bucketZoom) => ValueKey(
  'map-cluster-${mapGridCellKey(point, mapGridCellDegrees(bucketZoom))}',
);

ValueKey<String> _stackKey(String anchorId) =>
    ValueKey<String>('map-stack-$anchorId');

void main() {
  testWidgets('clusters below bucket 12.5 and expands contacts at 12.5', (
    tester,
  ) async {
    _phone(tester);
    final controller = _controller();
    final model = AppModel(
      contacts: <ContactView>[
        _contact(
          'a',
          'Alice',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 2000000,
          key: _hex('aa11'),
        ),
        _contact(
          'b',
          'Bob',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 2012000,
          key: _hex('bb22'),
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
    const center = LatLng(1.0, 2.006);

    await _moveCamera(tester, controller, center, 12.24);
    expect(controller.camera.zoom, 12.24);
    // Raw 12.24 buckets to 12.0, below the 12.5 cluster-off bucket.
    final clusterKey = _clusterKey(const LatLng(1.0, 2.0), 12.0);
    expect(find.byKey(clusterKey), findsOneWidget);
    expect(
      find.bySemanticsLabel(strings.mapClusterSemantics(2)),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey<String>('map-marker-a')), findsNothing);
    expect(find.byKey(const ValueKey<String>('map-marker-b')), findsNothing);
    expect(find.text('2 shown'), findsOneWidget);
    expect(find.byKey(mapLabelLayerKey), findsNothing);

    // Raw 12.25 buckets to 12.5: the contacts expand individually.
    await _moveCamera(tester, controller, center, 12.25);
    expect(find.byKey(clusterKey), findsNothing);
    expect(find.byKey(const ValueKey<String>('map-marker-a')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('map-marker-b')), findsOneWidget);
    expect(mapMarkerLayerOf(tester).markers, hasLength(2));
    expect(find.byKey(mapLabelLayerKey), findsNothing);

    // Still expanded just below the raw 12.5 value, because the bucket is 12.5.
    await _moveCamera(tester, controller, center, 12.49);
    expect(find.byKey(clusterKey), findsNothing);
    expect(mapMarkerLayerOf(tester).markers, hasLength(2));

    // Moving back out re-clusters live through the controller.
    await _moveCamera(tester, controller, center, 12.24);
    expect(find.byKey(clusterKey), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('map-marker-a')), findsNothing);
  });

  testWidgets('cluster tap fits member bounds with 72 padding and expands', (
    tester,
  ) async {
    _phone(tester);
    final controller = _controller();
    final model = AppModel(
      contacts: <ContactView>[
        _contact(
          'a',
          'A',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 2000000,
          key: _hex('aa'),
        ),
        _contact(
          'b',
          'B',
          ContactType.chat,
          latE6: 1020000,
          lonE6: 2020000,
          key: _hex('bb'),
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
    await _moveCamera(tester, controller, const LatLng(1.01, 2.01), 6.0);

    final clusterKey = _clusterKey(const LatLng(1.0, 2.0), 6.0);
    expect(find.byKey(clusterKey), findsOneWidget);
    final bounds = LatLngBounds(
      const LatLng(1.0, 2.0),
      const LatLng(1.02, 2.02),
    );
    final expected = CameraFit.bounds(
      bounds: bounds,
      padding: const EdgeInsets.all(72),
      maxZoom: 16,
    ).fit(controller.camera);

    await tester.tap(find.byKey(clusterKey));
    await tester.pumpAndSettle();

    expect(
      controller.camera.center.latitude,
      closeTo(expected.center.latitude, 1e-6),
    );
    expect(
      controller.camera.center.longitude,
      closeTo(expected.center.longitude, 1e-6),
    );
    expect(controller.camera.zoom, closeTo(expected.zoom, 1e-6));
    expect(controller.camera.zoom, greaterThan(12.5));
    expect(controller.camera.zoom, lessThan(16));
    expect(find.byKey(clusterKey), findsNothing);
    expect(find.byKey(const ValueKey<String>('map-marker-a')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('map-marker-b')), findsOneWidget);
    expect(mapMarkerLayerOf(tester).markers, hasLength(2));
  });

  testWidgets(
    'a cluster keeps its 44px circle in a 48dp tappable target that zooms in',
    (tester) async {
      _phone(tester);
      final controller = _controller();
      final model = AppModel(
        contacts: <ContactView>[
          _contact(
            'a',
            'A',
            ContactType.chat,
            latE6: 1000000,
            lonE6: 2000000,
            key: _hex('aa'),
          ),
          _contact(
            'b',
            'B',
            ContactType.chat,
            latE6: 1020000,
            lonE6: 2020000,
            key: _hex('bb'),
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
      await _moveCamera(tester, controller, const LatLng(1.01, 2.01), 6.0);

      // Declutter overlap geometry stays separate from the touch target.
      expect(kMapClusterHitboxPx, 46);
      expect(kMapClusterCirclePx, 44);
      expect(kMapClusterTargetSize, 48);
      final clusterKey = _clusterKey(const LatLng(1.0, 2.0), 6.0);
      final circle = find.byKey(clusterKey);
      expect(circle, findsOneWidget);
      final hitbox = find
          .ancestor(of: circle, matching: find.byType(GestureDetector))
          .first;
      final hitRect = tester.getRect(hitbox);
      final circleRect = tester.getRect(circle);
      expect(circleRect.size, const Size(44, 44));
      expect(hitRect.size, const Size(48, 48));
      expect(hitRect.center, circleRect.center);

      // The cluster is its own button node labeled with the count.
      final semantics = tester.ensureSemantics();
      expect(
        tester.getSemantics(
          find.bySemanticsLabel(strings.mapClusterSemantics(2)),
        ),
        isSemantics(
          label: strings.mapClusterSemantics(2),
          isButton: true,
          hasTapAction: true,
        ),
      );
      semantics.dispose();

      // The outer 2px ring of the 48dp target is hit-testable: the host
      // hit-test at the hitbox margin (outside the 44px painted circle)
      // reaches the cluster's own 48x48 tap region.
      final binding = tester.binding;
      final margin = hitRect.topLeft + const Offset(1, 1);
      final result = HitTestResult();
      binding.hitTestInView(
        result,
        margin,
        binding.platformDispatcher.views.first.viewId,
      );
      // The target's 48x48 semantics/tap handler render object accepts the
      // hit-test; its size is independent of the 44px painted circle.
      RenderSemanticsGestureHandler? handler;
      for (final entry in result.path) {
        final target = entry.target;
        if (target is RenderSemanticsGestureHandler) {
          handler ??= target;
          break;
        }
      }
      expect(handler, isNotNull);
      expect(handler!.size, const Size(48, 48));
      expect(handler.localToGlobal(Offset.zero), hitRect.topLeft);
      expect(handler.onTap, isNotNull);

      // Boundary: still inside the 48dp target, outside the 44px circle.
      await tester.tapAt(margin);
      await tester.pumpAndSettle();
      expect(controller.camera.zoom, greaterThan(12.5));
      expect(circle, findsNothing);
    },
  );

  testWidgets('cluster tap caps at maxZoom 16 and coincident contacts stack', (
    tester,
  ) async {
    _phone(tester);
    final controller = _controller();
    final model = AppModel(
      contacts: <ContactView>[
        _contact(
          'a',
          'A',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 2000000,
          key: _hex('aa'),
        ),
        _contact(
          'b',
          'B',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 2000000,
          key: _hex('bb'),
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
    await _moveCamera(tester, controller, const LatLng(1, 2), 8.0);

    final clusterKey = _clusterKey(const LatLng(1, 2), 8.0);
    expect(find.byKey(clusterKey), findsOneWidget);
    final expected = CameraFit.bounds(
      bounds: LatLngBounds(const LatLng(1, 2), const LatLng(1, 2)),
      padding: const EdgeInsets.all(72),
      maxZoom: 16,
    ).fit(controller.camera);
    expect(expected.zoom, 16);

    await tester.tap(find.byKey(clusterKey));
    await tester.pumpAndSettle();

    expect(controller.camera.zoom, closeTo(16, 1e-6));
    expect(controller.camera.center.latitude, closeTo(1, 1e-6));
    expect(controller.camera.center.longitude, closeTo(2, 1e-6));
    expect(find.byKey(clusterKey), findsNothing);
    expect(find.byKey(_stackKey('a')), findsOneWidget);
    expect(find.bySemanticsLabel(strings.mapStackSemantics(2)), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('map-marker-a')), findsNothing);
    expect(find.byKey(const ValueKey<String>('map-marker-b')), findsNothing);
  });

  testWidgets(
    'overlap-prefix collisions highlight repeaters/rooms and prefix labels',
    (tester) async {
      _phone(tester);
      final controller = _controller();
      final model = AppModel(
        // pathHashMode 1 means a 2-byte (4 hex character) prefix. The default
        // 0,0 device position is implausible, so no self marker is plotted.
        device: _selfDevice(pathHashMode: 1),
        contacts: <ContactView>[
          _contact(
            'r1',
            'Repeater one',
            ContactType.repeater,
            latE6: 1995000,
            lonE6: 1995000,
            key: _hex('ab12cd'),
          ),
          _contact(
            'room1',
            'Room one',
            ContactType.roomServer,
            latE6: 2005000,
            lonE6: 2005000,
            key: _hex('AB1299'),
          ),
          _contact(
            'chat1',
            'Chat one',
            ContactType.chat,
            latE6: 2000000,
            lonE6: 2000000,
            key: _hex('ab12cd'),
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
      await _moveCamera(tester, controller, const LatLng(2, 2), 15.0);

      // All three markers are individual and labelled at raw zoom 15.
      expect(_labelText(tester, 'r1'), 'ab12:Repeater one');
      expect(_labelText(tester, 'room1'), 'ab12:Room one');
      expect(_labelText(tester, 'chat1'), 'Chat one');
      expect(_markerBorderColor(tester, 'r1'), MeshbasePalette.dark.warning);
      expect(_markerBorderColor(tester, 'room1'), MeshbasePalette.dark.warning);
      expect(
        _markerBorderColor(tester, 'chat1'),
        MeshbasePalette.dark.textPrimary,
      );
      expect(find.bySemanticsLabel('Repeater one, Repeater'), findsOneWidget);
      expect(find.bySemanticsLabel('Room one, Room server'), findsOneWidget);
      expect(find.bySemanticsLabel('Chat one, Chat'), findsOneWidget);
      expect(find.bySemanticsLabel('ab12:Repeater one'), findsNothing);

      // A live radio change to 3-byte prefixes removes the collision.
      model.updateDevice(_selfDevice(pathHashMode: 2));
      await tester.pumpAndSettle();
      expect(_labelText(tester, 'r1'), 'Repeater one');
      expect(_labelText(tester, 'room1'), 'Room one');
      expect(
        _markerBorderColor(tester, 'r1'),
        MeshbasePalette.dark.textPrimary,
      );
      expect(
        _markerBorderColor(tester, 'room1'),
        MeshbasePalette.dark.textPrimary,
      );
    },
  );

  testWidgets('chooser rows include name, type, age and source', (
    tester,
  ) async {
    _phone(tester);
    final controller = _controller();
    final now = DateTime.now();
    final model = AppModel(
      contacts: <ContactView>[
        ContactView(
          id: 'a',
          name: 'Alice',
          type: ContactType.chat,
          publicKeyHex: _hex('aa11'),
          latE6: 1000000,
          lonE6: 2000000,
          // Minutes, not hours: "3h ago" needs the advert to be on the same
          // calendar day, so this fixture failed between 00:00 and 03:00.
          lastAdvert: now.subtract(const Duration(minutes: 30)),
        ),
        ContactView(
          id: 'b',
          name: 'Bob',
          type: ContactType.repeater,
          publicKeyHex: _hex('bb22'),
          latE6: 1000000,
          lonE6: 2000000,
          outPathLen: 0,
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
    await _moveCamera(tester, controller, const LatLng(1, 2), 15.0);
    await tester.tap(find.byKey(_stackKey('a')));
    await tester.pumpAndSettle();

    final alice = find.byKey(const ValueKey<String>('map-stack-member-a'));
    expect(find.descendant(of: alice, matching: find.text('Alice')), findsOne);
    // The row's identity line is one ellipsized subtitle so it stays bounded
    // on narrow screens at large text scales.
    String identityOf(Finder row) {
      final texts = tester
          .widgetList<Text>(
            find.descendant(of: row, matching: find.byType(Text)),
          )
          .toList();
      return texts.last.data!;
    }

    expect(identityOf(alice), contains('Chat'));
    expect(identityOf(alice), contains('30m ago'));
    expect(identityOf(alice), contains('Flood'));
    expect(identityOf(alice), contains('·'));
    final bob = find.byKey(const ValueKey<String>('map-stack-member-b'));
    expect(identityOf(bob), contains('Repeater'));
    expect(identityOf(bob), contains('Direct'));
  });

  testWidgets(
    'coincident contacts form a stack whose chooser reaches every member',
    (tester) async {
      _phone(tester);
      final controller = _controller();
      final model = AppModel(
        contacts: <ContactView>[
          _contact(
            'a',
            'Alice',
            ContactType.chat,
            latE6: 1000000,
            lonE6: 2000000,
            key: _hex('aa11'),
          ),
          _contact(
            'b',
            'Bob',
            ContactType.repeater,
            latE6: 1000000,
            lonE6: 2000000,
            key: _hex('bb22'),
          ),
          _contact(
            'c',
            'Carol',
            ContactType.roomServer,
            latE6: 1000000,
            lonE6: 2000000,
            key: _hex('cc33'),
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
      await _moveCamera(tester, controller, const LatLng(1, 2), 15.0);

      final stackKey = _stackKey('a');
      expect(find.byKey(stackKey), findsOneWidget);
      expect(
        find.bySemanticsLabel(strings.mapStackSemantics(3)),
        findsOneWidget,
      );
      expect(mapMarkerLayerOf(tester).markers, hasLength(1));
      expect(find.byKey(const ValueKey<String>('map-marker-a')), findsNothing);
      expect(find.byKey(const ValueKey<String>('map-marker-b')), findsNothing);
      expect(find.byKey(const ValueKey<String>('map-marker-c')), findsNothing);

      final members =
          <({String id, String name, String typeLabel, IconData icon})>[
            (id: 'a', name: 'Alice', typeLabel: 'Chat', icon: Icons.person),
            (id: 'b', name: 'Bob', typeLabel: 'Repeater', icon: Icons.router),
            (
              id: 'c',
              name: 'Carol',
              typeLabel: 'Room server',
              icon: Icons.meeting_room,
            ),
          ];

      for (final member in members) {
        await tester.tap(find.byKey(stackKey));
        await tester.pumpAndSettle();
        expect(find.text(strings.mapStackChooserTitle(3)), findsOneWidget);
        expect(find.text(strings.mapStackChooserHint), findsOneWidget);
        expect(find.byKey(mapMarkerCardKey), findsNothing);

        for (final listed in members) {
          final row = find.byKey(
            ValueKey<String>('map-stack-member-${listed.id}'),
          );
          expect(row, findsOneWidget);
          expect(
            find.descendant(of: row, matching: find.text(listed.name)),
            findsOneWidget,
          );
          expect(
            tester
                .widget<Text>(
                  find.descendant(of: row, matching: find.byType(Text)).last,
                )
                .data,
            contains(listed.typeLabel),
          );
          expect(
            find.descendant(of: row, matching: find.byIcon(listed.icon)),
            findsOneWidget,
          );
        }

        await tester.tap(
          find.byKey(ValueKey<String>('map-stack-member-${member.id}')),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(mapMarkerCardKey), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(mapMarkerCardKey),
            matching: find.text(member.name),
          ),
          findsOneWidget,
        );
        expect(find.text(strings.mapStackChooserTitle(3)), findsNothing);
        // High zoom keeps every member, including the selected one, inside
        // the stack so no remaining member is hidden underneath it.
        expect(
          find.bySemanticsLabel(strings.mapStackSemantics(3)),
          findsOneWidget,
        );
        expect(find.byKey(stackKey), findsOneWidget);
        expect(
          find.byKey(ValueKey<String>('map-marker-${member.id}')),
          findsNothing,
        );
        expect(mapMarkerLayerOf(tester).markers, hasLength(1));
        expect(
          _stackBorderColor(tester, stackKey),
          MeshbasePalette.dark.accent,
        );

        // While the card obscures the stack on this small viewport, its
        // rebuilt accessibility action still opens the chooser for every member.
        final stackTrigger = mapMarkerLayerOf(tester).markers.single.child;
        ((stackTrigger as Semantics).child! as GestureDetector).onTap!();
        await tester.pumpAndSettle();
        expect(find.text(strings.mapStackChooserTitle(3)), findsOneWidget);
        for (final listed in members) {
          expect(
            find.byKey(ValueKey<String>('map-stack-member-${listed.id}')),
            findsOneWidget,
          );
        }
        await tester.tap(
          find.byKey(ValueKey<String>('map-stack-member-${member.id}')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(mapMarkerCardKey), findsOneWidget);

        await tester.tap(find.byTooltip(strings.closeAction));
        await tester.pumpAndSettle();
        expect(find.byKey(mapMarkerCardKey), findsNothing);
        expect(
          find.bySemanticsLabel(strings.mapStackSemantics(3)),
          findsOneWidget,
        );
        expect(
          find.byKey(ValueKey<String>('map-marker-${member.id}')),
          findsNothing,
        );
        expect(mapMarkerLayerOf(tester).markers, hasLength(1));
        expect(
          _stackBorderColor(tester, stackKey),
          MeshbasePalette.dark.warning,
        );
      }
    },
  );

  testWidgets('nearby contacts stack at 12.5 and dissolve into individuals', (
    tester,
  ) async {
    _phone(tester);
    final controller = _controller();
    final model = AppModel(
      contacts: <ContactView>[
        _contact(
          'a',
          'A',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 2000000,
          key: _hex('aa'),
        ),
        _contact(
          'b',
          'B',
          ContactType.chat,
          latE6: 1000100,
          lonE6: 2000100,
          key: _hex('bb'),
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
    const center = LatLng(1.00005, 2.00005);
    await _moveCamera(tester, controller, center, 12.5);

    final stackKey = _stackKey('a');
    expect(find.byKey(stackKey), findsOneWidget);
    expect(find.bySemanticsLabel(strings.mapStackSemantics(2)), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('map-marker-a')), findsNothing);
    expect(find.byKey(const ValueKey<String>('map-marker-b')), findsNothing);
    expect(find.byKey(mapLabelLayerKey), findsNothing);

    await _moveCamera(tester, controller, center, 19.0);
    expect(find.byKey(stackKey), findsNothing);
    expect(find.byKey(const ValueKey<String>('map-marker-a')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('map-marker-b')), findsOneWidget);
    expect(_labelText(tester, 'a'), 'A');
    expect(_labelText(tester, 'b'), 'B');
    expect(find.text('2 shown'), findsOneWidget);
  });

  testWidgets(
    'selected contact stays individual at low zoom and rejoins its cluster',
    (tester) async {
      _phone(tester);
      final controller = _controller();
      final model = AppModel(
        contacts: <ContactView>[
          _contact(
            'a',
            'Alice',
            ContactType.chat,
            latE6: 1000000,
            lonE6: 2000000,
            key: _hex('aa'),
          ),
          _contact(
            'b',
            'Bob',
            ContactType.chat,
            latE6: 1000000,
            lonE6: 2000000,
            key: _hex('bb'),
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
      await _moveCamera(tester, controller, const LatLng(1, 2), 15.0);

      await tester.tap(find.byKey(_stackKey('a')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('map-stack-member-a')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(mapMarkerCardKey), findsOneWidget);
      // At high zoom Alice stays in the stack with Bob; the stack is marked
      // selected and remains tappable instead of covering Bob underneath.
      final highStackKey = _stackKey('a');
      expect(find.byKey(highStackKey), findsOneWidget);
      expect(
        find.bySemanticsLabel(strings.mapStackSemantics(2)),
        findsOneWidget,
      );
      expect(
        _stackBorderColor(tester, highStackKey),
        MeshbasePalette.dark.accent,
      );
      expect(find.byKey(const ValueKey<String>('map-marker-a')), findsNothing);
      expect(find.byKey(const ValueKey<String>('map-marker-b')), findsNothing);

      // Zooming out keeps the selected contact individual on top; Bob is a
      // single in the same cell (not a cluster with the excluded Alice).
      await _moveCamera(tester, controller, const LatLng(1, 2), 6.0);
      expect(find.byKey(mapMarkerCardKey), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('map-marker-b')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('map-marker-a')),
        findsOneWidget,
      );
      expect(mapMarkerLayerOf(tester).markers, hasLength(2));
      expect(_lastMarkerHasKey(tester, 'map-marker-a'), isTrue);
      expect(find.byKey(_clusterKey(const LatLng(1, 2), 6.0)), findsNothing);
      expect(find.byKey(const ValueKey<String>('map-label-a')), findsOneWidget);
      expect(_labelText(tester, 'a'), 'Alice');
      expect(find.byKey(const ValueKey<String>('map-label-b')), findsNothing);

      // Closing the card clears selection; the two contacts cluster again.
      await tester.tap(find.byTooltip(strings.closeAction));
      await tester.pumpAndSettle();
      expect(find.byKey(mapMarkerCardKey), findsNothing);
      expect(find.byKey(_clusterKey(const LatLng(1, 2), 6.0)), findsOneWidget);
      expect(mapMarkerLayerOf(tester).markers, hasLength(1));
      expect(find.byKey(const ValueKey<String>('map-marker-a')), findsNothing);
      expect(find.byKey(const ValueKey<String>('map-marker-b')), findsNothing);
      expect(find.byKey(const ValueKey<String>('map-label-a')), findsNothing);
    },
  );

  testWidgets('labels show at raw zoom 14, not 13.99, and self is You', (
    tester,
  ) async {
    _phone(tester);
    final semantics = tester.ensureSemantics();
    final controller = _controller();
    final model = AppModel(
      device: _selfDevice(latE6: 1000000, lonE6: 2006000),
      contacts: <ContactView>[
        _contact(
          'a',
          'Alice',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 2000000,
          key: _hex('aa'),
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
    const center = LatLng(1.0, 2.003);

    // Raw 13.99 buckets to 14.0, so markers are individually expanded, but
    // normal labels still stay hidden until the raw zoom reaches 14.
    await _moveCamera(tester, controller, center, 13.99);
    expect(find.byKey(const ValueKey<String>('map-marker-a')), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('map-marker-self')),
      findsOneWidget,
    );
    expect(find.byKey(mapLabelLayerKey), findsNothing);

    await _moveCamera(tester, controller, center, 14.0);
    expect(find.byKey(const ValueKey<String>('map-label-a')), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('map-label-self')),
      findsOneWidget,
    );
    expect(_labelText(tester, 'a'), 'Alice');
    expect(_labelText(tester, 'self'), strings.mapSelfLabel);
    expect(_labelText(tester, 'self'), 'You');

    for (final id in <String>['a', 'self']) {
      final marker = _labelMarker(tester, id);
      expect(marker.width, 140);
      expect(marker.height, 26);
      expect(marker.alignment, Alignment.topCenter);
      expect(marker.child, isA<IgnorePointer>());
      final ignore = marker.child as IgnorePointer;
      expect(ignore.ignoring, isTrue);
      expect(ignore.key, ValueKey<String>('map-label-$id'));
      final transform = tester.widget<Transform>(
        find.descendant(
          of: find.byWidget(marker.child),
          matching: find.byType(Transform),
        ),
      );
      final translation = transform.transform.getTranslation();
      expect(translation.x, 0);
      expect(translation.y, -20);
    }

    final labelText = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey<String>('map-label-a')),
        matching: find.byType(Text),
      ),
    );
    expect(labelText.maxLines, 1);
    expect(labelText.overflow, TextOverflow.ellipsis);

    // Labels are excluded from semantics; the marker semantics remain.
    expect(find.bySemanticsLabel('Alice'), findsNothing);
    expect(find.bySemanticsLabel('Alice, Chat'), findsOneWidget);
    expect(find.bySemanticsLabel('You'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets(
    'selected contact label is unconditional below 14 and marker stays tappable',
    (tester) async {
      _phone(tester);
      final semantics = tester.ensureSemantics();
      final controller = _controller();
      final model = AppModel(
        contacts: <ContactView>[
          _contact(
            'a',
            'Alice',
            ContactType.chat,
            latE6: 1000000,
            lonE6: 2000000,
            key: _hex('aa'),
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
      await _moveCamera(tester, controller, const LatLng(1, 2), 12.0);

      expect(find.byKey(mapLabelLayerKey), findsNothing);
      expect(find.bySemanticsLabel('Alice, Chat'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('map-marker-a')));
      await tester.pumpAndSettle();

      expect(find.byKey(mapMarkerCardKey), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('map-label-a')), findsOneWidget);
      expect(_labelText(tester, 'a'), 'Alice');
      expect(
        tester
            .widget<IgnorePointer>(
              find.byKey(const ValueKey<String>('map-label-a')),
            )
            .ignoring,
        isTrue,
      );
      // Marker semantics are retained and the overlay does not add semantics.
      expect(find.bySemanticsLabel('Alice, Chat'), findsOneWidget);

      await tester.tap(find.byTooltip(strings.closeAction));
      await tester.pumpAndSettle();
      expect(find.byKey(mapLabelLayerKey), findsNothing);

      // The marker remains the tap target while its label is displayed.
      await tester.tap(find.byKey(const ValueKey<String>('map-marker-a')));
      await tester.pumpAndSettle();
      expect(find.byKey(mapMarkerCardKey), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('map-label-a')), findsOneWidget);
      semantics.dispose();
    },
  );

  testWidgets(
    'filters, search, legend and fit use underlying markers while stacked',
    (tester) async {
      _phone(tester);
      final controller = _controller();
      final model = AppModel(
        device: _selfDevice(latE6: 12000000, lonE6: 77000000),
        contacts: <ContactView>[
          _contact(
            'alice',
            'Alice',
            ContactType.chat,
            latE6: 1000000,
            lonE6: 2000000,
            key: _hex('aa11'),
          ),
          _contact(
            'bob',
            'Bob',
            ContactType.repeater,
            latE6: 1000100,
            lonE6: 2000100,
            key: _hex('bb22'),
          ),
          _contact(
            'carol',
            'Carol',
            ContactType.roomServer,
            latE6: 1000200,
            lonE6: 2000200,
            key: _hex('cc33'),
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
      await _moveCamera(tester, controller, const LatLng(1.0001, 2.0001), 15.0);

      final stackKey = _stackKey('alice');
      expect(find.byKey(stackKey), findsOneWidget);
      expect(
        find.bySemanticsLabel(strings.mapStackSemantics(3)),
        findsOneWidget,
      );
      // Underlying counts, not one stack marker plus self.
      expect(find.text('4 shown'), findsOneWidget);
      expect(find.text('3 contacts · 1 self'), findsOneWidget);
      expect(mapMarkerLayerOf(tester).markers, hasLength(2));

      // Search still sees and selects a contact hidden inside the stack.
      await tester.tap(find.byKey(const ValueKey<String>('map-search-button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('map-search-field')),
        'alice',
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('map-search-result-alice')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(mapMarkerCardKey), findsOneWidget);
      expect(controller.camera.center.latitude, closeTo(1.0, 1e-5));
      expect(controller.camera.center.longitude, closeTo(2.0, 1e-5));
      expect(controller.camera.zoom, greaterThanOrEqualTo(14));
      // At high zoom the selected member stays in its stack, marked selected,
      // so Bob and Carol are still reachable rather than painted underneath.
      expect(
        find.byKey(const ValueKey<String>('map-marker-alice')),
        findsNothing,
      );
      expect(
        find.bySemanticsLabel(strings.mapStackSemantics(3)),
        findsOneWidget,
      );
      expect(find.byKey(stackKey), findsOneWidget);
      expect(_stackBorderColor(tester, stackKey), MeshbasePalette.dark.accent);

      await tester.tap(find.byTooltip(strings.closeAction));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(strings.mapStackSemantics(3)),
        findsOneWidget,
      );
      expect(_stackBorderColor(tester, stackKey), MeshbasePalette.dark.warning);

      // Disabling chat removes Alice and leaves Bob + Carol in the stack.
      await tester.tap(find.byKey(const ValueKey<String>('map-filter-button')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('map-filter-type-chat')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('map-filters-close')));
      await tester.pumpAndSettle();
      expect(find.text('3 shown'), findsOneWidget);
      expect(find.text('2 contacts · 1 self'), findsOneWidget);
      expect(find.text('Chat 1'), findsNothing);
      expect(
        find.bySemanticsLabel(strings.mapStackSemantics(2)),
        findsOneWidget,
      );
      expect(mapMarkerLayerOf(tester).markers, hasLength(2));

      // Disabling repeaters merges the stack away; Carol is individual.
      await tester.tap(find.byKey(const ValueKey<String>('map-filter-button')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('map-filter-type-repeater')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('map-filters-close')));
      await tester.pumpAndSettle();
      expect(find.text('2 shown'), findsOneWidget);
      expect(find.text('1 contact · 1 self'), findsOneWidget);
      expect(find.bySemanticsLabel(strings.mapStackSemantics(2)), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('map-marker-carol')),
        findsOneWidget,
      );

      // Clear filters restores all underlying markers and the stack.
      await tester.tap(find.byKey(const ValueKey<String>('map-filter-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('map-filters-clear')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('map-filters-close')));
      await tester.pumpAndSettle();
      expect(find.text('4 shown'), findsOneWidget);
      expect(
        find.bySemanticsLabel(strings.mapStackSemantics(3)),
        findsOneWidget,
      );

      // Fit uses every underlying visible marker, including the self marker
      // far away, not just the single rendered stack + self markers.
      final expectedFit = const CameraFit.coordinates(
        coordinates: <LatLng>[
          LatLng(1.0, 2.0),
          LatLng(1.0001, 2.0001),
          LatLng(1.0002, 2.0002),
          LatLng(12.0, 77.0),
        ],
        padding: EdgeInsets.all(72),
        maxZoom: 16,
      ).fit(controller.camera);
      await tester.tap(find.byKey(const ValueKey<String>('map-fit-markers')));
      await tester.pumpAndSettle();
      expect(
        controller.camera.center.latitude,
        closeTo(expectedFit.center.latitude, 1e-6),
      );
      expect(
        controller.camera.center.longitude,
        closeTo(expectedFit.center.longitude, 1e-6),
      );
      expect(controller.camera.zoom, closeTo(expectedFit.zoom, 1e-6));
      expect(find.text('4 shown'), findsOneWidget);
      expect(find.text('3 contacts · 1 self'), findsOneWidget);
      expect(
        find.byKey(
          _clusterKey(
            const LatLng(1.0, 2.0),
            mapZoomBucket(controller.camera.zoom),
          ),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('live add, move and remove update stacks, labels and legend', (
    tester,
  ) async {
    _phone(tester);
    final controller = _controller();
    final model = AppModel(
      contacts: <ContactView>[
        _contact(
          'a',
          'Alpha',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 2000000,
          key: _hex('aa'),
        ),
        _contact(
          'b',
          'Bravo',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 2000000,
          key: _hex('bb'),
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
    await _moveCamera(tester, controller, const LatLng(1, 2), 15.0);
    expect(find.byKey(_stackKey('a')), findsOneWidget);
    expect(find.bySemanticsLabel(strings.mapStackSemantics(2)), findsOneWidget);
    expect(find.text('2 shown'), findsOneWidget);

    // Add a third contact at the same place: stack count and legend update.
    model.ensureContact(
      _contact(
        'c',
        'Charlie',
        ContactType.chat,
        latE6: 1000000,
        lonE6: 2000000,
        key: _hex('cc'),
      ),
    );
    await tester.pump();
    expect(find.bySemanticsLabel(strings.mapStackSemantics(3)), findsOneWidget);
    expect(find.text('3 shown'), findsOneWidget);

    // Move Charlie away: the stack count drops and a labelled marker appears.
    model.putContact(
      _contact(
        'c',
        'Charlie',
        ContactType.chat,
        latE6: 1010000,
        lonE6: 2000000,
        key: _hex('cc'),
      ),
    );
    await tester.pump();
    expect(find.bySemanticsLabel(strings.mapStackSemantics(2)), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('map-marker-c')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('map-label-c')), findsOneWidget);
    expect(_labelText(tester, 'c'), 'Charlie');
    expect(find.text('3 shown'), findsOneWidget);

    // Removing Alpha leaves Bravo alone: the stack dissolves into a label.
    model.removeContact('a');
    await tester.pump();
    expect(find.bySemanticsLabel(strings.mapStackSemantics(2)), findsNothing);
    expect(find.byKey(const ValueKey<String>('map-marker-b')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('map-label-b')), findsOneWidget);
    expect(_labelText(tester, 'b'), 'Bravo');
    expect(find.text('2 shown'), findsOneWidget);

    // At a low zoom the same live mutations update the cluster count.
    await _moveCamera(tester, controller, const LatLng(1, 2), 6.0);
    final clusterKey = _clusterKey(const LatLng(1, 2), 6.0);
    expect(find.byKey(clusterKey), findsOneWidget);
    expect(
      find.bySemanticsLabel(strings.mapClusterSemantics(2)),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey<String>('map-marker-b')), findsNothing);
    expect(find.byKey(const ValueKey<String>('map-marker-c')), findsNothing);

    model.ensureContact(
      _contact(
        'd',
        'Delta',
        ContactType.chat,
        latE6: 1000000,
        lonE6: 2000000,
        key: _hex('dd'),
      ),
    );
    await tester.pump();
    expect(
      find.bySemanticsLabel(strings.mapClusterSemantics(3)),
      findsOneWidget,
    );
    expect(find.text('3 shown'), findsOneWidget);

    model.removeContact('b');
    await tester.pump();
    expect(
      find.bySemanticsLabel(strings.mapClusterSemantics(2)),
      findsOneWidget,
    );
    expect(find.text('2 shown'), findsOneWidget);
  });

  testWidgets(
    '360dp phone with long names keeps labels single-line and markers tappable',
    (tester) async {
      _phone(tester);
      final controller = _controller();
      const longName =
          'Very long node name that must ellipsize inside the narrow map '
          'label and never cover the marker tap target';
      final model = AppModel(
        device: _selfDevice(latE6: 1000000, lonE6: 2006000, nodeName: longName),
        contacts: <ContactView>[
          _contact(
            'a',
            longName,
            ContactType.chat,
            latE6: 1000000,
            lonE6: 2000000,
            key: _hex('aa'),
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
      await _moveCamera(tester, controller, const LatLng(1.0, 2.003), 15.0);

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey<String>('map-label-a')), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('map-label-self')),
        findsOneWidget,
      );
      final labelText = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey<String>('map-label-a')),
          matching: find.byType(Text),
        ),
      );
      expect(labelText.maxLines, 1);
      expect(labelText.overflow, TextOverflow.ellipsis);
      expect(labelText.data, longName);
      expect(
        tester.getSize(find.byKey(const ValueKey<String>('map-label-a'))),
        const Size(140, 26),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey<String>('map-label-self'))),
        const Size(140, 26),
      );

      await tester.tap(find.byKey(const ValueKey<String>('map-marker-a')));
      await tester.pumpAndSettle();
      expect(find.byKey(mapMarkerCardKey), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'high zoom self over a lone contact becomes a self-icon stack chooser',
    (tester) async {
      _phone(tester);
      final controller = _controller();
      final model = AppModel(
        device: _selfDevice(latE6: 1000000, lonE6: 2000000, nodeName: 'drifty'),
        contacts: <ContactView>[
          _contact(
            'a',
            'Alice',
            ContactType.chat,
            latE6: 1000000,
            lonE6: 2000000,
            key: _hex('aa'),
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
      await _moveCamera(tester, controller, const LatLng(1, 2), 15.0);

      final stackKey = _stackKey('a');
      expect(find.byKey(stackKey), findsOneWidget);
      expect(
        find.bySemanticsLabel(strings.mapStackSemantics(2)),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey<String>('map-marker-a')), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('map-marker-self')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(stackKey),
          matching: find.byIcon(Icons.person_pin_circle),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(stackKey),
          matching: find.byIcon(Icons.layers_outlined),
        ),
        findsNothing,
      );
      expect(mapMarkerLayerOf(tester).markers, hasLength(1));

      await tester.tap(find.byKey(stackKey));
      await tester.pumpAndSettle();
      expect(find.text(strings.mapStackChooserTitle(2)), findsOneWidget);
      final selfRow = find.byKey(
        const ValueKey<String>('map-stack-member-self'),
      );
      expect(selfRow, findsOneWidget);
      expect(
        find.descendant(of: selfRow, matching: find.text('You')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: selfRow, matching: find.text('drifty')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: selfRow,
          matching: find.byIcon(Icons.person_pin_circle),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('map-stack-member-a')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('map-stack-member-a')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(mapMarkerCardKey), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(mapMarkerCardKey),
          matching: find.text('Alice'),
        ),
        findsOneWidget,
      );
      // The selected contact stays in the stack with self.
      expect(find.byKey(stackKey), findsOneWidget);
      expect(
        find.bySemanticsLabel(strings.mapStackSemantics(2)),
        findsOneWidget,
      );
      expect(_stackBorderColor(tester, stackKey), MeshbasePalette.dark.accent);
      await tester.tap(find.byTooltip(strings.closeAction));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(stackKey));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('map-stack-member-self')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(mapMarkerCardKey), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(mapMarkerCardKey),
          matching: find.text('drifty'),
        ),
        findsOneWidget,
      );
      expect(find.text(strings.mapOpenChatAction), findsNothing);
      expect(find.byKey(stackKey), findsOneWidget);
      await tester.tap(find.byTooltip(strings.closeAction));
      await tester.pumpAndSettle();

      // Moving self clear of the contact restores the normal individual self
      // marker and the contact marker.
      model.updateDevice(
        _selfDevice(latE6: 1000000, lonE6: 2003000, nodeName: 'drifty'),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(stackKey), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('map-marker-a')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('map-marker-self')),
        findsOneWidget,
      );
      expect(_labelText(tester, 'a'), 'Alice');
      expect(_labelText(tester, 'self'), 'You');
    },
  );

  testWidgets(
    'high zoom self over a contact stack uses the self icon and lists all members',
    (tester) async {
      _phone(tester);
      final controller = _controller();
      final model = AppModel(
        device: _selfDevice(latE6: 1000000, lonE6: 2000000, nodeName: 'drifty'),
        contacts: <ContactView>[
          _contact(
            'a',
            'Alice',
            ContactType.chat,
            latE6: 1000000,
            lonE6: 2000000,
            key: _hex('aa'),
          ),
          _contact(
            'b',
            'Bob',
            ContactType.chat,
            latE6: 1000000,
            lonE6: 2000000,
            key: _hex('bb'),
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
      await _moveCamera(tester, controller, const LatLng(1, 2), 15.0);

      final stackKey = _stackKey('a');
      expect(find.byKey(stackKey), findsOneWidget);
      expect(
        find.bySemanticsLabel(strings.mapStackSemantics(3)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(stackKey),
          matching: find.byIcon(Icons.person_pin_circle),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('map-marker-self')),
        findsNothing,
      );
      expect(mapMarkerLayerOf(tester).markers, hasLength(1));

      await tester.tap(find.byKey(stackKey));
      await tester.pumpAndSettle();
      expect(find.text(strings.mapStackChooserTitle(3)), findsOneWidget);
      for (final id in <String>['a', 'b', 'self']) {
        expect(
          find.byKey(ValueKey<String>('map-stack-member-$id')),
          findsOneWidget,
        );
      }
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('map-stack-member-self')),
          matching: find.text('You'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'low zoom self over a contact cluster opens a chooser with every member',
    (tester) async {
      _phone(tester);
      final controller = _controller();
      final model = AppModel(
        device: _selfDevice(latE6: 1000000, lonE6: 2000000, nodeName: 'drifty'),
        contacts: <ContactView>[
          _contact(
            'a',
            'Alice',
            ContactType.chat,
            latE6: 1000000,
            lonE6: 2000000,
            key: _hex('aa'),
          ),
          _contact(
            'b',
            'Bob',
            ContactType.chat,
            latE6: 1000000,
            lonE6: 2000000,
            key: _hex('bb'),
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
      await _moveCamera(tester, controller, const LatLng(1, 2), 6.0);

      final stackKey = _stackKey('self');
      expect(find.byKey(stackKey), findsOneWidget);
      expect(
        find.bySemanticsLabel(strings.mapStackSemantics(3)),
        findsOneWidget,
      );
      expect(find.byKey(_clusterKey(const LatLng(1, 2), 6.0)), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('map-marker-self')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(stackKey),
          matching: find.byIcon(Icons.person_pin_circle),
        ),
        findsOneWidget,
      );

      for (final member in <(String, String)>[
        ('a', 'Alice'),
        ('b', 'Bob'),
        ('self', 'You'),
      ]) {
        await tester.tap(find.byKey(stackKey));
        await tester.pumpAndSettle();
        expect(find.text(strings.mapStackChooserTitle(3)), findsOneWidget);
        for (final id in <String>['a', 'b', 'self']) {
          expect(
            find.byKey(ValueKey<String>('map-stack-member-$id')),
            findsOneWidget,
          );
        }
        await tester.tap(
          find.byKey(ValueKey<String>('map-stack-member-${member.$1}')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(mapMarkerCardKey), findsOneWidget);
        if (member.$1 == 'self') {
          expect(
            find.descendant(
              of: find.byKey(mapMarkerCardKey),
              matching: find.text('drifty'),
            ),
            findsOneWidget,
          );
          expect(find.text(strings.mapOpenChatAction), findsNothing);
          expect(find.byKey(stackKey), findsOneWidget);
          expect(
            find.bySemanticsLabel(strings.mapStackSemantics(3)),
            findsOneWidget,
          );
          expect(
            _stackBorderColor(tester, stackKey),
            MeshbasePalette.dark.accent,
          );
          expect(mapMarkerLayerOf(tester).markers, hasLength(1));
        } else {
          expect(
            find.descendant(
              of: find.byKey(mapMarkerCardKey),
              matching: find.text(member.$2),
            ),
            findsOneWidget,
          );
          expect(find.byKey(stackKey), findsOneWidget);
          expect(
            find.bySemanticsLabel(strings.mapStackSemantics(3)),
            findsOneWidget,
          );
          expect(
            _stackBorderColor(tester, stackKey),
            MeshbasePalette.dark.accent,
          );
          expect(mapMarkerLayerOf(tester).markers, hasLength(1));
          expect(
            find.byKey(ValueKey<String>('map-marker-${member.$1}')),
            findsNothing,
          );
        }
        await tester.tap(find.byTooltip(strings.closeAction));
        await tester.pumpAndSettle();
        expect(find.byKey(mapMarkerCardKey), findsNothing);
        expect(find.byKey(stackKey), findsOneWidget);
        expect(
          find.bySemanticsLabel(strings.mapStackSemantics(3)),
          findsOneWidget,
        );
        expect(mapMarkerLayerOf(tester).markers, hasLength(1));
        expect(
          _stackBorderColor(tester, stackKey),
          MeshbasePalette.dark.warning,
        );
      }

      // Moving self clear of the cluster restores a normal individual self.
      model.updateDevice(
        _selfDevice(latE6: 1000000, lonE6: 3000000, nodeName: 'drifty'),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(stackKey), findsNothing);
      expect(find.byKey(_clusterKey(const LatLng(1, 2), 6.0)), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('map-marker-self')),
        findsOneWidget,
      );
    },
  );

  testWidgets('grouped colliding markers keep a warning indicator', (
    tester,
  ) async {
    _phone(tester);
    final controller = _controller();
    final model = AppModel(
      contacts: <ContactView>[
        _contact(
          'r1',
          'Repeater one',
          ContactType.repeater,
          latE6: 1000000,
          lonE6: 2000000,
          key: _hex('aa11'),
        ),
        _contact(
          'room',
          'Room one',
          ContactType.roomServer,
          latE6: 1000100,
          lonE6: 2000100,
          key: _hex('AA22'),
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

    await _moveCamera(tester, controller, const LatLng(1.00005, 2.00005), 15.0);
    final stackKey = _stackKey('r1');
    expect(find.byKey(stackKey), findsOneWidget);
    expect(find.bySemanticsLabel(strings.mapStackSemantics(2)), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('map-collision-stack-r1')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(stackKey),
        matching: find.byIcon(Icons.warning_amber_rounded),
      ),
      findsOneWidget,
    );
    expect(_stackBorderColor(tester, stackKey), MeshbasePalette.dark.warning);

    await _moveCamera(tester, controller, const LatLng(1.0, 2.0), 6.0);
    final clusterKey = _clusterKey(const LatLng(1.0, 2.0), 6.0);
    expect(find.byKey(clusterKey), findsOneWidget);
    expect(find.byKey(stackKey), findsNothing);
    expect(
      find.bySemanticsLabel(strings.mapClusterSemantics(2)),
      findsOneWidget,
    );
    final clusterCellKey = mapGridCellKey(
      const LatLng(1.0, 2.0),
      mapGridCellDegrees(6.0),
    );
    expect(
      find.byKey(ValueKey<String>('map-collision-cluster-$clusterCellKey')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(clusterKey),
        matching: find.byIcon(Icons.warning_amber_rounded),
      ),
      findsOneWidget,
    );
    expect(_stackBorderColor(tester, clusterKey), MeshbasePalette.dark.warning);
  });

  testWidgets('high zoom proximity stacks a pair across the old lon boundary', (
    tester,
  ) async {
    _phone(tester);
    final controller = _controller();
    final model = AppModel(
      contacts: <ContactView>[
        _contact(
          'a',
          'A',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 1999455,
          key: _hex('aa'),
        ),
        _contact(
          'b',
          'B',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 2000255,
          key: _hex('bb'),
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
    await _moveCamera(tester, controller, const LatLng(1.0, 1.999855), 15.0);
    expect(find.byKey(_stackKey('a')), findsOneWidget);
    expect(find.bySemanticsLabel(strings.mapStackSemantics(2)), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('map-marker-a')), findsNothing);
    expect(find.byKey(const ValueKey<String>('map-marker-b')), findsNothing);
  });

  testWidgets('high zoom proximity stacks a high-latitude overlapping pair', (
    tester,
  ) async {
    _phone(tester);
    final controller = _controller();
    final model = AppModel(
      contacts: <ContactView>[
        _contact(
          'a',
          'A',
          ContactType.chat,
          latE6: 59998684,
          lonE6: 2000000,
          key: _hex('aa'),
        ),
        _contact(
          'b',
          'B',
          ContactType.chat,
          latE6: 59999484,
          lonE6: 2000000,
          key: _hex('bb'),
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
    await _moveCamera(
      tester,
      controller,
      const LatLng(59.99908447265625, 2.0),
      15.0,
    );
    expect(find.byKey(_stackKey('a')), findsOneWidget);
    expect(find.bySemanticsLabel(strings.mapStackSemantics(2)), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('map-marker-a')), findsNothing);
    expect(find.byKey(const ValueKey<String>('map-marker-b')), findsNothing);
  });

  testWidgets(
    'high zoom keeps non-overlapping markers in the same old cell individual',
    (tester) async {
      _phone(tester);
      final controller = _controller();
      final model = AppModel(
        contacts: <ContactView>[
          _contact(
            'a',
            'A',
            ContactType.chat,
            latE6: 999241,
            lonE6: 999241,
            key: _hex('aa'),
          ),
          _contact(
            'b',
            'B',
            ContactType.chat,
            latE6: 1000614,
            lonE6: 1000614,
            key: _hex('bb'),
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
      await _moveCamera(
        tester,
        controller,
        const LatLng(0.99993, 0.99993),
        15.0,
      );
      expect(find.byKey(_stackKey('a')), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('map-marker-a')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('map-marker-b')),
        findsOneWidget,
      );
      expect(_labelText(tester, 'a'), 'A');
      expect(_labelText(tester, 'b'), 'B');
    },
  );

  testWidgets('open chooser reconciles live removals and moves', (
    tester,
  ) async {
    _phone(tester);
    final controller = _controller();
    final model = AppModel(
      contacts: <ContactView>[
        _contact(
          'a',
          'Alpha',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 2000000,
          key: _hex('aa'),
        ),
        _contact(
          'b',
          'Bravo',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 2000000,
          key: _hex('bb'),
        ),
        _contact(
          'c',
          'Charlie',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 2000000,
          key: _hex('cc'),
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
    await _moveCamera(tester, controller, const LatLng(1, 2), 15.0);
    final stackKey = _stackKey('a');
    expect(find.byKey(stackKey), findsOneWidget);
    await tester.tap(find.byKey(stackKey));
    await tester.pumpAndSettle();
    expect(find.text(strings.mapStackChooserTitle(3)), findsOneWidget);
    for (final id in <String>['a', 'b', 'c']) {
      expect(
        find.byKey(ValueKey<String>('map-stack-member-$id')),
        findsOneWidget,
      );
    }

    // Removing a member while the sheet is open removes its row and count.
    model.removeContact('c');
    await tester.pumpAndSettle();
    expect(find.text(strings.mapStackChooserTitle(3)), findsNothing);
    expect(find.text(strings.mapStackChooserTitle(2)), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('map-stack-member-c')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('map-stack-member-a')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('map-stack-member-b')),
      findsOneWidget,
    );

    // Moving Bravo away keeps it as a surviving original member: the live
    // chooser lists both survivors even without a stack, and removed Charlie
    // remains absent.
    model.putContact(
      _contact(
        'b',
        'Bravo',
        ContactType.chat,
        latE6: 1010000,
        lonE6: 2000000,
        key: _hex('bb'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(strings.mapStackChooserTitle(2)), findsOneWidget);
    expect(find.text(strings.mapStackChooserTitle(1)), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('map-stack-member-b')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('map-stack-member-a')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey<String>('map-stack-member-a')));
    await tester.pumpAndSettle();
    expect(find.byKey(mapMarkerCardKey), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(mapMarkerCardKey),
        matching: find.text('Alpha'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(stackKey), findsNothing);
    expect(find.byKey(const ValueKey<String>('map-marker-a')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('map-marker-b')), findsOneWidget);
  });

  testWidgets(
    'open chooser lists every surviving member after its stack dissolves',
    (tester) async {
      _phone(tester);
      const members = <(String, String)>[
        ('a', 'Alpha'),
        ('b', 'Bravo'),
        ('c', 'Charlie'),
      ];
      for (final target in members) {
        final controller = _controller();
        final model = AppModel(
          contacts: <ContactView>[
            for (final member in members)
              _contact(
                member.$1,
                member.$2,
                ContactType.chat,
                latE6: 1000000,
                lonE6: 2000000,
                key: _hex('${member.$1}${member.$1}'),
              ),
          ],
        );
        await tester.pumpWidget(
          _app(
            MapPage(
              key: ValueKey<String>('dissolved-chooser-${target.$1}'),
              model: model,
              tileProvider: FakeMapTileProvider(),
              mapController: controller,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await _moveCamera(tester, controller, const LatLng(1, 2), 15.0);
        await tester.tap(find.byKey(_stackKey('a')));
        await tester.pumpAndSettle();
        expect(find.text(strings.mapStackChooserTitle(3)), findsOneWidget);

        // Both members move out of the original stack. They survive as
        // separate individual markers, so the open chooser must show all
        // three original members rather than only the first single.
        model.putContact(
          _contact(
            'b',
            'Bravo',
            ContactType.chat,
            latE6: 1005000,
            lonE6: 2000000,
            key: _hex('bb'),
          ),
        );
        model.putContact(
          _contact(
            'c',
            'Charlie',
            ContactType.chat,
            latE6: 1010000,
            lonE6: 2000000,
            key: _hex('cc'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(_stackKey('a')), findsNothing);
        expect(find.text(strings.mapStackChooserTitle(3)), findsOneWidget);
        for (final member in members) {
          expect(
            find.byKey(ValueKey<String>('map-stack-member-${member.$1}')),
            findsOneWidget,
          );
        }

        await tester.tap(
          find.byKey(ValueKey<String>('map-stack-member-${target.$1}')),
        );
        await tester.pumpAndSettle();
        expect(find.text(strings.mapStackChooserTitle(3)), findsNothing);
        expect(find.byKey(mapMarkerCardKey), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(mapMarkerCardKey),
            matching: find.text(target.$2),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(ValueKey<String>('map-marker-${target.$1}')),
          findsOneWidget,
        );
      }
    },
  );

  testWidgets('high zoom dateline stack is drawn near ±180', (tester) async {
    _phone(tester);
    final controller = _controller();
    final model = AppModel(
      contacts: <ContactView>[
        _contact(
          'a',
          'A',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 179999900,
          key: _hex('aa'),
        ),
        _contact(
          'b',
          'B',
          ContactType.chat,
          latE6: 1000000,
          lonE6: -179999900,
          key: _hex('bb'),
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
    await _moveCamera(tester, controller, const LatLng(1.0, 180.0), 15.0);
    expect(find.byKey(_stackKey('a')), findsOneWidget);
    expect(find.bySemanticsLabel(strings.mapStackSemantics(2)), findsOneWidget);
    final stackMarker = mapMarkerLayerOf(tester).markers.single;
    expect(stackMarker.point.latitude, closeTo(1.0, 1e-9));
    expect(stackMarker.point.longitude.abs(), greaterThan(179.99));
  });
}
