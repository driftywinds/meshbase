import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/link_rssi.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/tools/signal_info.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';

import 'fake_rssi_transport.dart';
import 'fixtures.dart';
import 'menu_helpers.dart' show le16, le32, menuRadio;
import 'radio_controller_test.dart' show scriptedTransport;

typedef _Fixture = ({
  RadioController controller,
  FakeTransport inner,
  FakeRssiTransport transport,
});

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: home);

void _phone(WidgetTester tester, {Size size = const Size(360, 720)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// Stands in for a toolbar action host: only the reusable action is added.
Widget _host({
  required AppModel model,
  RadioController? controller,
  DateTime Function()? clock,
}) => _app(
  Scaffold(
    appBar: AppBar(
      title: const Text('Tools'),
      actions: <Widget>[
        SignalInfoAction(model: model, controller: controller, clock: clock),
      ],
    ),
    body: const SizedBox.expand(),
  ),
);

/// `CMD_GET_STATS` type 1 response fixture, copied from the protocol tests:
/// noise floor i16, last RSSI i8, last SNR quarter-dB i8, TX/RX airtime u32s.
List<int> _linkStatsFrame({
  int noiseFloor = -16,
  int lastRssi = -66,
  int snrQuarter = -12,
}) => <int>[
  PacketCode.stats,
  1,
  ...le16(noiseFloor),
  lastRssi & 0xFF,
  snrQuarter & 0xFF,
  ...le32(10),
  ...le32(20),
];

/// A connected radio whose BLE transport can answer RSSI and whose scripted
/// radio answers `CMD_GET_STATS` type 1. The handshake battery is 4150 mV.
Future<_Fixture> _radio({
  Future<LinkRssiReading> Function()? readRssi,
  List<int> Function()? statsReply,
}) async {
  final controller = RadioController(AppModel());
  final inner = scriptedTransport();
  final transport = FakeRssiTransport(
    inner,
    onReadLinkRssi:
        readRssi ?? () async => const LinkRssiReading.available(-56),
  );
  await controller.attach(transport);
  final base = inner.onSend!;
  inner.onSend = (Uint8List frame) {
    if (frame[0] == Command.getStats && frame[1] == 1) {
      inner.emit(statsReply?.call() ?? _linkStatsFrame());
    } else {
      base(frame);
    }
  };
  return (controller: controller, inner: inner, transport: transport);
}

Future<void> _open(WidgetTester tester, Widget host) async {
  await tester.pumpWidget(host);
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip(strings.signalInfoTitle));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('weak Bluetooth reading gives phone link advice', (tester) async {
    _phone(tester);
    final fixture = await _radio(
      readRssi: () async => const LinkRssiReading.available(-85),
    );
    await _open(
      tester,
      _host(model: fixture.controller.model, controller: fixture.controller),
    );
    expect(find.textContaining('Move the phone closer'), findsOneWidget);
    await tester.runAsync(fixture.controller.disconnect);
  });
  testWidgets('the reusable action opens three labelled groups on a phone', (
    tester,
  ) async {
    _phone(tester);
    final fixture = await _radio();
    final captured = DateTime(2026, 12, 17, 14, 5, 9);

    await _open(
      tester,
      _host(
        model: fixture.controller.model,
        controller: fixture.controller,
        clock: () => captured,
      ),
    );

    expect(find.byType(SignalInfoSheet), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text(strings.signalInfoTitle), findsOneWidget);
    expect(find.text(strings.signalBleSection), findsOneWidget);
    expect(find.text(strings.signalRfSection), findsOneWidget);
    expect(find.text(strings.signalBatterySection), findsOneWidget);

    expect(find.text('Phone-to-radio connection'), findsOneWidget);
    expect(
      [
        strings.signalNoRadioBody,
        strings.signalBleScope,
        strings.signalBleSection,
      ].join(),
      isNot(contains('\u2194')),
    );
    // BLE link: exact dBm and the qualitative bars.
    expect(find.text('-56 dBm'), findsOneWidget);
    expect(find.textContaining('Move the phone closer'), findsNothing);
    expect(find.text('Strong'), findsOneWidget);
    for (var bar = 1; bar <= 4; bar++) {
      expect(
        find.byKey(ValueKey<String>('signal-ble-bar-$bar-on')),
        findsOneWidget,
      );
    }
    expect(find.text(strings.signalBleProvenance('14:05:09')), findsOneWidget);
    expect(find.text(strings.signalBleScope), findsNothing);
    expect(find.text(strings.signalBleBarsNote), findsNothing);
    await tester.tap(find.byKey(const ValueKey<String>('signal-caveats-BLE')));
    await tester.pump();
    expect(find.text(strings.signalBleScope), findsOneWidget);
    expect(find.text(strings.signalBleBarsNote), findsOneWidget);
    expect(find.text(strings.signalBleCapturedAt('14:05:09')), findsOneWidget);

    // Radio-wide LoRa RF stats: last RSSI, last SNR and noise floor.
    expect(find.text('-66 dBm'), findsOneWidget);
    expect(find.text('-3.00 dB'), findsOneWidget);
    expect(find.text('-16 dBm'), findsOneWidget);
    expect(find.text(strings.signalRfProvenance('14:05:09')), findsOneWidget);
    expect(find.text(strings.signalRfScope), findsNothing);
    expect(find.text(strings.signalRfCapturedAt('14:05:09')), findsNothing);
    final rfInfo = find.byKey(const ValueKey<String>('signal-caveats-RF'));
    await tester.ensureVisible(rfInfo);
    await tester.pumpAndSettle();
    await tester.tap(rfInfo);
    await tester.pumpAndSettle();
    expect(find.text(strings.signalRfScope), findsOneWidget);
    expect(find.text(strings.signalRfCapturedAt('14:05:09')), findsOneWidget);

    // Radio battery: volts from the latest batteryMv, never a percentage.
    expect(find.text('4.15 V'), findsOneWidget);
    expect(find.text(strings.signalBatteryProvenance), findsOneWidget);
    expect(find.textContaining('last device info read'), findsOneWidget);
    expect(find.text(strings.signalBatteryScope), findsNothing);
    expect(find.text(strings.signalBatteryFreshness), findsNothing);
    final batteryInfo = find.byKey(
      const ValueKey<String>('signal-caveats-battery'),
    );
    await tester.ensureVisible(batteryInfo);
    await tester.pumpAndSettle();
    await tester.tap(batteryInfo);
    await tester.pumpAndSettle();
    expect(find.text(strings.signalBatteryScope), findsOneWidget);
    expect(find.text(strings.signalBatteryFreshness), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);

    // Each fresh capture carries its own timestamp and is not continuous.
    expect(find.text(strings.signalBleProvenance('14:05:09')), findsOneWidget);
    expect(find.text(strings.signalRfProvenance('14:05:09')), findsOneWidget);

    final semantics = tester.ensureSemantics();
    expect(
      tester
          .getSemantics(find.byKey(const ValueKey<String>('signal-ble-bars')))
          .label,
      strings.signalBleBarsSemantics(4, 'Strong'),
    );
    semantics.dispose();

    expect(fixture.transport.reads, 1);
    expect(
      fixture.inner.sent
          .where((Uint8List f) => f[0] == Command.getStats && f[1] == 1)
          .length,
      1,
    );
    await tester.runAsync(fixture.controller.disconnect);
  });

  testWidgets('the sheet shows loading until both reads settle', (
    tester,
  ) async {
    _phone(tester);
    final rssi = Completer<LinkRssiReading>();
    final fixture = await _radio(readRssi: () => rssi.future);

    await tester.pumpWidget(
      _host(
        model: fixture.controller.model,
        controller: fixture.controller,
        clock: () => DateTime(2026, 12, 17, 14, 5, 9),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(strings.signalInfoTitle));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byType(SignalInfoSheet), findsOneWidget);
    expect(find.text(strings.signalReading), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text(strings.signalBleSection), findsNothing);
    expect(find.text('-66 dBm'), findsNothing);

    rssi.complete(const LinkRssiReading.available(-58));
    await tester.pumpAndSettle();

    expect(find.text(strings.signalReading), findsNothing);
    expect(find.text('-58 dBm'), findsOneWidget);
    expect(find.text('-66 dBm'), findsOneWidget);
    expect(find.text('4.15 V'), findsOneWidget);
    await tester.runAsync(fixture.controller.disconnect);
  });

  testWidgets('Refresh re-reads RSSI and stats and updates their freshness', (
    tester,
  ) async {
    _phone(tester);
    var reply = _linkStatsFrame();
    final fixture = await _radio(statsReply: () => reply);
    var reads = 0;
    fixture.transport.onReadLinkRssi = () async {
      reads++;
      return LinkRssiReading.available(reads == 1 ? -56 : -75);
    };
    var now = DateTime(2026, 12, 17, 14, 5, 9);

    await _open(
      tester,
      _host(
        model: fixture.controller.model,
        controller: fixture.controller,
        clock: () => now,
      ),
    );
    expect(find.text('-56 dBm'), findsOneWidget);
    expect(find.text('Strong'), findsOneWidget);

    now = DateTime(2026, 12, 17, 14, 6, 10);
    reply = _linkStatsFrame(noiseFloor: -92, lastRssi: -72, snrQuarter: 5);
    await tester.tap(find.byKey(const ValueKey<String>('signal-info-refresh')));
    await tester.pumpAndSettle();

    expect(reads, 2);
    expect(
      fixture.inner.sent
          .where((Uint8List f) => f[0] == Command.getStats && f[1] == 1)
          .length,
      2,
    );
    expect(find.text('-56 dBm'), findsNothing);
    expect(find.text('-75 dBm'), findsOneWidget);
    expect(find.text('Fair'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('signal-ble-bar-2-on')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('signal-ble-bar-3-off')),
      findsOneWidget,
    );
    expect(find.text('-66 dBm'), findsNothing);
    expect(find.text('-72 dBm'), findsOneWidget);
    expect(find.text('1.25 dB'), findsOneWidget);
    expect(find.text('-92 dBm'), findsOneWidget);
    expect(find.text(strings.signalBleProvenance('14:06:10')), findsOneWidget);
    expect(find.text(strings.signalRfProvenance('14:06:10')), findsOneWidget);
    expect(find.textContaining('14:05:09'), findsNothing);
    await tester.runAsync(fixture.controller.disconnect);
  });

  testWidgets('a transport without RSSI reports BLE unavailable only', (
    tester,
  ) async {
    _phone(tester);
    final (controller, _) = await menuRadio();

    await _open(
      tester,
      _host(
        model: controller.model,
        controller: controller,
        clock: () => DateTime(2026, 12, 17, 14, 5, 9),
      ),
    );

    expect(find.text(strings.signalBleRssiUnavailable), findsOneWidget);
    expect(find.text(strings.signalRssiUnsupported), findsOneWidget);
    expect(find.text('Strong'), findsNothing);
    expect(find.text('-66 dBm'), findsOneWidget);
    expect(find.text('-3.00 dB'), findsOneWidget);
    expect(find.text('-16 dBm'), findsOneWidget);
    expect(find.text('4.15 V'), findsOneWidget);
    await tester.runAsync(controller.disconnect);
  });

  testWidgets('a BLE RSSI error leaves RF stats and battery visible', (
    tester,
  ) async {
    _phone(tester);
    final fixture = await _radio(
      readRssi: () async => throw StateError('GATT busy'),
    );

    await _open(
      tester,
      _host(
        model: fixture.controller.model,
        controller: fixture.controller,
        clock: () => DateTime(2026, 12, 17, 14, 5, 9),
      ),
    );

    expect(find.text(strings.signalBleRssiUnavailable), findsOneWidget);
    expect(find.text(strings.signalRssiReadError), findsOneWidget);
    expect(find.text('-66 dBm'), findsOneWidget);
    expect(find.text('-3.00 dB'), findsOneWidget);
    expect(find.text('4.15 V'), findsOneWidget);
    // The failed group has no dBm or bars to mistake for a measurement.
    expect(find.byKey(const ValueKey<String>('signal-ble-bars')), findsNothing);
    expect(find.text(strings.signalBleCapturedAt('14:05:09')), findsNothing);
    await tester.runAsync(fixture.controller.disconnect);
  });

  testWidgets('a disconnected RSSI status is shown unavailable in its group', (
    tester,
  ) async {
    _phone(tester);
    final fixture = await _radio(
      readRssi: () async =>
          const LinkRssiReading.unavailable(LinkRssiStatus.disconnected),
    );

    await _open(
      tester,
      _host(
        model: fixture.controller.model,
        controller: fixture.controller,
        clock: () => DateTime(2026, 12, 17, 14, 5, 9),
      ),
    );

    expect(find.text(strings.signalBleRssiUnavailable), findsOneWidget);
    expect(find.text(strings.signalRssiDisconnected), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('signal-ble-bars')), findsNothing);
    expect(find.text('-66 dBm'), findsOneWidget);
    expect(find.text('-3.00 dB'), findsOneWidget);
    expect(find.text('4.15 V'), findsOneWidget);
    await tester.runAsync(fixture.controller.disconnect);
  });

  testWidgets('an unsupported RF stats reply keeps BLE RSSI and battery', (
    tester,
  ) async {
    _phone(tester);
    final fixture = await _radio(
      statsReply: () => <int>[PacketCode.error, ErrorCode.unsupportedCommand],
    );

    await _open(
      tester,
      _host(
        model: fixture.controller.model,
        controller: fixture.controller,
        clock: () => DateTime(2026, 12, 17, 14, 5, 9),
      ),
    );

    expect(find.text(strings.signalRfUnavailable), findsOneWidget);
    expect(find.text(strings.firmwareUnsupported), findsOneWidget);
    expect(find.text(strings.lastRssiRow), findsNothing);
    expect(find.text(strings.lastSnrRow), findsNothing);
    expect(find.text(strings.noiseFloorRow), findsNothing);
    expect(find.text('-56 dBm'), findsOneWidget);
    expect(find.text('Strong'), findsOneWidget);
    expect(find.text('4.15 V'), findsOneWidget);
    expect(find.text(strings.signalRfCapturedAt('14:05:09')), findsNothing);
    await tester.runAsync(fixture.controller.disconnect);
  });

  testWidgets('a malformed RF stats reply is reported as a stats error', (
    tester,
  ) async {
    _phone(tester);
    final fixture = await _radio(statsReply: () => <int>[PacketCode.stats, 7]);

    await _open(
      tester,
      _host(
        model: fixture.controller.model,
        controller: fixture.controller,
        clock: () => DateTime(2026, 12, 17, 14, 5, 9),
      ),
    );

    expect(find.text(strings.signalRfUnavailable), findsOneWidget);
    expect(
      find.text('The radio did not complete that. Try again.'),
      findsOneWidget,
    );
    expect(find.text('-56 dBm'), findsOneWidget);
    expect(find.text('4.15 V'), findsOneWidget);
    expect(find.text(strings.lastRssiRow), findsNothing);
    await tester.runAsync(fixture.controller.disconnect);
  });

  testWidgets('no controller shows the no-radio state after opening', (
    tester,
  ) async {
    _phone(tester);
    await _open(tester, _host(model: AppModel()));

    expect(find.byType(SignalInfoSheet), findsOneWidget);
    expect(find.text(strings.signalNoRadioTitle), findsOneWidget);
    expect(find.text(strings.signalNoRadioBody), findsOneWidget);
    expect(find.text(strings.signalBleSection), findsNothing);
    expect(find.text(strings.signalRfSection), findsNothing);
    expect(find.text(strings.signalBatterySection), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('a disconnected remembered radio does not show stale battery', (
    tester,
  ) async {
    _phone(tester);
    final model = testModel()..setConnection(RadioConnection.disconnected);
    await _open(
      tester,
      _host(model: model, controller: RadioController(model)),
    );

    expect(find.text(strings.signalNoRadioTitle), findsOneWidget);
    expect(find.text(strings.signalBatterySection), findsNothing);
    expect(find.text('4.15 V'), findsNothing);
    expect(find.text('-66 dBm'), findsNothing);
  });

  testWidgets('losing the link while open replaces readings with no-radio', (
    tester,
  ) async {
    _phone(tester);
    final fixture = await _radio();
    await _open(
      tester,
      _host(
        model: fixture.controller.model,
        controller: fixture.controller,
        clock: () => DateTime(2026, 12, 17, 14, 5, 9),
      ),
    );
    expect(find.text('-56 dBm'), findsOneWidget);
    expect(find.text('-66 dBm'), findsOneWidget);
    expect(find.text('4.15 V'), findsOneWidget);

    await tester.runAsync(fixture.controller.disconnect);
    await tester.pumpAndSettle();

    expect(find.text(strings.signalNoRadioTitle), findsOneWidget);
    expect(find.text(strings.signalBleSection), findsNothing);
    expect(find.text('-56 dBm'), findsNothing);
    expect(find.text('-66 dBm'), findsNothing);
    expect(find.text('4.15 V'), findsNothing);
    expect(
      tester
          .widget<IconButton>(
            find.byKey(const ValueKey<String>('signal-info-refresh')),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets(
    'a connected radio without a device reading says battery unavailable',
    (tester) async {
      _phone(tester);
      final fixture = await _radio();
      await _open(
        tester,
        _host(
          model: fixture.controller.model,
          controller: fixture.controller,
          clock: () => DateTime(2026, 12, 17, 14, 5, 9),
        ),
      );
      expect(find.text('4.15 V'), findsOneWidget);

      fixture.controller.model.device = null;
      fixture.controller.model.touch();
      await tester.pump();

      expect(find.text(strings.signalBatteryUnavailableTitle), findsOneWidget);
      expect(find.text(strings.signalBatteryUnavailable), findsOneWidget);
      expect(find.text('4.15 V'), findsNothing);
      expect(find.text('-56 dBm'), findsOneWidget);
      expect(find.text('-66 dBm'), findsOneWidget);
      await tester.runAsync(fixture.controller.disconnect);
    },
  );

  testWidgets('Signal Info fits a narrow phone with theme-token bars', (
    tester,
  ) async {
    _phone(tester, size: const Size(320, 568));
    final fixture = await _radio();

    await _open(
      tester,
      _host(
        model: fixture.controller.model,
        controller: fixture.controller,
        clock: () => DateTime(2026, 12, 17, 14, 5, 9),
      ),
    );

    expect(find.byType(SignalInfoSheet), findsOneWidget);
    expect(tester.takeException(), isNull);

    final bars = tester.widget<Container>(
      find.byKey(const ValueKey<String>('signal-ble-bar-4-on')),
    );
    final decoration = bars.decoration! as BoxDecoration;
    expect(decoration.color, MeshbasePalette.dark.accent);
    expect(find.text(strings.signalRfSection).hitTestable(), findsOneWidget);
    expect(find.byTooltip(strings.signalCaveatsLabel('BLE')), findsOneWidget);
    final bleInfo = find.byKey(const ValueKey<String>('signal-caveats-BLE'));
    await tester.tap(bleInfo);
    await tester.pumpAndSettle();
    final details = find.text(strings.signalBleScope).hitTestable();
    await tester.ensureVisible(details);
    await tester.pumpAndSettle();
    expect(details, findsOneWidget);
    await tester.ensureVisible(bleInfo);
    await tester.pumpAndSettle();
    await tester.tap(bleInfo);
    await tester.pump();
    expect(details.hitTestable(), findsNothing);
    await tester.runAsync(fixture.controller.disconnect);
  });
}
