import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/shell/home_shell.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/manual_help.dart';
import 'package:meshbase/app/widgets/mesh_widgets.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/heard_node.dart';
import 'package:meshbase/core/location/device_location.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/features/chats/composer_drafts.dart';
import 'package:meshbase/features/chats/share_text_page.dart';
import 'package:meshbase/features/map/field_layers.dart';
import 'package:meshbase/features/tools/field_mode_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'fake_device_location.dart';
import 'fixtures.dart';
import 'map_helpers.dart';

class _Radio extends RadioController {
  _Radio(super.model);
  late final pending = Completer<RadioStats>();
  int reads = 0;
  @override
  Future<RadioStats> getStats(int statsType) {
    reads++;
    return pending.future;
  }
}

void main() {
  late FakeDeviceLocationService gps;
  late _Radio radio;
  setUp(() {
    gps = FakeDeviceLocationService();
    radio = _Radio(testModel());
  });

  Future<void> open(
    WidgetTester tester, {
    bool narrow = false,
    Future<void> Function(FieldPin)? savePin,
  }) async {
    if (narrow) {
      await tester.binding.setSurfaceSize(const Size(320, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: narrow ? MeshbaseTheme.light() : MeshbaseTheme.dark(),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(narrow ? 1.5 : 1)),
          child: FieldModePage(
            radio: radio,
            location: gps,
            savePin: savePin ?? (_) => throw StateError('Unexpected save'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final button = find.text(label);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'dashboard is passive, large text wraps and disconnected state hides cached radio data',
    (tester) async {
      radio.model.replaceContacts([]);
      await open(tester, narrow: true);
      expect(
        tester.widget<ManualHelpButton>(find.byType(ManualHelpButton)).topic,
        ManualTopic.fieldMode,
      );
      expect(tester.takeException(), isNull);
      expect(gps.calls, 0);
      expect(radio.reads, 0);
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        false,
      );
      expect(find.text('4.15 V'), findsOneWidget);
      expect(find.text('No adverts recorded by this phone.'), findsOneWidget);
      expect(find.text('Star a contact to see it here.'), findsOneWidget);
      radio.model.setConnection(RadioConnection.disconnected);
      await tester.pumpAndSettle();
      expect(find.text('Disconnected'), findsOneWidget);
      expect(find.text('4.15 V'), findsNothing);
      expect(find.text('Refresh voltage'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'one tap saves a private phone waypoint locally once, even after retry',
    (tester) async {
      gps.result = const DeviceLocationFix(3.1, 7.2);
      final saved = <FieldPin>[];
      var attempts = 0;
      await open(
        tester,
        savePin: (pin) async {
          if (attempts++ == 0) throw StateError('storage unavailable');
          saved.add(pin);
        },
      );
      await tap(tester, 'Get location');
      expect(saved, isEmpty);
      await tap(tester, 'Save private waypoint');
      expect(
        find.textContaining('Could not save the waypoint'),
        findsOneWidget,
      );
      await tap(tester, 'Save private waypoint');
      expect(saved.single.point.latitude, 3.1);
      expect(saved.single.point.longitude, 7.2);
      expect(saved.single.label, startsWith('Field ·'));
      expect(find.textContaining('Saved on this phone'), findsOneWidget);
      expect(find.text('Save private waypoint'), findsNothing);
      expect(radio.model.queuedCount, 0);
      expect(radio.reads, 0);
    },
  );
  testWidgets('manual battery refresh is bounded to this link', (tester) async {
    await open(tester);
    await tap(tester, 'Refresh voltage');
    expect(find.text('Reading voltage…'), findsOneWidget);
    radio.pending.complete(
      const CoreStats(
        batteryMv: 3990,
        uptimeSeconds: 1,
        errFlags: 0,
        outboundQueueLength: 0,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('3.99 V'), findsOneWidget);
    radio.model.setLinkGeneration(1);
    await tester.pumpAndSettle();
    expect(find.text('3.99 V'), findsNothing);
  });
  testWidgets(
    'invalid location cannot be shared, an in-flight fix is discarded on pause',
    (tester) async {
      await open(tester);
      gps.result = const DeviceLocationFix(91, 0);
      await tap(tester, 'Get location');
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Share coordinates'), findsNothing);
      gps.pending = Completer<DeviceLocationResult>();
      await tap(tester, 'Get location');
      expect(find.text('Locating…'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      gps.pending!.complete(const DeviceLocationFix(1, 2));
      await tester.pumpAndSettle();
      expect(find.text('Share coordinates'), findsNothing);
    },
  );
  testWidgets(
    'phone location needs confirmation and a destination, leaving a draft only',
    (tester) async {
      addTearDown(ComposerDrafts.clearAll);
      gps.result = const DeviceLocationFix(
        12.34567,
        -8.12345,
        accuracyMeters: 5.2,
      );
      await open(tester);
      await tap(tester, 'Get location');
      expect(find.text('Reported accuracy ±6 m'), findsOneWidget);
      await tap(tester, 'Share coordinates');
      await tap(tester, 'Cancel');
      expect(find.byType(ShareTextPage), findsNothing);
      await tap(tester, 'Share coordinates');
      await tap(tester, 'Choose chat');
      expect(find.byType(ShareTextPage), findsOneWidget);
      await tap(tester, 'MC C');
      expect(ComposerDrafts.read('contact:mc-c'), '12.34567, -8.12345');
      expect(radio.model.queuedCount, 0);
    },
  );
  testWidgets('unknown accuracy stays unknown and coordinates can be cleared', (
    tester,
  ) async {
    gps.result = const DeviceLocationFix(1, 2);
    await open(tester);
    await tap(tester, 'Get location');
    expect(find.text('Accuracy unavailable'), findsOneWidget);
    await tap(tester, 'Clear location');
    expect(find.text('Share coordinates'), findsNothing);
  });
  testWidgets(
    'recent mesh shows only local observations and favourites update live',
    (tester) async {
      await open(tester);
      final model = radio.model;
      final t = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final node = HeardNode(
        radioId: model.device!.publicKeyHex,
        publicKeyHex: 'ab' * 32,
        name: 'Hilltop',
        firstObservedAt: t,
        lastObservedAt: t,
      );
      model.putHeardNode(node);
      await tester.pumpAndSettle();
      expect(find.text('Hilltop'), findsNothing);
      model.putHeardNode(node.copyWith(appObserved: true));
      model.putContact(
        ContactView(
          id: 'hill',
          name: 'Hill chat',
          type: ContactType.chat,
          publicKeyHex: node.publicKeyHex,
          flags: 1,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hilltop'), findsOneWidget);
      expect(find.text('Hill chat'), findsOneWidget);
      await tap(tester, 'Hill chat');
      expect(radio.model.queuedCount, 0);
      expect(find.byType(FieldModePage), findsNothing);
    },
  );
  for (final (label, tool) in [
    ('Offline maps', FieldMapTool.offlineMaps),
    ('Private waypoints', FieldMapTool.waypoint),
    ('Trails', FieldMapTool.trails),
    ('Coverage', FieldMapTool.coverage),
  ]) {
    testWidgets('$label opens only the selected map tool', (tester) async {
      FieldMapTool? selected;
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                selected = await Navigator.push<FieldMapTool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => FieldModePage(radio: radio, location: gps),
                  ),
                );
              },
              child: const Text('Start'),
            ),
          ),
        ),
      );
      await tap(tester, 'Start');
      await tap(tester, label);
      expect(selected, tool);
      expect(gps.calls, 0);
    });
  }
  testWidgets(
    'Settings launches dashboard and returns to the existing Map tab',
    (tester) async {
      final model = AppModel();
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: HomeShell(
            model: model,
            controller: RadioController(model),
            mapTileProvider: FakeMapTileProvider(),
            deviceLocation: gps,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings').last);
      await tester.pumpAndSettle();
      await tap(tester, 'Field mode');
      expect(find.byTooltip('Exit field mode'), findsOneWidget);
      await tap(tester, 'Private waypoints');
      expect(
        tester.widget<FieldLayers>(find.byType(FieldLayers)).initialTool,
        FieldMapTool.waypoint,
      );
      expect(gps.calls, 0);
    },
  );

  testWidgets('field mode orders facts in cards with 56 dp targets', (
    tester,
  ) async {
    await open(tester);
    const titles = <String>[
      'Connection',
      'Mesh activity',
      'Phone location',
      'Map tools',
      'Favourites',
      'Keep screen awake',
    ];
    var previous = double.negativeInfinity;
    for (final title in titles) {
      final finder = find.text(title);
      expect(finder, findsOneWidget, reason: title);
      final y = tester.getTopLeft(finder).dy;
      expect(y, greaterThan(previous), reason: title);
      previous = y;
    }
    expect(find.byType(MeshCard), findsNWidgets(6));
    expect(find.byType(SectionHeader), findsNWidgets(5));
    for (final key in <String>[
      'field-mode-refresh',
      'field-mode-heard',
      'field-mode-locate',
      'field-tool-offlineMaps',
      'field-tool-waypoint',
      'field-tool-trails',
      'field-tool-coverage',
    ]) {
      final rect = tester.getRect(find.byKey(ValueKey<String>(key)));
      expect(rect.height, greaterThanOrEqualTo(56), reason: key);
    }
    expect(
      tester.getRect(find.byType(SwitchListTile)).height,
      greaterThanOrEqualTo(56),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('map tools are a 2x2 grid of large tiles', (tester) async {
    await open(tester);
    Rect tool(String name) =>
        tester.getRect(find.byKey(ValueKey<String>('field-tool-$name')));
    final offline = tool('offlineMaps');
    final waypoint = tool('waypoint');
    final trails = tool('trails');
    final coverage = tool('coverage');
    expect(offline.top, waypoint.top);
    expect(offline.left, lessThan(waypoint.left));
    expect(trails.top, greaterThan(offline.bottom));
    expect(trails.left, offline.left);
    expect(coverage.left, waypoint.left);
    expect(offline.height, greaterThanOrEqualTo(56));
    expect(tester.takeException(), isNull);
  });

  testWidgets('map tools fall back to one column at large text', (
    tester,
  ) async {
    await open(tester, narrow: true);
    Rect tool(String name) =>
        tester.getRect(find.byKey(ValueKey<String>('field-tool-$name')));
    final narrowOffline = tool('offlineMaps');
    final narrowWaypoint = tool('waypoint');
    final narrowTrails = tool('trails');
    final narrowCoverage = tool('coverage');
    for (final next in <Rect>[narrowWaypoint, narrowTrails, narrowCoverage]) {
      expect(next.left, narrowOffline.left);
    }
    expect(narrowWaypoint.top, greaterThan(narrowOffline.bottom));
    expect(narrowTrails.top, greaterThan(narrowWaypoint.bottom));
    expect(narrowCoverage.top, greaterThan(narrowTrails.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'battery is a normal line, dates use the shared format and Get location is the only filled button',
    (tester) async {
      final fixTime = DateTime(2026, 12, 21, 15, 58);
      gps.result = DeviceLocationFix(
        12.34567,
        -8.12345,
        accuracyMeters: 5.2,
        timestamp: fixTime,
      );
      await open(tester);
      final battery = tester.widget<Text>(find.text('4.15 V'));
      expect(battery.style?.fontSize, lessThanOrEqualTo(16));
      expect(find.text('Radio battery · last device info'), findsOneWidget);
      Finder filled() => find.byWidgetPredicate((w) => w is FilledButton);
      Finder outlined() => find.byWidgetPredicate((w) => w is OutlinedButton);
      expect(filled(), findsOneWidget);
      expect(
        find.ancestor(of: find.text('Get location'), matching: filled()),
        findsOneWidget,
      );

      await tap(tester, 'Get location');
      expect(find.text('Reported accuracy ±6 m'), findsOneWidget);
      expect(find.text('Fix · ${formatDateTime(fixTime)}'), findsOneWidget);
      expect(filled(), findsOneWidget);
      expect(
        find.ancestor(of: find.text('Update location'), matching: filled()),
        findsOneWidget,
      );
      expect(
        find.ancestor(
          of: find.text('Save private waypoint'),
          matching: outlined(),
        ),
        findsOneWidget,
      );
      expect(
        find.ancestor(
          of: find.text('Save private waypoint'),
          matching: filled(),
        ),
        findsNothing,
      );
      expect(
        find.ancestor(of: find.text('Share coordinates'), matching: outlined()),
        findsOneWidget,
      );
    },
  );
}
