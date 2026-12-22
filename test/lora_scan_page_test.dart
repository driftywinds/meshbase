import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/lora_scan.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/contacts/contact_detail_page.dart';
import 'package:meshbase/features/contacts/contact_edit_page.dart';
import 'package:meshbase/features/map/map_page.dart';
import 'package:meshbase/features/scan/lora_scan_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';

import 'map_helpers.dart';
import 'radio_controller_test.dart' show scriptedTransport;

List<int> _le32(int value) => <int>[
  value & 0xFF,
  (value >> 8) & 0xFF,
  (value >> 16) & 0xFF,
  (value >> 24) & 0xFF,
];

List<int> _key(int start, {int length = 32}) =>
    List<int>.generate(length, (int i) => (start + i) & 0xFF);

FakeTransport _scanTransport({int firmwareCode = 14, bool ok = true}) {
  final transport = scriptedTransport(firmwareCode: firmwareCode);
  final base = transport.onSend!;
  transport.onSend = (Uint8List frame) {
    if (frame[0] == Command.sendControlData) {
      transport.emit(
        ok
            ? <int>[PacketCode.ok]
            : <int>[PacketCode.error, ErrorCode.tableFull],
      );
    } else {
      base(frame);
    }
  };
  return transport;
}

Future<(RadioController, FakeTransport)> _connected({
  int firmwareCode = 14,
  bool ok = true,
  int seed = 42,
}) async {
  final controller = RadioController(AppModel(), loraScanRandom: Random(seed));
  final transport = _scanTransport(firmwareCode: firmwareCode, ok: ok);
  await controller.attach(transport);
  return (controller, transport);
}

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: home);

void _phone(WidgetTester tester, {double height = 800}) {
  tester.view.physicalSize = Size(360, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

List<int> _discoveryPayload({
  required int tag,
  required List<int> pubkey,
  int nodeType = AdvertType.repeater,
  double remoteSnr = 1.5,
}) => <int>[
  discoveryResponseFlags | nodeType,
  (remoteSnr * 4).round() & 0xFF,
  ..._le32(tag),
  ...pubkey,
];

List<int> _pushFrame({
  required List<int> payload,
  double localSnr = 2.75,
  int rssi = -60,
  int pathLength = 0,
}) => <int>[
  PushCode.controlData,
  (localSnr * 4).round() & 0xFF,
  rssi & 0xFF,
  pathLength,
  ...payload,
];

/// Lets the radio's real-zone push stream deliver and then repaints the fake
/// widget clock. The test body's pump alone does not drain that zone.
Future<void> _deliver(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 5)),
  );
  await tester.pump();
}

Future<void> _startScan(WidgetTester tester) async {
  final start = find.byKey(const ValueKey<String>('lora-scan-start'));
  await tester.ensureVisible(start);
  await tester.tap(start);
  await _deliver(tester);
}

Future<void> _emit(
  WidgetTester tester,
  FakeTransport transport,
  List<int> frame,
) async {
  transport.emit(frame);
  await _deliver(tester);
}

Future<void> _close(WidgetTester tester, RadioController controller) async {
  controller.cancelLoraScan();
  await tester.runAsync(controller.disconnect);
}

int _controlFrames(FakeTransport transport) => transport.sent
    .where((Uint8List frame) => frame[0] == Command.sendControlData)
    .length;

ContactView _contact({
  required String id,
  required String name,
  required ContactType type,
  required List<int> key,
  DateTime? lastAdvert,
  int? latE6,
  int? lonE6,
}) => ContactView(
  id: id,
  name: name,
  type: type,
  publicKeyHex: hexOf(key),
  lastAdvert: lastAdvert,
  latE6: latE6,
  lonE6: lonE6,
);

