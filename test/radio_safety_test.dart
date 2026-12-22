import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/error_text.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/settings/radio_settings_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'fixtures.dart';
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

Future<void> _openAndSave(
  WidgetTester tester,
  String label,
  String value,
) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), value);
  await tester.tap(find.text(strings.saveAction));
  await tester.pumpAndSettle();
}

/// A controller whose radio write fails with a chosen error. The page should
/// surface that honestly and must not call it a second time on its own.
class _FailingRadioController extends RadioController {
  _FailingRadioController(super.model, this.failure);

  final Object failure;
  int paramWrites = 0;

  @override
  Future<void> setRadioParams({
    required int freqKhz,
    required int bandwidthHz,
    required int spreadingFactor,
    required int codingRate,
    required bool repeat,
  }) async {
    paramWrites++;
    throw failure;
  }

  @override
  Future<void> setTxPower(int dbm) async => throw failure;

  @override
  Future<void> setAdvertName(String name) async => throw failure;

  @override
  Future<void> setAdvertLatLon({
    required int latE6,
    required int lonE6,
  }) async => throw failure;

  @override
  Future<void> setPathHashMode(int mode) async => throw failure;

  @override
  Future<void> setDefaultFloodScope({String? name, List<int>? key}) async =>
      throw failure;

  @override
  Future<void> setAutoAddConfig(int configMask, int maxHops) async =>
      throw failure;

  @override
  Future<void> setOtherParams({
    required bool manualAddContacts,
    int? telemetryMode,
    int? advertLocationPolicy,
    int? multiAcks,
  }) async => throw failure;

  @override
  Future<void> setTuningParams({
    required int rxDelayMilli,
    required int airtimeFactorMilli,
  }) async => throw failure;
}

