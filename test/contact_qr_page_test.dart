import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/result_sheet.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/contact_qr.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/contacts/contact_qr_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'menu_helpers.dart';

const _friendKey =
    '9cd8fcf22a47333b591d96a2b848b73f457b1bb1a3ea2453a885f9e5787765b1';
const _friendQr =
    'meshcore://contact/add?name=Scanner+Friend&public_key=$_friendKey&type=2';
const _channelQr =
    'meshcore://channel/add?name=Public&secret='
    '8b3387e9c5cdea6ac9e5edbaa115cd72';

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: home);

void _bigScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _fakeScanner(BuildContext context, ValueChanged<String> onDetected) {
  return Column(
    key: const ValueKey<String>('fake-scan'),
    mainAxisAlignment: MainAxisAlignment.center,
    children: <Widget>[
      TextButton(
        onPressed: () => onDetected(_channelQr),
        child: const Text('invalid scan'),
      ),
      TextButton(
        onPressed: () => onDetected(_friendQr),
        child: const Text('valid scan'),
      ),
    ],
  );
}

void main() {
  testWidgets('Scan tab rejects a channel QR and adds a valid contact', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio();
    final model = controller.model;
    String? popped;

    await tester.pumpWidget(
      _app(
        Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  popped = await Navigator.of(context).push<String>(
                    MaterialPageRoute<String>(
                      builder: (BuildContext context) => ContactQrPage(
                        model: model,
                        controller: controller,
                        scannerBuilder: _fakeScanner,
                      ),
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text(Strings.scanContactQr), findsNothing);
    expect(find.text(Strings.contactQrTitle), findsOneWidget);
    expect(find.text(Strings.scanQrTab), findsOneWidget);
    expect(find.text(Strings.myQrTab), findsOneWidget);
    expect(find.text(Strings.scanQrInstruction), findsOneWidget);

    await tester.tap(find.text('invalid scan'));
    await tester.pumpAndSettle();
    expect(find.text(Strings.qrChannelNotSupported), findsOneWidget);
    expect(find.text(Strings.addScannedContactAction), findsNothing);

    await tester.tap(find.text('valid scan'));
    await tester.pumpAndSettle();
    expect(find.text('Scanner Friend'), findsOneWidget);
    expect(find.text('Repeater'), findsOneWidget);
    expect(find.text(groupedHexForDisplay(_friendKey)), findsOneWidget);
    expect(find.text(Strings.qrChannelNotSupported), findsNothing);

    tester.view.physicalSize = const Size(320, 740);
    await tester.pumpAndSettle();
    final add = tester.getRect(
      find.widgetWithText(FilledButton, Strings.addScannedContactAction),
    );
    final scan = tester.getRect(
      find.widgetWithText(TextButton, Strings.scanAgainAction),
    );
    expect(scan.left - add.right >= 12 || scan.top - add.bottom >= 12, isTrue);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text(Strings.addScannedContactAction));
    await tester.pumpAndSettle();

    expect(popped, Strings.contactQrAdded);
    final sent = transport.sent
        .where((Uint8List f) => f[0] == Command.addUpdateContact)
        .single;
    final expected = Commands.addUpdateContact(
      Contact(
        pubkey: Uint8List.fromList(bytesFromHex(_friendKey)),
        type: 2,
        flags: 0,
        outPathLen: 0xFF,
        outPath: Uint8List(64),
        name: 'Scanner Friend',
        lastAdvertTimestamp: 0,
        latE6: 0,
        lonE6: 0,
        lastmod: 0,
      ),
      includeLastmod: false,
    ).encode();
    expect(sent, expected);
  });

  testWidgets('disconnected scanning keeps Add disabled', (tester) async {
    _bigScreen(tester);
    final (controller, _) = await menuRadio();
    controller.model.setConnection(RadioConnection.disconnected);
    await tester.pumpWidget(
      _app(
        ContactQrPage(
          model: controller.model,
          controller: controller,
          scannerBuilder: _fakeScanner,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(Strings.radioDisconnectedBar), findsOneWidget);
    await tester.tap(find.text('valid scan'));
    await tester.pumpAndSettle();
    final add = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, Strings.addScannedContactAction),
    );
    expect(add.onPressed, isNull);
  });

  testWidgets('My QR tab shows the node URI and can switch tabs', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, _) = await menuRadio();
    final device = controller.model.device!;
    await tester.pumpWidget(
      _app(
        ContactQrPage(
          model: controller.model,
          controller: controller,
          initialTab: 1,
          scannerBuilder: _fakeScanner,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final qr = tester.widget<ContactQrImage>(find.byType(ContactQrImage));
    expect(
      qr.data,
      buildContactQrUri(
        name: device.nodeName,
        publicKeyHex: device.publicKeyHex,
        type: 1,
      ),
    );
    expect(find.byType(QrImageView), findsOneWidget);
    final qrImage = tester.widget<QrImageView>(find.byType(QrImageView));
    expect(qrImage.backgroundColor, qrTileColor);
    final tile = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(ContactQrImage),
            matching: find.byType(Container),
          )
          .first,
    );
    expect((tile.decoration! as BoxDecoration).color, qrTileColor);
    expect(
      find.bySemanticsLabel(Strings.contactQrSemantics(device.nodeName)),
      findsOneWidget,
    );
    expect(
      find.text(groupedHexForDisplay(device.publicKeyHex)),
      findsOneWidget,
    );
    expect(find.text(device.nodeName), findsOneWidget);
    String? copied;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (
      MethodCall call,
    ) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.tap(
      find.byTooltip(Strings.copyFieldValue(Strings.publicKeyLabel)),
    );
    await tester.pump();
    expect(copied, device.publicKeyHex);
    expect(find.text(Strings.copiedToClipboard), findsOneWidget);

    await tester.tap(find.text(Strings.scanQrTab));
    await tester.pumpAndSettle();
    expect(find.text(Strings.scanQrInstruction), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('fake-scan')), findsOneWidget);
    await tester.tap(find.text('valid scan'));
    await tester.pumpAndSettle();
    expect(find.byType(RawValueRow), findsOneWidget);
    copied = null;
    await tester.tap(
      find.byTooltip(Strings.copyFieldValue(Strings.publicKeyLabel)),
    );
    await tester.pump();
    expect(copied, _friendKey);
  });

  testWidgets('My QR explains when there is no node identity', (tester) async {
    _bigScreen(tester);
    final model = AppModel();
    final controller = RadioController(model);
    await tester.pumpWidget(
      _app(ContactQrPage(model: model, controller: controller, initialTab: 1)),
    );
    await tester.pumpAndSettle();
    expect(find.text(Strings.myQrNeedsRadioTitle), findsOneWidget);
    expect(find.byType(QrImageView), findsNothing);
  });
}
