import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/ble_transport.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/connect/connect_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';

import 'fixtures.dart';

import 'radio_controller_test.dart' show scriptedTransport;

class FakeScanner implements RadioScanner {
  final StreamController<List<DiscoveredRadio>> _results =
      StreamController<List<DiscoveredRadio>>.broadcast();
  bool permissions = true;
  bool bluetoothOn = true;
  bool ensureBluetoothCalled = false;
  bool started = false;
  MeshcoreTransport? transport;
  Object? connectError;
  Completer<void>? permissionsGate;
  Completer<void>? connectGate;
  Completer<void>? bluetoothGate;
  int startCount = 0;

  @override
  Future<bool> requestPermissions() async {
    final gate = permissionsGate;
    if (gate != null) await gate.future;
    return permissions;
  }

  @override
  Future<bool> ensureBluetoothOn() async {
    ensureBluetoothCalled = true;
    final gate = bluetoothGate;
    if (gate != null) await gate.future;
    return bluetoothOn;
  }

  @override
  Stream<List<DiscoveredRadio>> get results => _results.stream;

  @override
  Future<void> start() async {
    started = true;
    startCount++;
  }

  @override
  Future<void> stop() async {
    started = false;
  }

  @override
  Future<MeshcoreTransport> connect(DiscoveredRadio radio) async {
    final gate = connectGate;
    if (gate != null) await gate.future;
    final error = connectError;
    if (error != null) throw error;
    return transport!;
  }

  void emit(List<DiscoveredRadio> radios) => _results.add(radios);
}

