import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/settings/radio_settings_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';

import 'fake_device_location.dart';
import 'map_helpers.dart';
import 'menu_helpers.dart';
import 'radio_controller_test.dart' show scriptedTransport;

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: home);

void _bigScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 5600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _drainSnackbars(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.tap(find.text(strings.saveAction));
  await tester.pumpAndSettle();
}

Future<void> _confirmParams(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey<String>('radio-params-confirm')));
  await tester.pumpAndSettle();
}

/// A second transport for the same scripted handshake, standing in for the
/// radio after a reconnect. It answers no clock read at all.
FakeTransport _handshakeTransport() => scriptedTransport();

void main() {
  testWidgets('every radio setting row opens, validates and writes', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio();
    final deviceLocation = FakeDeviceLocationService();
    final device = controller.model.device!;
    await tester.pumpWidget(
      _app(
        RadioSettingsPage(
          controller: controller,
          deviceLocation: deviceLocation,
          mapTileProvider: FakeMapTileProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Bandwidth.
    await tester.tap(find.text(strings.bandwidthLabel));
    await tester.pumpAndSettle();
    await _save(tester, '125.0');
    await _confirmParams(tester);
    expect(
      transport.sent
          .where((Uint8List f) => f[0] == Command.setRadioParams)
          .last,
      Commands.setRadioParams(
        freqKhz: device.freqKhz,
        bandwidthHz: 125000,
        spreadingFactor: device.sf,
        codingRate: device.cr,
        repeat: device.repeat,
      ).encode(),
    );
    await _drainSnackbars(tester);

    // Coding rate: the editor asks for the displayed fraction (6/5), not the
    // stored integer; a wrong denominator stays in the prompt. Fractions with
    // whitespace around the slash pass validation and must save the parsed
    // integer rather than throwing after the prompt closed.
    Future<void> expectCodingRateSaved(String draft, int stored) async {
      await tester.pumpAndSettle();
      // A draft that was refused stays in the still-open prompt.
      if (find.byType(AlertDialog).evaluate().isEmpty) {
        await tester.tap(find.text(strings.codingRateLabel));
        await tester.pumpAndSettle();
      }
      expect(find.byType(TextField), findsOneWidget);
      final wiresBefore = transport.sent
          .where((Uint8List f) => f[0] == Command.setRadioParams)
          .length;
      await _save(tester, draft);
      final confirm = find.byKey(
        const ValueKey<String>('radio-params-confirm'),
      );
      if (confirm.evaluate().isNotEmpty) {
        await tester.tap(confirm);
        await tester.pumpAndSettle();
      }
      expect(find.byType(AlertDialog), findsNothing);
      final current = controller.model.device!;
      expect(
        transport.sent.where((Uint8List f) => f[0] == Command.setRadioParams),
        hasLength(wiresBefore + 1),
        reason: 'accepted draft "$draft" must send exactly one SET',
      );
      expect(
        transport.sent
            .where((Uint8List f) => f[0] == Command.setRadioParams)
            .last,
        Commands.setRadioParams(
          freqKhz: current.freqKhz,
          bandwidthHz: current.bwHz,
          spreadingFactor: current.sf,
          codingRate: stored,
          repeat: current.repeat,
        ).encode(),
      );
      await _drainSnackbars(tester);
    }

    await tester.tap(find.text(strings.codingRateLabel));
    await tester.pumpAndSettle();
    expect(find.textContaining('now 5/5'), findsOneWidget);
    for (final wrong in <String>['6/6', '4 / 5', '9/5', '6/5/5', '6 / 6']) {
      await _save(tester, wrong);
      expect(find.text(strings.invalidValue), findsOneWidget, reason: wrong);
      expect(find.byType(TextField), findsOneWidget, reason: wrong);
    }
    for (final (draft, stored) in <(String, int)>[
      ('6 / 5', 6),
      ('6/ 5', 6),
      (' 6/5 ', 6),
      ('6', 6),
      (' 7 ', 7),
      (' 8/5 ', 8),
      ('8 / 5', 8),
      ('5', 5),
      (' 5 / 5 ', 5),
    ]) {
      await expectCodingRateSaved(draft, stored);
    }

    // TX power: out of range keeps the prompt open with the error inline,
    // then accepted.
    await tester.tap(find.text(strings.txPowerLabel));
    await tester.pumpAndSettle();
    await _save(tester, '99');
    expect(
      tester.widget<TextField>(find.byType(TextField)).decoration!.errorText,
      strings.txPowerRangeError,
    );
    expect(find.byType(TextField), findsOneWidget);
    await _save(tester, '20');
    expect(find.text(strings.radioParamsWarningTitle), findsOneWidget);
    await _confirmParams(tester);
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.setTxPower).single,
      Commands.setTxPower(20).encode(),
    );
    await _drainSnackbars(tester);

    // Device time: read the radio clock, set to phone time, then read back.
    final timeBefore = transport.sent
        .where((Uint8List f) => f[0] == Command.setDeviceTime)
        .length;
    final clock = DateTime.fromMillisecondsSinceEpoch(1700000000 * 1000);
    String formatClock(DateTime t) =>
        '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')} '
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';
    await tester.tap(find.text(strings.deviceTimeRow));
    await tester.pumpAndSettle();
    expect(find.text(strings.timeReadTitle), findsOneWidget);
    expect(find.text(formatClock(clock)), findsNWidgets(2));
    final clockReadsBeforeWrite = transport.sent
        .where((Uint8List f) => f[0] == Command.getDeviceTime)
        .length;
    await tester.tap(find.text(strings.setTimeToNowAction));
    await tester.pumpAndSettle();
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.setDeviceTime),
      hasLength(timeBefore + 1),
    );
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.getDeviceTime),
      hasLength(clockReadsBeforeWrite + 1),
    );
    expect(find.text(strings.timeSet), findsOneWidget);
    // The fake radio keeps answering the original clock even after the set:
    // the row shows that read-back, not the phone clock that was sent.
    expect(find.text(formatClock(clock)), findsOneWidget);
    expect(find.textContaining('${DateTime.now().year}-'), findsNothing);
    await _drainSnackbars(tester);

    // Node name: empty is refused inline and keeps the prompt open, a name
    // is written.
    await tester.tap(find.text(strings.nodeNameLabel));
    await tester.pumpAndSettle();
    await _save(tester, '');
    expect(find.text(strings.invalidValue), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.text(strings.cancelAction));
    await tester.pumpAndSettle();
    await _drainSnackbars(tester);
    await tester.tap(find.text(strings.nodeNameLabel));
    await tester.pumpAndSettle();
    await _save(tester, 'renamed');
    expect(
      transport.sent
          .where((Uint8List f) => f[0] == Command.setAdvertName)
          .single,
      Commands.setAdvertName('renamed').encode(),
    );
    await _drainSnackbars(tester);

    // Frequency: the helper names MHz, the accepted range and the current
    // value; out-of-range text stays in the prompt with the error inline.
    await tester.tap(find.text(strings.frequencyLabel));
    await tester.pumpAndSettle();
    expect(find.text('MHz, 150.000 to 2500.000 · now 867.200'), findsOneWidget);
    await _save(tester, '3000.000');
    expect(find.text(strings.invalidValue), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '3000.000',
      reason: 'the rejected draft must not be thrown away',
    );
    await tester.tap(find.text(strings.cancelAction));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);

    // Radio location: the row opens the map picker, whose manual dialog
    // rejects a non-numeric latitude inline and accepts valid coordinates.
    await tester.tap(find.text(strings.locationRow));
    await tester.pumpAndSettle();
    expect(find.text(strings.locationPickerTitle), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey<String>('location-enter-manually')),
    );
    await tester.pumpAndSettle();
    expect(find.text(strings.locationManualTitle), findsOneWidget);
    final manualLatitude = find.byKey(
      const ValueKey<String>('location-coordinates-latitude'),
    );
    final manualLongitude = find.byKey(
      const ValueKey<String>('location-coordinates-longitude'),
    );
    final manualApply = find.byKey(
      const ValueKey<String>('location-coordinates-apply'),
    );
    expect(
      tester.getTopLeft(manualLongitude).dy -
          tester.getBottomLeft(manualLatitude).dy,
      greaterThanOrEqualTo(16),
    );
    await tester.enterText(manualLatitude, 'not-a-place');
    await tester.enterText(manualLongitude, '20.25');
    await tester.tap(manualApply);
    await tester.pumpAndSettle();
    expect(find.text(strings.locationManualTitle), findsOneWidget);
    expect(
      tester.widget<TextField>(manualLatitude).decoration!.errorText,
      strings.locationLatitudeHelper,
    );
    await tester.enterText(manualLatitude, '10.5');
    await tester.tap(manualApply);
    await tester.pumpAndSettle();
    expect(find.text('10.50000, 20.25000'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('location-set')));
    await tester.pumpAndSettle();
    expect(
      transport.sent
          .where((Uint8List f) => f[0] == Command.setAdvertLatLon)
          .single,
      Commands.setAdvertLatLon(latE6: 10500000, lonE6: 20250000).encode(),
    );
    await _drainSnackbars(tester);

    // Both self-advert rows.
    await tester.tap(find.text(strings.sendAdvertZeroHop));
    await tester.pumpAndSettle();
    expect(find.text(strings.advertQueuedZeroHop), findsOneWidget);
    await _drainSnackbars(tester);
    await tester.tap(find.text(strings.sendAdvertFlood));
    await tester.pumpAndSettle();
    expect(
      find.text(strings.advertQueuedFlood(strings.advertFloodScope)),
      findsOneWidget,
    );
    final adverts = transport.sent
        .where((Uint8List f) => f[0] == Command.sendSelfAdvert)
        .toList();
    // Renaming sends one zero-hop advert; the two manual rows add two more.
    expect(adverts, hasLength(3));
    expect(adverts.first.length, 1);
    expect(adverts[1].length, 1);
    expect(adverts.last, hasLength(2));
    expect(adverts.last[1], 1);
    for (var i = 0; i < 3; i++) {
      await _drainSnackbars(tester);
    }

    // Path hash mode: invalid input stays in the prompt with the error beside
    // the field, then a valid value is written.
    await tester.ensureVisible(find.text(strings.pathHashModeLabel));
    await tester.tap(find.text(strings.pathHashModeLabel));
    await tester.pumpAndSettle();
    await _save(tester, '9');
    expect(find.text(strings.invalidValue), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).decoration!.helperText,
      contains('bytes'),
    );
    await tester.tap(find.text(strings.cancelAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.pathHashModeLabel));
    await tester.pumpAndSettle();
    final beforeHash = transport.sent
        .where((Uint8List f) => f[0] == Command.setPathHashMode)
        .length;
    final hashField = tester.widget<TextField>(find.byType(TextField));
    final nowBytes = RegExp(r'now (\d+) bytes')
        .firstMatch(hashField.decoration!.helperText!)!
        .group(1)!;
    expect(int.parse(hashField.controller!.text), int.parse(nowBytes));
    final nextBytes = int.parse(nowBytes) == 3 ? 2 : int.parse(nowBytes) + 1;
    await _save(tester, '$nextBytes');
    expect(
      transport.sent
          .where((Uint8List f) => f[0] == Command.setPathHashMode)
          .length,
      beforeHash + 1,
    );
    expect(
      transport.sent
          .where((Uint8List f) => f[0] == Command.setPathHashMode)
          .last,
      // The row displays bytes, while firmware stores hash size - 1.
      Commands.setPathHashMode(nextBytes - 1).encode(),
    );
    await _drainSnackbars(tester);

    // Default flood scope: invalid keeps the prompt open, then a name+key.
    await tester.tap(find.text(strings.floodScopeRow));
    await tester.pumpAndSettle();
    await _save(tester, 'bad');
    expect(find.text(strings.invalidValue), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.text(strings.cancelAction));
    await tester.pumpAndSettle();
    await _drainSnackbars(tester);
    await tester.tap(find.text(strings.floodScopeRow));
    await tester.pumpAndSettle();
    await _save(tester, 'region,${'11' * 16}');
    expect(
      transport.sent
          .where((Uint8List f) => f[0] == Command.setDefaultFloodScope)
          .single,
      Commands.setDefaultFloodScope(
        name: 'region',
        key: List<int>.filled(16, 0x11),
      ).encode(),
    );
    await _drainSnackbars(tester);

    // Session scope: dialog, then a key pair.
    await tester.tap(find.text(strings.sessionScopeRow));
    await tester.pumpAndSettle();
    expect(find.text(strings.floodScopeAction), findsOneWidget);
    await tester.tap(find.text(strings.setSessionKeyAction));
    await tester.pumpAndSettle();
    await _save(tester, '22' * 16);
    expect(
      transport.sent
          .where((Uint8List f) => f[0] == Command.setFloodScopeKey)
          .single,
      Commands.setFloodScopeKey(key: List<int>.filled(16, 0x22)).encode(),
    );
    await _drainSnackbars(tester);

    // Auto-add config.
    await tester.tap(find.text(strings.autoAddRow));
    await tester.pumpAndSettle();
    await _save(tester, 'bad');
    expect(find.text(strings.invalidValue), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.text(strings.cancelAction));
    await tester.pumpAndSettle();
    await _drainSnackbars(tester);
    await tester.tap(find.text(strings.autoAddRow));
    await tester.pumpAndSettle();
    await _save(tester, '7,2');
    expect(
      transport.sent
          .where((Uint8List f) => f[0] == Command.setAutoAddConfig)
          .single,
      Commands.setAutoAddConfig(7, 2).encode(),
    );
    await _drainSnackbars(tester);

    // Allowed repeat frequencies dialog.
    await tester.tap(find.text(strings.allowedRepeatRow));
    await tester.pumpAndSettle();
    expect(find.textContaining('433.000 MHz'), findsWidgets);
    await tester.tap(find.text(strings.closeAction));
    await tester.pumpAndSettle();

    // Other parameters.
    await tester.tap(find.text(strings.otherParamsRow));
    await tester.pumpAndSettle();
    await _save(tester, '1,3,0,2');
    expect(
      transport.sent
          .where((Uint8List f) => f[0] == Command.setOtherParams)
          .single,
      Commands.setOtherParams(
        manualAddContacts: true,
        telemetryMode: 3,
        advertLocationPolicy: 0,
        multiAcks: 2,
      ).encode(),
    );
    await _drainSnackbars(tester);

    // Tuning parameters.
    await tester.tap(find.text(strings.tuningRow));
    await tester.pumpAndSettle();
    await _save(tester, '100,200');
    expect(
      transport.sent
          .where((Uint8List f) => f[0] == Command.setTuningParams)
          .single,
      Commands.setTuningParams(
        rxDelayMilli: 100,
        airtimeFactorMilli: 200,
      ).encode(),
    );
  });

  testWidgets('coding rate validation keeps the prompt open on bad input', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio();
    await tester.pumpWidget(_app(RadioSettingsPage(controller: controller)));
    await tester.pumpAndSettle();
    final before = transport.sent
        .where((Uint8List f) => f[0] == Command.setRadioParams)
        .length;

    await tester.tap(find.text(strings.codingRateLabel));
    await tester.pumpAndSettle();
    for (final draft in <String>['6/6', '4/5', '9/5', '6/5/5', '6 / 6']) {
      await _save(tester, draft);
      expect(find.byType(TextField), findsOneWidget, reason: draft);
      expect(find.text(strings.invalidValue), findsOneWidget, reason: draft);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        draft,
      );
    }
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.setRadioParams),
      hasLength(before),
    );
  });

  group('radio clock state', () {
    String formatClock(DateTime t) =>
        '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')} '
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';

    testWidgets('an acknowledged SET is not shown as a clock reading', (
      tester,
    ) async {
      _bigScreen(tester);
      final (controller, transport) = await menuRadio();
      var clockReads = 0;
      var sets = 0;
      final base = transport.onSend!;
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.getDeviceTime) {
          clockReads++;
          // Answer the first read only; the read-back after the SET is never
          // answered, so the response timeout eventually fails it.
          if (clockReads == 1) {
            transport.emit(<int>[PacketCode.currentTime, ...le32(1700000000)]);
          }
          return;
        }
        if (frame[0] == Command.setDeviceTime) {
          sets++;
        }
        base(frame);
      };
      await tester.pumpWidget(_app(RadioSettingsPage(controller: controller)));
      await tester.pumpAndSettle();

      await tester.tap(find.text(strings.deviceTimeRow));
      await tester.pumpAndSettle();
      expect(find.text(strings.timeReadTitle), findsOneWidget);
      await tester.tap(find.text(strings.setTimeToNowAction));
      await tester.pump();
      await tester.pump();
      expect(sets, 1);
      expect(clockReads, 2);
      expect(find.text(strings.timeSet), findsNothing);
      // Let the unanswered read-back time out.
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      await tester.pump();
      await tester.pump();

      expect(clockReads, 2);
      expect(find.text(strings.timeReadTitle), findsNothing);
      expect(find.text(strings.timeNotReadLabel), findsOneWidget);
      expect(find.text(strings.timeSet), findsNothing);
      expect(find.text(strings.changeApplied), findsNothing);
      expect(find.textContaining('${DateTime.now().year}-'), findsNothing);
      await _drainSnackbars(tester);
    });

    testWidgets('a zero clock is labelled unset and offered no set action', (
      tester,
    ) async {
      _bigScreen(tester);
      final (controller, transport) = await menuRadio(clockSeconds: 0);
      final setsBefore = transport.sent
          .where((Uint8List f) => f[0] == Command.setDeviceTime)
          .length;
      await tester.pumpWidget(_app(RadioSettingsPage(controller: controller)));
      await tester.pumpAndSettle();

      await tester.tap(find.text(strings.deviceTimeRow));
      await tester.pumpAndSettle();
      expect(find.text(strings.timeZeroLabel), findsOneWidget);
      // The epoch formatted in the test machine's local zone: on a UTC CI
      // runner the old code rendered exactly this string in the settings row.
      final epochLabel = formatClock(DateTime.fromMillisecondsSinceEpoch(0));
      expect(find.text(epochLabel), findsNothing);
      final action = tester.widget<TextButton>(
        find.widgetWithText(TextButton, strings.setTimeToNowAction),
      );
      expect(action.onPressed, isNull);
      await tester.tap(find.text(strings.cancelAction));
      await tester.pumpAndSettle();
      expect(find.text(epochLabel), findsNothing);
      // The row stays "not read" rather than showing the epoch as a date.
      expect(find.text('—'), findsWidgets);
      expect(
        transport.sent.where((Uint8List f) => f[0] == Command.setDeviceTime),
        hasLength(setsBefore),
      );
    });

    testWidgets('disconnect and reconnect clear the radio clock', (
      tester,
    ) async {
      _bigScreen(tester);
      final (controller, _) = await menuRadio();
      await tester.pumpWidget(_app(RadioSettingsPage(controller: controller)));
      await tester.pumpAndSettle();

      final clock = formatClock(
        DateTime.fromMillisecondsSinceEpoch(1700000000 * 1000),
      );
      await tester.tap(find.text(strings.deviceTimeRow));
      await tester.pumpAndSettle();
      expect(find.text(strings.timeReadTitle), findsOneWidget);
      await tester.tap(find.text(strings.cancelAction));
      await tester.pumpAndSettle();
      expect(find.text(clock), findsOneWidget);

      await tester.runAsync(controller.disconnect);
      await tester.pumpAndSettle();
      expect(find.text(clock), findsNothing);

      final next = _handshakeTransport();
      await tester.runAsync(() => controller.attach(next));
      await tester.pumpAndSettle();
      expect(find.text(clock), findsNothing);
      expect(controller.model.linkGeneration, greaterThan(0));
      final row = tester.widget<ListTile>(
        find.widgetWithText(ListTile, strings.deviceTimeRow),
      );
      expect(
        find.descendant(of: find.byWidget(row), matching: find.text('—')),
        findsOneWidget,
      );
    });

    testWidgets('an in-flight GET reply is discarded after reconnect', (
      tester,
    ) async {
      _bigScreen(tester);
      final (controller, transport) = await menuRadio();
      final base = transport.onSend!;
      var clockAsked = false;
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.getDeviceTime) {
          // Leave the GET unanswered: it is still in flight.
          clockAsked = true;
          return;
        }
        base(frame);
      };
      await tester.pumpWidget(_app(RadioSettingsPage(controller: controller)));
      await tester.pumpAndSettle();

      await tester.tap(find.text(strings.deviceTimeRow));
      await tester.pump();
      expect(clockAsked, isTrue);

      final next = _handshakeTransport();
      await tester.runAsync(() async {
        await controller.disconnect();
        await controller.attach(next);
      });
      await tester.pumpAndSettle();
      final oldClock = formatClock(
        DateTime.fromMillisecondsSinceEpoch(1700000000 * 1000),
      );
      expect(find.text(oldClock), findsNothing);
      expect(find.text(strings.timeReadTitle), findsNothing);
      expect(find.textContaining('${DateTime.now().year}-'), findsNothing);
    });
  });
}