void main() {
  test(
    'scan explanations are one short sentence each and keep the caveats',
    () {
      final notes = <String>[
        strings.loraScanIntro,
        strings.loraScanAnsweredNote,
        strings.loraScanRecentlyHeardNote,
      ];
      for (final note in notes) {
        expect(RegExp(r'[.!?](\s|$)').allMatches(note).length, 1, reason: note);
        expect(note.length, lessThanOrEqualTo(120), reason: note);
      }
      expect(strings.loraScanIntro, contains('12 seconds'));
      expect(strings.loraScanIntro, contains('only answering nodes'));
      expect(strings.loraScanIntro, contains('Answered'));
      expect(strings.loraScanAnsweredNote, contains('Local SNR'));
      expect(strings.loraScanAnsweredNote, contains('remote SNR'));
      expect(strings.loraScanAnsweredNote, contains('answerer'));
      expect(
        strings.loraScanRecentlyHeardNote,
        contains('not necessarily answer'),
      );
    },
  );

  testWidgets(
    'disconnected: explains the offline state, disables scan and lists advert-heard contacts honestly',
    (WidgetTester tester) async {
      _phone(tester);
      final now = DateTime.now();
      final model = AppModel(
        contacts: <ContactView>[
          _contact(
            id: 'recent',
            name: 'River',
            type: ContactType.chat,
            key: _key(10),
            lastAdvert: now.subtract(const Duration(minutes: 5)),
          ),
        ],
      );
      final controller = RadioController(model);
      await tester.pumpWidget(
        _app(LoraScanPage(model: model, controller: controller)),
      );
      await tester.pumpAndSettle();

      expect(find.text(strings.loraScanTitle), findsOneWidget);
      expect(find.text(strings.loraScanDisconnected), findsOneWidget);
      expect(find.text(strings.loraScanIntro), findsOneWidget);
      expect(find.text(strings.loraScanAnsweredTitle), findsOneWidget);
      expect(find.text(strings.loraScanAnsweredNote), findsOneWidget);
      expect(find.text(strings.loraScanAnsweredIdle), findsOneWidget);
      expect(find.text(strings.loraScanRecentlyHeardTitle), findsOneWidget);
      expect(find.text(strings.loraScanRecentlyHeardNote), findsOneWidget);
      expect(find.text('River'), findsOneWidget);
      expect(find.textContaining('Heard '), findsOneWidget);
      expect(find.text(strings.loraScanAnsweredEmpty), findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey<String>('lora-scan-start')),
            )
            .onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
      controller.loraScan.dispose();
    },
  );

  testWidgets(
    'firmware code 7: shows the support gate, keeps scan disabled and sends nothing',
    (WidgetTester tester) async {
      _phone(tester);
      final (controller, transport) = (await tester.runAsync(
        () => _connected(firmwareCode: 7),
      ))!;
      await tester.pumpWidget(
        _app(LoraScanPage(model: controller.model, controller: controller)),
      );
      await tester.pumpAndSettle();

      expect(controller.model.device!.firmwareVersion, 7);
      expect(find.text(strings.loraScanUnsupported), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey<String>('lora-scan-start')),
            )
            .onPressed,
        isNull,
      );
      expect(find.text(strings.loraScanAnsweredIdle), findsOneWidget);
      expect(_controlFrames(transport), 0);
      expect(tester.takeException(), isNull);
      await _close(tester, controller);
    },
  );

  testWidgets(
    'scanning: sends once, separates live answers from recently heard and cancel ignores late replies',
    (WidgetTester tester) async {
      _phone(tester, height: 1400);
      final (controller, transport) = (await tester.runAsync(_connected))!;
      final now = DateTime.now();
      final answeredKey = _key(1);
      final recentKey = _key(100);
      final unknownKey = _key(180);
      final lateKey = _key(220);
      controller.model.replaceContacts(<ContactView>[
        _contact(
          id: 'answered',
          name: 'Hilltop',
          type: ContactType.repeater,
          key: answeredKey,
          lastAdvert: now.subtract(const Duration(hours: 2)),
        ),
        _contact(
          id: 'recent',
          name: 'Companion',
          type: ContactType.chat,
          key: recentKey,
          lastAdvert: now.subtract(const Duration(minutes: 5)),
        ),
      ]);
      await tester.pumpWidget(
        _app(
          LoraScanPage(
            model: controller.model,
            controller: controller,
            mapTileProvider: FakeMapTileProvider(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Companion'), findsOneWidget);
      expect(find.text('Hilltop'), findsOneWidget);
      expect(
        recentlyHeardContacts(
          controller.model.contacts,
          controller.loraScan.answers,
        ).map((ContactView c) => c.name),
        <String>['Companion', 'Hilltop'],
      );
      expect(find.text(strings.loraScanAnsweredIdle), findsOneWidget);

      await _startScan(tester);
      final session = controller.loraScan;
      expect(session.phase, LoraScanPhase.scanning);
      expect(find.text(strings.loraScanScanning), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('lora-scan-cancel')),
        findsOneWidget,
      );
      expect(_controlFrames(transport), 1);

      final tag = session.tag!;
      await _emit(
        tester,
        transport,
        _pushFrame(
          payload: _discoveryPayload(
            tag: tag,
            pubkey: answeredKey,
            nodeType: AdvertType.repeater,
            remoteSnr: 1.5,
          ),
          localSnr: 2.75,
          rssi: -60,
        ),
      );

      expect(session.answers, hasLength(1));
      expect(find.text('Hilltop'), findsOneWidget);
      expect(find.text(strings.loraScanUnknownNode), findsNothing);
      expect(find.textContaining('Local SNR 2.75 dB'), findsOneWidget);
      expect(find.textContaining('Remote SNR 1.50 dB'), findsOneWidget);
      expect(find.textContaining('RSSI -60 dBm'), findsOneWidget);
      expect(find.text(strings.loraScanDirectPath), findsOneWidget);
      expect(find.text('Companion'), findsOneWidget);
      expect(
        recentlyHeardContacts(
          controller.model.contacts,
          session.answers,
        ).map((ContactView c) => c.name),
        <String>['Companion'],
      );

      await _emit(
        tester,
        transport,
        _pushFrame(
          payload: _discoveryPayload(
            tag: tag,
            pubkey: unknownKey,
            nodeType: AdvertType.sensor,
            remoteSnr: -1.25,
          ),
          localSnr: -0.25,
          rssi: -128,
        ),
      );
      expect(session.answers, hasLength(2));
      expect(find.text(strings.loraScanUnknownNode), findsOneWidget);
      expect(find.textContaining('Sensor · RSSI -128 dBm'), findsOneWidget);
      expect(find.textContaining('Local SNR -0.25 dB'), findsOneWidget);
      expect(find.textContaining('Remote SNR -1.25 dB'), findsOneWidget);

      final cancel = find.byKey(const ValueKey<String>('lora-scan-cancel'));
      await tester.ensureVisible(cancel);
      await tester.tap(cancel);
      await tester.pump();
      expect(session.phase, LoraScanPhase.cancelled);
      expect(find.text(strings.loraScanCancelled), findsOneWidget);
      expect(find.text(strings.loraScanAgain), findsOneWidget);
      expect(session.answers, hasLength(2));

      await _emit(
        tester,
        transport,
        _pushFrame(
          payload: _discoveryPayload(tag: tag, pubkey: lateKey),
        ),
      );
      expect(session.answers, hasLength(2));
      expect(find.text(strings.loraScanUnknownNode), findsOneWidget);
      expect(_controlFrames(transport), 1);
      expect(tester.takeException(), isNull);
      await _close(tester, controller);
    },
  );

  testWidgets(
    'timeout: empty Answered scan, scan-again offered and no automatic retry',
    (WidgetTester tester) async {
      _phone(tester);
      final (controller, transport) = (await tester.runAsync(_connected))!;
      await tester.pumpWidget(
        _app(LoraScanPage(model: controller.model, controller: controller)),
      );
      await tester.pump();
      await _startScan(tester);

      expect(find.text(strings.loraScanScanning), findsOneWidget);
      await tester.pump(const Duration(seconds: 12));
      await tester.pump();

      expect(controller.loraScan.phase, LoraScanPhase.finished);
      expect(find.text(strings.loraScanFinished), findsOneWidget);
      expect(find.text(strings.loraScanAnsweredEmpty), findsOneWidget);
      expect(find.text(strings.loraScanScanning), findsNothing);
      final start = tester.widget<FilledButton>(
        find.byKey(const ValueKey<String>('lora-scan-start')),
      );
      expect(start.onPressed, isNotNull);
      expect(find.text(strings.loraScanAgain), findsOneWidget);
      expect(_controlFrames(transport), 1);

      await tester.pump(const Duration(seconds: 30));
      expect(_controlFrames(transport), 1);
      expect(controller.loraScan.phase, LoraScanPhase.finished);
      expect(tester.takeException(), isNull);
      await _close(tester, controller);
    },
  );

  testWidgets(
    'error: shows the failure honestly, offers scan again and does not retry by itself',
    (WidgetTester tester) async {
      _phone(tester);
      final (controller, transport) = (await tester.runAsync(
        () => _connected(ok: false),
      ))!;
      await tester.pumpWidget(
        _app(LoraScanPage(model: controller.model, controller: controller)),
      );
      await tester.pump();
      await _startScan(tester);

      final session = controller.loraScan;
      expect(session.phase, LoraScanPhase.failed);
      expect(session.error, isNotNull);
      expect(find.text(session.error!), findsOneWidget);
      expect(find.text(strings.loraScanAnsweredFailed), findsOneWidget);
      expect(find.text(strings.loraScanAgain), findsOneWidget);
      expect(_controlFrames(transport), 1);

      await tester.pump(const Duration(seconds: 30));
      expect(session.phase, LoraScanPhase.failed);
      expect(_controlFrames(transport), 1);
      expect(tester.takeException(), isNull);
      await _close(tester, controller);
    },
  );

  testWidgets(
    'rows open their normal contact, add-contact form and map marker',
    (WidgetTester tester) async {
      _phone(tester, height: 1400);
      final (controller, transport) = (await tester.runAsync(_connected))!;
      final now = DateTime.now();
      final knownKey = _key(1);
      final companionKey = _key(100);
      final unknownKey = _key(180);
      final knownIdentity = hexOf(knownKey.sublist(0, 8));
      controller.model.replaceContacts(<ContactView>[
        _contact(
          id: 'known',
          name: 'Hilltop',
          type: ContactType.repeater,
          key: knownKey,
          lastAdvert: now.subtract(const Duration(hours: 2)),
          latE6: 51500000,
          lonE6: -1200000,
        ),
        _contact(
          id: 'recent',
          name: 'Companion',
          type: ContactType.chat,
          key: companionKey,
          lastAdvert: now.subtract(const Duration(minutes: 5)),
          latE6: 51510000,
          lonE6: -1200000,
        ),
      ]);
      final tiles = FakeMapTileProvider();
      await tester.pumpWidget(
        _app(
          LoraScanPage(
            model: controller.model,
            controller: controller,
            mapTileProvider: tiles,
          ),
        ),
      );
      await tester.pump();
      await _startScan(tester);
      expect(controller.loraScan.phase, LoraScanPhase.scanning);
      final tag = controller.loraScan.tag!;
      await _emit(
        tester,
        transport,
        _pushFrame(
          payload: _discoveryPayload(tag: tag, pubkey: knownKey),
        ),
      );
      await _emit(
        tester,
        transport,
        _pushFrame(
          payload: _discoveryPayload(
            tag: tag,
            pubkey: unknownKey,
            nodeType: AdvertType.sensor,
          ),
        ),
      );
      expect(controller.loraScan.phase, LoraScanPhase.scanning);
      expect(controller.loraScan.tag, tag);
      expect(controller.loraScan.error, isNull);
      expect(controller.loraScan.answers, hasLength(2));
      expect(controller.loraScan.answers.first.identityHex, knownIdentity);

      // A known answer opens its normal contact detail page.
      final knownRow = find.byKey(
        ValueKey<String>('lora-scan-answer-$knownIdentity'),
      );
      await tester.ensureVisible(knownRow);
      await tester.tap(knownRow);
      await tester.pumpAndSettle();
      expect(find.byType(ContactDetailPage), findsOneWidget);
      expect(find.text('Hilltop'), findsWidgets);

      await tester.pageBack();
      await tester.pumpAndSettle();

      // Its map action opens the marker-centred map, not a new ad-hoc view.
      final mapButton = find.byKey(
        ValueKey<String>('lora-scan-answer-map-$knownIdentity'),
      );
      await tester.ensureVisible(mapButton);
      await tester.tap(mapButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(MapPage), findsOneWidget);
      expect(find.text('Hilltop'), findsWidgets);
      expect(tiles.requests, greaterThan(0));

      await tester.pageBack();
      await tester.pumpAndSettle();

      // An unknown node with a full key opens the add-contact form prefilled
      // with its key and advertised type; no message or telemetry action exists.
      final unknownRow = find.byKey(
        ValueKey<String>('lora-scan-answer-${hexOf(unknownKey.sublist(0, 8))}'),
      );
      await tester.ensureVisible(unknownRow);
      await tester.tap(unknownRow);
      await tester.pumpAndSettle();
      expect(find.byType(ContactEditPage), findsOneWidget);
      final fields = tester.widgetList<TextField>(find.byType(TextField));
      expect(
        fields.any((TextField f) => f.controller?.text == hexOf(unknownKey)),
        isTrue,
      );
      expect(find.text('Sensor'), findsWidgets);

      await tester.pageBack();
      await tester.pumpAndSettle();

      // A Recently heard contact opens its normal contact detail page too.
      final heardRow = find.byKey(
        const ValueKey<String>('lora-scan-heard-recent'),
      );
      await tester.ensureVisible(heardRow);
      await tester.tap(heardRow);
      await tester.pumpAndSettle();
      expect(find.byType(ContactDetailPage), findsOneWidget);
      expect(find.text('Companion'), findsWidgets);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await _close(tester, controller);
    },
  );

  testWidgets(
    'a prefix-only unknown answer is shown as not addable and offers no unsupported actions',
    (WidgetTester tester) async {
      _phone(tester, height: 1000);
      final (controller, transport) = (await tester.runAsync(_connected))!;
      controller.model.replaceContacts(<ContactView>[]);
      await tester.pumpWidget(
        _app(LoraScanPage(model: controller.model, controller: controller)),
      );
      await tester.pump();
      await _startScan(tester);
      expect(controller.loraScan.phase, LoraScanPhase.scanning);
      final tag = controller.loraScan.tag!;
      expect(tag, isNotNull);
      final prefixKey = _key(77, length: 8);
      await _emit(
        tester,
        transport,
        _pushFrame(
          payload: _discoveryPayload(
            tag: tag,
            pubkey: prefixKey,
            nodeType: AdvertType.repeater,
          ),
        ),
      );

      expect(controller.loraScan.phase, LoraScanPhase.scanning);
      expect(controller.loraScan.tag, tag);
      expect(controller.loraScan.error, isNull);
      expect(controller.loraScan.answers, hasLength(1));
      expect(controller.loraScan.answers.single.isPrefixOnly, isTrue);
      expect(find.text(strings.loraScanPrefixOnly), findsOneWidget);
      expect(find.text(strings.loraScanUnknownNode), findsOneWidget);
      expect(find.byIcon(Icons.person_add_alt_1), findsNothing);
      final row = tester.widget<ListTile>(
        find.byKey(ValueKey<String>('lora-scan-answer-${hexOf(prefixKey)}')),
      );
      expect(row.onTap, isNull);
      expect(tester.takeException(), isNull);
      await _close(tester, controller);
    },
  );
}
