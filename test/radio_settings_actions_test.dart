import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/settings/radio_settings_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'fake_device_location.dart';
import 'map_helpers.dart';
import 'menu_helpers.dart';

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
  await tester.tap(find.text(Strings.saveAction));
  await tester.pumpAndSettle();
}

Future<void> _confirmParams(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey<String>('radio-params-confirm')));
  await tester.pumpAndSettle();
}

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
    await tester.tap(find.text(Strings.bandwidthLabel));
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
    // stored integer; a wrong denominator stays in the prompt.
    await tester.tap(find.text(Strings.codingRateLabel));
    await tester.pumpAndSettle();
    expect(find.textContaining('now 5/5'), findsOneWidget);
    await _save(tester, '6/6');
    expect(find.text(Strings.invalidValue), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await _save(tester, '6/5');
    await _confirmParams(tester);
    final current = controller.model.device!;
    expect(
      transport.sent
          .where((Uint8List f) => f[0] == Command.setRadioParams)
          .last,
      Commands.setRadioParams(
        freqKhz: current.freqKhz,
        bandwidthHz: current.bwHz,
        spreadingFactor: current.sf,
        codingRate: 6,
        repeat: current.repeat,
      ).encode(),
    );
    await _drainSnackbars(tester);

    // TX power: out of range keeps the prompt open with the error inline,
    // then accepted.
    await tester.tap(find.text(Strings.txPowerLabel));
    await tester.pumpAndSettle();
    await _save(tester, '99');
    expect(
      tester.widget<TextField>(find.byType(TextField)).decoration!.errorText,
      Strings.txPowerRangeError,
    );
    expect(find.byType(TextField), findsOneWidget);
    await _save(tester, '20');
    expect(find.text(Strings.radioParamsWarningTitle), findsOneWidget);
    await _confirmParams(tester);
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.setTxPower).single,
      Commands.setTxPower(20).encode(),
    );
    await _drainSnackbars(tester);

    // Device time: read the radio clock, set to phone time, then show a
    // subsequent radio report (if any) so the row can reflect the result.
    final timeBefore = transport.sent
        .where((Uint8List f) => f[0] == Command.setDeviceTime)
        .length;
    final clock = DateTime.fromMillisecondsSinceEpoch(1700000000 * 1000);
    String formatClock(DateTime t) =>
        '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')} '
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';
    await tester.tap(find.text(Strings.deviceTimeRow));
    await tester.pumpAndSettle();
    expect(find.text(Strings.timeReadTitle), findsOneWidget);
    expect(find.text(formatClock(clock)), findsNWidgets(2));
    await tester.tap(find.text(Strings.setTimeToNowAction));
    await tester.pumpAndSettle();
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.setDeviceTime),
      hasLength(timeBefore + 1),
    );
    expect(find.text(Strings.timeSet), findsOneWidget);
    // The radio acknowledges the write; the settings row shows the clock
    // that was acknowledged rather than the previously read value.
    expect(find.text(formatClock(clock)), findsNothing);
    expect(find.textContaining('${DateTime.now().year}-'), findsOneWidget);
    await _drainSnackbars(tester);

    // Node name: empty is refused inline and keeps the prompt open, a name
    // is written.
    await tester.tap(find.text(Strings.nodeNameLabel));
    await tester.pumpAndSettle();
    await _save(tester, '');
    expect(find.text(Strings.invalidValue), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.text(Strings.cancelAction));
    await tester.pumpAndSettle();
    await _drainSnackbars(tester);
    await tester.tap(find.text(Strings.nodeNameLabel));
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
    await tester.tap(find.text(Strings.frequencyLabel));
    await tester.pumpAndSettle();
    expect(find.text('MHz, 150.000 to 2500.000 · now 867.200'), findsOneWidget);
    await _save(tester, '3000.000');
    expect(find.text(Strings.invalidValue), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '3000.000',
      reason: 'the rejected draft must not be thrown away',
    );
    await tester.tap(find.text(Strings.cancelAction));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);

    // Radio location: the row opens the map picker, whose manual dialog
    // rejects a non-numeric latitude inline and accepts valid coordinates.
    await tester.tap(find.text(Strings.locationRow));
    await tester.pumpAndSettle();
    expect(find.text(Strings.locationPickerTitle), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey<String>('location-enter-manually')),
    );
    await tester.pumpAndSettle();
    expect(find.text(Strings.locationManualTitle), findsOneWidget);
    final manualLatitude = find.byKey(
      const ValueKey<String>('location-coordinates-latitude'),
    );
    final manualLongitude = find.byKey(
      const ValueKey<String>('location-coordinates-longitude'),
    );
    final manualApply = find.byKey(
      const ValueKey<String>('location-coordinates-apply'),
    );
    await tester.enterText(manualLatitude, 'not-a-place');
    await tester.enterText(manualLongitude, '20.25');
    await tester.tap(manualApply);
    await tester.pumpAndSettle();
    expect(find.text(Strings.locationManualTitle), findsOneWidget);
    expect(
      tester.widget<TextField>(manualLatitude).decoration!.errorText,
      Strings.locationLatitudeHelper,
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
    await tester.tap(find.text(Strings.sendAdvertZeroHop));
    await tester.pumpAndSettle();
    expect(find.text(Strings.advertQueuedZeroHop), findsOneWidget);
    await _drainSnackbars(tester);
    await tester.tap(find.text(Strings.sendAdvertFlood));
    await tester.pumpAndSettle();
    expect(
      find.text(Strings.advertQueuedFlood(Strings.advertFloodScope)),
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
    await tester.ensureVisible(find.text(Strings.pathHashModeLabel));
    await tester.tap(find.text(Strings.pathHashModeLabel));
    await tester.pumpAndSettle();
    await _save(tester, '9');
    expect(find.text(Strings.invalidValue), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).decoration!.helperText,
      contains('bytes'),
    );
    await tester.tap(find.text(Strings.cancelAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.pathHashModeLabel));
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
    await tester.tap(find.text(Strings.floodScopeRow));
    await tester.pumpAndSettle();
    await _save(tester, 'bad');
    expect(find.text(Strings.invalidValue), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.text(Strings.cancelAction));
    await tester.pumpAndSettle();
    await _drainSnackbars(tester);
    await tester.tap(find.text(Strings.floodScopeRow));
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
    await tester.tap(find.text(Strings.sessionScopeRow));
    await tester.pumpAndSettle();
    expect(find.text(Strings.floodScopeAction), findsOneWidget);
    await tester.tap(find.text(Strings.setSessionKeyAction));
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
    await tester.tap(find.text(Strings.autoAddRow));
    await tester.pumpAndSettle();
    await _save(tester, 'bad');
    expect(find.text(Strings.invalidValue), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.text(Strings.cancelAction));
    await tester.pumpAndSettle();
    await _drainSnackbars(tester);
    await tester.tap(find.text(Strings.autoAddRow));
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
    await tester.tap(find.text(Strings.allowedRepeatRow));
    await tester.pumpAndSettle();
    expect(find.textContaining('433.000 MHz'), findsWidgets);
    await tester.tap(find.text(Strings.closeAction));
    await tester.pumpAndSettle();

    // Other parameters.
    await tester.tap(find.text(Strings.otherParamsRow));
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
    await tester.tap(find.text(Strings.tuningRow));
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
}