void main() {
  testWidgets(
    'each network-changing parameter warns first; Cancel sends nothing and Confirm sends once',
    (tester) async {
      _bigScreen(tester);
      final (controller, transport) = await menuRadio();
      final device = controller.model.device!;
      await tester.pumpWidget(_app(RadioSettingsPage(controller: controller)));
      await tester.pumpAndSettle();

      int paramFrames() => transport.sent
          .where((Uint8List frame) => frame[0] == Command.setRadioParams)
          .length;

      final cases = <(String, String, int, int, int, int)>[
        (
          strings.frequencyLabel,
          '869.525',
          869525,
          device.bwHz,
          device.sf,
          device.cr,
        ),
        (
          strings.bandwidthLabel,
          '125.0',
          device.freqKhz,
          125000,
          device.sf,
          device.cr,
        ),
        (
          strings.spreadingFactorLabel,
          '8',
          device.freqKhz,
          device.bwHz,
          8,
          device.cr,
        ),
        (
          strings.codingRateLabel,
          '4/6',
          device.freqKhz,
          device.bwHz,
          device.sf,
          6,
        ),
      ];
      // TX power goes through the same RF warning before the first frame.
      await tester.ensureVisible(find.text(strings.txPowerLabel));
      await tester.pumpAndSettle();
      await _openAndSave(tester, strings.txPowerLabel, '21');
      expect(find.text(strings.radioParamsWarningTitle), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('radio-params-cancel')),
      );
      await tester.pumpAndSettle();
      expect(
        transport.sent.where((Uint8List f) => f[0] == Command.setTxPower),
        isEmpty,
      );
      await _openAndSave(tester, strings.txPowerLabel, '21');
      expect(find.text(strings.radioParamsWarningTitle), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('radio-params-confirm')),
      );
      await tester.pumpAndSettle();
      expect(
        transport.sent
            .where((Uint8List f) => f[0] == Command.setTxPower)
            .single,
        Commands.setTxPower(21).encode(),
      );
      await _drainSnackbars(tester);
      await tester.ensureVisible(find.text(strings.frequencyLabel));
      await tester.pumpAndSettle();
      for (final (label, input, freq, bw, sf, cr) in cases) {
        final before = paramFrames();

        // Cancel: warning is shown and no frame is sent.
        await _openAndSave(tester, label, input);
        expect(find.text(strings.radioParamsWarningTitle), findsOneWidget);
        expect(find.text(strings.radioParamsWarningBody), findsOneWidget);
        await tester.tap(
          find.byKey(const ValueKey<String>('radio-params-cancel')),
        );
        await tester.pumpAndSettle();
        expect(paramFrames(), before, reason: '$label cancel');

        // Confirm: the warning is shown again and exactly one frame is sent.
        await _openAndSave(tester, label, input);
        expect(find.text(strings.radioParamsWarningTitle), findsOneWidget);
        await tester.tap(
          find.byKey(const ValueKey<String>('radio-params-confirm')),
        );
        await tester.pumpAndSettle();
        expect(paramFrames(), before + 1, reason: '$label confirm');
        expect(
          transport.sent
              .where((Uint8List f) => f[0] == Command.setRadioParams)
              .last,
          Commands.setRadioParams(
            freqKhz: freq,
            bandwidthHz: bw,
            spreadingFactor: sf,
            codingRate: cr,
            repeat: device.repeat,
          ).encode(),
          reason: '$label frame',
        );
        expect(find.text(strings.changeApplied), findsOneWidget);
        await _drainSnackbars(tester);
      }
    },
  );

  testWidgets(
    'a timeout is reported as unconfirmed, sent once and never retried',
    (tester) async {
      _bigScreen(tester);
      final model = testModel();
      final controller = _FailingRadioController(
        model,
        const MeshcoreTimeoutException(
          Command.setRadioParams,
          Duration(seconds: 5),
        ),
      );
      await tester.pumpWidget(_app(RadioSettingsPage(controller: controller)));
      await tester.pumpAndSettle();

      await _openAndSave(tester, strings.bandwidthLabel, '125.0');
      expect(find.text(strings.radioParamsWarningTitle), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('radio-params-confirm')),
      );
      await tester.pumpAndSettle();

      expect(controller.paramWrites, 1);
      expect(find.text(strings.radioParamsUnconfirmed), findsOneWidget);
      expect(find.text(strings.changeApplied), findsNothing);

      // The page stays idle after the failure: no automatic retry, no second
      // warning or write, and the old value is still on screen to read.
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(controller.paramWrites, 1);
    },
  );

  testWidgets('a non-timeout error is also unconfirmed and never retried', (
    tester,
  ) async {
    _bigScreen(tester);
    final model = testModel();
    final controller = _FailingRadioController(
      model,
      StateError('radio rejected the write'),
    );
    await tester.pumpWidget(_app(RadioSettingsPage(controller: controller)));
    await tester.pumpAndSettle();

    await _openAndSave(tester, strings.frequencyLabel, '869.525');
    await tester.tap(
      find.byKey(const ValueKey<String>('radio-params-confirm')),
    );
    await tester.pumpAndSettle();

    expect(controller.paramWrites, 1);
    expect(find.text(strings.radioParamsUnconfirmed), findsOneWidget);
    expect(find.text(strings.changeApplied), findsNothing);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(controller.paramWrites, 1);
  });

  testWidgets(
    'every radio setting write reports an unknown outcome instead of try again',
    (tester) async {
      _bigScreen(tester);
      final cases = <(String, String, String?)>[
        (strings.txPowerLabel, '20', 'radio-params-confirm'),
        (strings.nodeNameLabel, 'renamed', null),
        (strings.floodScopeRow, 'region,${'11' * 16}', null),
        (strings.autoAddRow, '7,2', null),
        (strings.otherParamsRow, '1,3,0,2', null),
        (strings.tuningRow, '100,200', null),
        (strings.locationRow, '', null),
      ];
      for (final (row, value, confirmKey) in cases) {
        final model = testModel();
        final controller = _FailingRadioController(
          model,
          StateError('radio rejected the write'),
        );
        await tester.pumpWidget(
          _app(RadioSettingsPage(controller: controller)),
        );
        await tester.pumpAndSettle();

        if (row == strings.locationRow) {
          await tester.tap(find.text(strings.locationRow));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey<String>('location-set')));
          await tester.pumpAndSettle();
        } else {
          await tester.drag(find.byType(ListView), const Offset(0, -4800));
          await tester.pumpAndSettle();
          await _openAndSave(tester, row, value);
          if (confirmKey != null) {
            await tester.tap(find.byKey(ValueKey<String>(confirmKey)));
            await tester.pumpAndSettle();
          }
        }

        expect(
          find.text(strings.radioParamsUnconfirmed),
          findsOneWidget,
          reason: row,
        );
        expect(find.text(strings.changeApplied), findsNothing, reason: row);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }
    },
  );

  test('parameter error wording never claims a rollback or blind retry', () {
    expect(
      describeRadioParamsError(
        const MeshcoreTimeoutException(
          Command.setRadioParams,
          Duration(seconds: 5),
        ),
      ),
      strings.radioParamsUnconfirmed,
    );
    expect(
      describeRadioParamsError(StateError('anything else')),
      strings.radioParamsUnconfirmed,
    );
    expect(
      describeRadioParamsError(StateError('No radio connected')),
      'Connect a radio first.',
    );
    expect(
      describeRadioParamsError(
        const MeshcoreProtocolException(
          'unsupported',
          errorCode: ErrorCode.unsupportedCommand,
        ),
      ),
      "This radio's firmware does not support this.",
    );
    expect(strings.radioParamsUnconfirmed, contains('may already be applied'));
    expect(strings.radioParamsUnconfirmed, isNot(contains('rolled back')));
    expect(strings.radioParamsUnconfirmed, isNot(contains('Try again')));
  });

  test('the radio warning stays short and keeps all four safety facts', () {
    final body = strings.radioParamsWarningBody;
    expect(body.length, lessThan(330));
    expect(body, contains('local mesh'));
    expect(body, contains('current network'));
    expect(body, contains('Bluetooth stays connected'));
    expect(body, contains('immediately'));
    expect(body, contains('reboot'));
    expect(body, contains('flash'));
    expect(body, contains('firmware bounds'));
    expect(body, contains('not regulatory or regional approval'));
  });
}