void main() {
  testWidgets(
    'TCP is opt-in, validates before dialing and skips BLE permissions',
    (tester) async {
      final scanner = FakeScanner();
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: ConnectPage(
            controller: RadioController(AppModel()),
            scanner: scanner,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final scan = find.widgetWithText(FilledButton, strings.scanForRadios);
      final tcp = find.widgetWithText(TextButton, strings.tcpExperimental);
      final usb = find.widgetWithText(TextButton, strings.usbExperimental);
      expect(
        tester.getTopLeft(tcp).dy - tester.getBottomLeft(scan).dy,
        greaterThanOrEqualTo(12),
      );
      expect(
        tester.getTopLeft(usb).dy - tester.getBottomLeft(tcp).dy,
        greaterThanOrEqualTo(12),
      );
      await tester.tap(find.text(strings.tcpExperimental));
      await tester.pumpAndSettle();
      expect(find.text(strings.tcpNotice), findsOneWidget);
      expect(find.text('5000'), findsOneWidget);
      final fields = find.byType(TextFormField);
      expect(
        tester.getTopLeft(fields.last).dy -
            tester.getBottomLeft(fields.first).dy,
        greaterThanOrEqualTo(16),
      );
      await tester.enterText(find.byType(TextFormField).last, '65536');
      await tester.tap(find.text(strings.connectNowAction));
      await tester.pumpAndSettle();
      expect(find.text(strings.invalidValue), findsNWidgets(2));
      await tester.tap(find.text(strings.cancelAction));
      await tester.pumpAndSettle();
      expect(scanner.ensureBluetoothCalled, isFalse);
      expect(scanner.startCount, 0);
    },
  );
  testWidgets('scan lists a radio and connecting runs the handshake', (
    tester,
  ) async {
    final model = testModel();
    model.setConnection(RadioConnection.disconnected);
    final controller = RadioController(model);
    final scanner = FakeScanner()..transport = scriptedTransport();
    final device = BluetoothDevice.fromId('AA:BB:CC:DD:EE:FF');

    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (BuildContext context) => ConnectPage(
                    controller: controller,
                    scanner: scanner,
                    scanDuration: const Duration(milliseconds: 5),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(strings.scanForRadios));
    await tester.pump();
    expect(scanner.started, isTrue);

    scanner.emit(<DiscoveredRadio>[
      DiscoveredRadio(
        id: 'AA:BB:CC:DD:EE:FF',
        name: 'Heltec V3',
        device: device,
      ),
    ]);
    await tester.pump();
    expect(find.text('Heltec V3'), findsOneWidget);

    await tester.tap(find.text('Heltec V3'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(model.connection, RadioConnection.connected);
    expect(model.device!.name, 'Heltec V3');
    // The onboarding page popped back on success.
    expect(find.text('open'), findsOneWidget);
    await tester.runAsync(() => controller.disconnect());
  });

  testWidgets('denied permissions explain why no scan happens', (tester) async {
    final model = testModel();
    model.setConnection(RadioConnection.disconnected);
    final controller = RadioController(model);
    final scanner = FakeScanner()..permissions = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ConnectPage(
          controller: controller,
          scanner: scanner,
          scanDuration: const Duration(milliseconds: 5),
        ),
      ),
    );

    await tester.tap(find.text(strings.scanForRadios));
    await tester.pump();

    expect(find.text(strings.bluetoothPermissionDenied), findsOneWidget);
    expect(find.text(strings.openSettingsAction), findsOneWidget);
    expect(scanner.started, isFalse);
    expect(find.text(strings.pairingHint), findsOneWidget);
  });

  testWidgets('a scan can be cancelled before its timeout', (tester) async {
    final model = testModel();
    model.setConnection(RadioConnection.disconnected);
    final controller = RadioController(model);
    final scanner = FakeScanner();
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ConnectPage(
          controller: controller,
          scanner: scanner,
          scanDuration: const Duration(seconds: 10),
        ),
      ),
    );
    await tester.tap(find.text(strings.scanForRadios));
    await tester.pump();
    expect(scanner.started, isTrue);
    await tester.tap(find.text(strings.cancelAction));
    await tester.pump();
    expect(scanner.started, isFalse);
  });

  testWidgets('a failed connection shows an error and stays on the page', (
    tester,
  ) async {
    final model = testModel();
    model.setConnection(RadioConnection.disconnected);
    final controller = RadioController(model);
    final scanner = FakeScanner()
      ..connectError = StateError('characteristics missing')
      ..transport = FakeTransport();
    final device = BluetoothDevice.fromId('AA:BB:CC:DD:EE:FF');

    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ConnectPage(
          controller: controller,
          scanner: scanner,
          scanDuration: const Duration(milliseconds: 5),
        ),
      ),
    );
    await tester.tap(find.text(strings.scanForRadios));
    await tester.pump();
    scanner.emit(<DiscoveredRadio>[
      DiscoveredRadio(
        id: 'AA:BB:CC:DD:EE:FF',
        name: 'Heltec V3',
        device: device,
      ),
    ]);
    await tester.pump();
    await tester.tap(find.text('Heltec V3'));
    await tester.pump();

    expect(find.textContaining(strings.connectFailed), findsOneWidget);
    expect(model.connection, RadioConnection.disconnected);
    // Let the scan timer finish so no timer is left pending at test end.
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('a scan asks the phone to turn Bluetooth on first', (
    tester,
  ) async {
    final model = testModel();
    model.setConnection(RadioConnection.disconnected);
    final controller = RadioController(model);
    final scanner = FakeScanner()..bluetoothOn = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ConnectPage(
          controller: controller,
          scanner: scanner,
          scanDuration: const Duration(milliseconds: 5),
        ),
      ),
    );
    await tester.tap(find.text(strings.scanForRadios));
    await tester.pump();
    await tester.pump();

    expect(scanner.ensureBluetoothCalled, isTrue);
    expect(scanner.started, isFalse);
    expect(find.text(strings.bluetoothOff), findsOneWidget);
  });

  testWidgets('connecting in the background greys out the scan screen', (
    tester,
  ) async {
    final model = testModel();
    model.setConnection(RadioConnection.disconnected);
    final controller = RadioController(model);
    final scanner = FakeScanner();

    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ConnectPage(
          controller: controller,
          scanner: scanner,
          scanDuration: const Duration(seconds: 10),
        ),
      ),
    );
    await tester.tap(find.text(strings.scanForRadios));
    await tester.pump();
    expect(scanner.started, isTrue);

    model.setConnection(RadioConnection.connected);
    await tester.pump();
    await tester.pump();

    expect(scanner.started, isFalse);
    expect(find.text(strings.scanWhileConnected), findsOneWidget);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
  });

  testWidgets('cancel during the permission prompt prevents scan start', (
    tester,
  ) async {
    final model = testModel();
    model.setConnection(RadioConnection.disconnected);
    final controller = RadioController(model);
    final scanner = FakeScanner()..permissionsGate = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ConnectPage(
          controller: controller,
          scanner: scanner,
          scanDuration: const Duration(seconds: 10),
        ),
      ),
    );
    await tester.tap(find.text(strings.scanForRadios));
    await tester.pump();
    expect(find.text(strings.cancelAction), findsOneWidget);
    await tester.tap(find.text(strings.cancelAction));
    await tester.pump();
    scanner.permissionsGate!.complete();
    await tester.pump();
    expect(scanner.ensureBluetoothCalled, isFalse);
    expect(scanner.startCount, 0);
  });

  testWidgets('cancel during the Bluetooth-on prompt prevents scan start', (
    tester,
  ) async {
    final model = testModel();
    model.setConnection(RadioConnection.disconnected);
    final controller = RadioController(model);
    final scanner = FakeScanner()..bluetoothGate = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ConnectPage(
          controller: controller,
          scanner: scanner,
          scanDuration: const Duration(seconds: 10),
        ),
      ),
    );
    await tester.tap(find.text(strings.scanForRadios));
    await tester.pump();
    expect(scanner.ensureBluetoothCalled, isTrue);
    await tester.tap(find.text(strings.cancelAction));
    await tester.pump();
    scanner.bluetoothGate!.complete();
    await tester.pump();
    expect(scanner.startCount, 0);
    expect(scanner.started, isFalse);
  });

  testWidgets('cancel while attach() is in flight disconnects the radio', (
    tester,
  ) async {
    final model = testModel();
    model.setConnection(RadioConnection.disconnected);
    final controller = RadioController(model);
    final scan = FakeScanner()..transport = scriptedTransport();
    scan.connectGate = Completer<void>();
    final device = BluetoothDevice.fromId('AA:BB:CC:DD:EE:FF');
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ConnectPage(
          controller: controller,
          scanner: scan,
          scanDuration: const Duration(seconds: 10),
        ),
      ),
    );
    await tester.tap(find.text(strings.scanForRadios));
    await tester.pump();
    scan.emit(<DiscoveredRadio>[
      DiscoveredRadio(
        id: 'AA:BB:CC:DD:EE:FF',
        name: 'Heltec V3',
        device: device,
      ),
    ]);
    await tester.pump();
    await tester.tap(find.text('Heltec V3'));
    await tester.pump();
    // Cancel before the transport connect completes.
    await tester.tap(find.text(strings.cancelAction));
    await tester.pump();
    scan.connectGate!.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(model.connection, RadioConnection.disconnected);
    expect(model.radioLink, isNull);
  });
}
