import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/adaptive_title.dart';
import 'package:meshbase/app/widgets/mesh_widgets.dart';
import 'package:meshbase/app/widgets/result_sheet.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/heard_node.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/contacts/contact_detail_page.dart';
import 'package:meshbase/features/contacts/contacts_page.dart';
import 'package:meshbase/features/contacts/heard_detail_page.dart';
import 'package:meshbase/features/contacts/heard_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';
import 'menu_helpers.dart' show menuRadio;
import 'radio_controller_test.dart'
    show contactFrame, le32, padded, scriptedTransport;

const String _radio =
    'e6700e82faa3b1c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7cc';
const String _northKey =
    'c4700e82faa3b1c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7ca';
const String _snapshotKey =
    '2222222222222222222222222222222222222222222222222222222222222222';

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: home);

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

HeardNode _heard({
  required String key,
  String radioId = _radio,
  String name = 'Falroth',
  ContactType type = ContactType.chat,
  int advertTimestamp = 0,
  int lastmod = 0,
  int? latE6,
  int? lonE6,
  int outPathLen = 0xFF,
  String outPathHex = '',
  bool radioRetained = false,
  bool appObserved = false,
  bool saved = false,
  int? firstObservedAt,
  int? lastObservedAt,
}) {
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  return HeardNode(
    radioId: radioId,
    publicKeyHex: key,
    name: name,
    type: type,
    advertTimestamp: advertTimestamp,
    lastmod: lastmod,
    latE6: latE6,
    lonE6: lonE6,
    outPathLen: outPathLen,
    outPathHex: outPathHex,
    radioRetained: radioRetained,
    appObserved: appObserved,
    saved: saved,
    firstObservedAt: firstObservedAt ?? now - 7200,
    lastObservedAt: lastObservedAt ?? now,
  );
}

List<int> _pubkey(String hex) => <int>[
  for (var i = 0; i + 1 < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
];

List<int> _newAdvertFrame({
  required String pubkeyHex,
  required String name,
  int type = 1,
  int lastAdvert = 700,
  int lastmod = 1234,
  int latE6 = 0,
  int lonE6 = 0,
}) => <int>[
  PushCode.newAdvert,
  ..._pubkey(pubkeyHex),
  type,
  0,
  0xFF,
  ...List<int>.filled(64, 0),
  ...padded(name, 32),
  ...le32(lastAdvert),
  ...le32(latE6),
  ...le32(lonE6),
  ...le32(lastmod),
];

Future<void> _pushHeardPage(
  WidgetTester tester, {
  required RadioController controller,
  double textScale = 1,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: MeshbaseTheme.dark(),
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      initialRoute: '/heard',
      routes: <String, WidgetBuilder>{
        '/': (_) => const Scaffold(),
        '/heard': (_) =>
            HeardPage(model: controller.model, controller: controller),
      },
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  sqfliteFfiInit();

  group('Contacts toolbar Heard entry', () {
    testWidgets(
      'Heard sits beside Share me and opens the screen at phone width',
      (tester) async {
        _phone(tester);
        final model = testModel();
        await tester.pumpWidget(_app(ContactsPage(model: model)));

        final heard = find.byKey(const ValueKey<String>('contacts-heard'));
        final share = find.byKey(const ValueKey<String>('contacts-share-me'));
        expect(heard, findsOneWidget);
        expect(share, findsOneWidget);
        expect(find.text(strings.heardAction), findsOneWidget);
        expect(find.text(strings.shareMeAction), findsOneWidget);
        expect(tester.getTopLeft(heard).dy, tester.getTopLeft(share).dy);
        expect(
          tester.getTopLeft(heard).dx,
          lessThan(tester.getTopLeft(share).dx),
        );
        expect(tester.takeException(), isNull);

        await tester.tap(heard);
        await tester.pumpAndSettle();

        expect(find.byType(HeardPage), findsOneWidget);
        expect(find.text(strings.heardTitle), findsOneWidget);
        expect(find.text(strings.heardEmptyTitle), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Heard screen', () {
    testWidgets('an empty history explains its scope and has no clear action', (
      tester,
    ) async {
      _phone(tester);
      final model = testModel();
      await tester.pumpWidget(_app(HeardPage(model: model)));

      expect(find.text(strings.heardEmptyTitle), findsOneWidget);
      expect(find.text(strings.heardEmptyBody), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('heard-clear')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'rows show name, type, age provenance, path/location and source state',
      (tester) async {
        _phone(tester);
        final model = testModel();
        final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        model.replaceHeardNodes(<HeardNode>[
          _heard(
            key: _northKey,
            name: 'North repeater',
            type: ContactType.repeater,
            advertTimestamp: now - 3600,
            lastmod: now - 1800,
            latE6: 223572,
            lonE6: 11416923,
            outPathLen: 0x02,
            outPathHex: 'a1b2',
            radioRetained: true,
            saved: true,
          ),
          _heard(
            key: _snapshotKey,
            name: 'Falroth',
            advertTimestamp: now - 200,
            lastmod: now - 180,
            appObserved: true,
            lastObservedAt: now - 120,
          ),
        ]);
        await tester.pumpWidget(_app(HeardPage(model: model)));

        expect(find.text('North repeater'), findsOneWidget);
        // One metadata line keeps the distinct facts: the age clock, the
        // radio contact-table source and current contact membership.
        expect(
          find.text(
            'Repeater · 1h ago · Sender clock · '
            '${strings.heardRadioRetained} · ${strings.heardInContacts}',
          ),
          findsOneWidget,
        );
        expect(find.byType(MeshChip), findsNothing);
        expect(
          find.text('Route: Direct · 2 hops · Location: 0.22357, 11.41692'),
          findsOneWidget,
        );

        expect(find.text('Falroth'), findsOneWidget);
        // appObserved and the phone-observation clock are one fact: say
        // "Heard live" once instead of repeating it in a chip.
        expect(
          find.text(
            'Chat · 2m ago · ${strings.heardAppObserved} · '
            '${strings.heardNotInContacts}',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('Observed by this phone'), findsNothing);
        expect(find.textContaining('Heard by this app'), findsNothing);
        expect(
          find.text('Route: Flood (unknown) · Location: Not advertised'),
          findsOneWidget,
        );
        expect(find.text(strings.heardScopeNote), findsOneWidget);
        // No signal strength or completeness claim is shown.
        expect(find.textContaining('RSSI'), findsNothing);
        expect(find.textContaining('SNR'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('a long node name still fits on a phone-width row', (
      tester,
    ) async {
      _phone(tester);
      final model = testModel();
      model.replaceHeardNodes(<HeardNode>[
        _heard(
          key: _snapshotKey,
          name: "drifty's very long heard repeater name",
          type: ContactType.repeater,
          radioRetained: true,
          lastmod: DateTime.now().millisecondsSinceEpoch ~/ 1000,
          latE6: 223572,
          lonE6: 11416923,
        ),
      ]);
      await tester.pumpWidget(_app(HeardPage(model: model)));
      expect(tester.takeException(), isNull);
      expect(
        find.text("drifty's very long heard repeater name"),
        findsOneWidget,
      );
    });

    testWidgets(
      'the three app bar actions stay on the title row at 360 dp and 1x text',
      (tester) async {
        _phone(tester);
        final db = await databaseFactoryFfiNoIsolate.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: AppStore.schemaVersion,
            onCreate: (Database db, int version) => AppStore.createSchema(db),
          ),
        );
        final store = AppStore(db);
        addTearDown(store.close);
        final (controller, _) = (await tester.runAsync(
          () => menuRadio(store: store),
        ))!;
        final model = controller.model;
        await _pushHeardPage(tester, controller: controller);
        expect(model.heardNodes, isNotEmpty);
        // A pushed page has the usual back button in the leading slot.
        expect(find.byType(BackButton), findsOneWidget);

        // Manual help, node watchlist and clear heard are all present.
        final actions = <Finder>[
          find.byIcon(Icons.help_outline),
          find.byIcon(Icons.visibility_outlined),
          find.byKey(const ValueKey<String>('heard-clear')),
        ];
        final title = find.text(strings.heardTitle);
        final bar = tester.getRect(find.byType(AppBar));
        expect(bar.height, kToolbarHeight);
        final titleRect = tester.getRect(title);
        for (final action in actions) {
          expect(action.hitTestable(), findsOneWidget);
          final rect = tester.getRect(action);
          // The action sits in the 56 dp title row, not an AppBar bottom.
          expect(rect.top, greaterThanOrEqualTo(bar.top));
          expect(rect.bottom, lessThanOrEqualTo(bar.top + kToolbarHeight));
          expect(rect.overlaps(titleRect), isFalse);
          expect(rect.center.dy, closeTo(titleRect.center.dy, 8));
        }
        // AdaptiveTitle measured the width left by the actions: the title is
        // complete at 1x, not clipped or moved into the horizontal fallback.
        expect(
          tester.renderObject<RenderParagraph>(title).didExceedMaxLines,
          isFalse,
        );
        expect(
          find.descendant(
            of: find.byType(AdaptiveTitle),
            matching: find.byType(SingleChildScrollView),
          ),
          findsNothing,
        );
        expect(
          titleRect.right,
          lessThanOrEqualTo(tester.getRect(actions.first).left),
        );
        expect(tester.takeException(), isNull);
        await tester.runAsync(() => controller.disconnect());
      },
    );

    testWidgets(
      'at 2x text the actions stack so the title stays fully readable',
      (tester) async {
        _phone(tester);
        final db = await databaseFactoryFfiNoIsolate.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: AppStore.schemaVersion,
            onCreate: (Database db, int version) => AppStore.createSchema(db),
          ),
        );
        final store = AppStore(db);
        addTearDown(store.close);
        final (controller, _) = (await tester.runAsync(
          () => menuRadio(store: store),
        ))!;
        await _pushHeardPage(tester, controller: controller, textScale: 2);

        final title = find.text(strings.heardTitle);
        final bar = tester.getRect(find.byType(AppBar));
        // The actions moved to the AppBar bottom row instead of leaving the
        // title to scroll horizontally.
        expect(bar.height, greaterThan(kToolbarHeight));
        expect(
          find.descendant(
            of: find.byType(AdaptiveTitle),
            matching: find.byType(SingleChildScrollView),
          ),
          findsNothing,
        );
        expect(
          tester.renderObject<RenderParagraph>(title).didExceedMaxLines,
          isFalse,
        );
        expect(find.byIcon(Icons.help_outline).hitTestable(), findsOneWidget);
        expect(
          find.byIcon(Icons.visibility_outlined).hitTestable(),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('heard-clear')).hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.runAsync(() => controller.disconnect());
      },
    );

    testWidgets('a saved row opens the normal contact details', (tester) async {
      _phone(tester);
      final model = testModel();
      model.replaceHeardNodes(<HeardNode>[
        _heard(
          key: _northKey,
          name: 'North repeater',
          type: ContactType.repeater,
          radioRetained: true,
          lastmod: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        ),
      ]);
      await tester.pumpWidget(_app(HeardPage(model: model)));
      await tester.tap(find.text('North repeater'));
      await tester.pumpAndSettle();

      expect(find.byType(ContactDetailPage), findsOneWidget);
      expect(find.byType(HeardDetailPage), findsNothing);
      expect(find.text(strings.contactDetailsSection), findsOneWidget);
    });

    testWidgets(
      'an unsaved snapshot opens read-only details with copy and add only',
      (tester) async {
        _phone(tester);
        final model = testModel();
        final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        model.replaceHeardNodes(<HeardNode>[
          _heard(
            key: _snapshotKey,
            name: 'Falroth',
            type: ContactType.chat,
            latE6: 1000,
            lonE6: 2000,
            advertTimestamp: now - 200,
            lastmod: now - 180,
            appObserved: true,
            lastObservedAt: now - 120,
          ),
        ]);
        await tester.pumpWidget(_app(HeardPage(model: model)));
        await tester.tap(find.text('Falroth'));
        await tester.pumpAndSettle();

        expect(find.byType(HeardDetailPage), findsOneWidget);
        expect(find.text(strings.heardUnsavedNote), findsOneWidget);
        expect(find.text(strings.heardDetailsSection), findsOneWidget);
        expect(find.text(strings.heardAdvertTimeLabel), findsOneWidget);
        expect(find.text(strings.heardInboundPathUnknown), findsOneWidget);
        expect(find.text(groupedHexForDisplay(_snapshotKey)), findsOneWidget);
        expect(find.text(strings.notReported), findsOneWidget);
        // No radio-contact tools for an unsaved node.
        expect(find.text(strings.messageAction), findsNothing);
        expect(find.text(strings.telemetryAction), findsNothing);
        expect(find.text(strings.pathDiscoveryAction), findsNothing);
        expect(find.text(strings.resetPathAction), findsNothing);
        expect(find.text(strings.tracePathAction), findsNothing);

        // Without a controller the Add button is present but disabled and the
        // screen says a radio is needed.
        final add = find.byKey(const ValueKey<String>('heard-add-contact'));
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
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );
        final copy = find.byKey(const ValueKey<String>('heard-copy-pubkey'));
        await _scrollTo(tester, copy);
        expect(
          tester.getTopLeft(add).dy - tester.getBottomLeft(copy).dy,
          greaterThanOrEqualTo(12),
        );
        await tester.tap(copy);
        await tester.pump();
        expect(copied, _snapshotKey);
        expect(find.text(strings.copiedToClipboard), findsOneWidget);
        copied = null;
        for (final field in <(String, String?)>[
          (strings.publicKeyLabel, _snapshotKey),
          (strings.heardPositionLabel, '0.00100, 0.00200'),
          (strings.heardContactRouteLabel, strings.heardRouteUnknown),
          (strings.heardInboundPathLabel, null),
        ]) {
          final finder = find.byTooltip(strings.copyFieldValue(field.$1));
          if (field.$2 == null) {
            expect(finder, findsNothing, reason: field.$1);
          } else {
            await tester.tap(finder);
            await tester.pump();
            expect(copied, field.$2);
          }
        }

        await _scrollTo(tester, add);
        expect(add, findsOneWidget);
        expect(tester.widget<FilledButton>(add).onPressed, isNull);
        expect(find.text(strings.heardAddNeedsRadio), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('a bare ADVERT without details cannot be added as a contact', (
      tester,
    ) async {
      _phone(tester);
      final model = testModel();
      model.replaceHeardNodes(<HeardNode>[
        _heard(
          key: _snapshotKey,
          name: '',
          type: ContactType.unknown,
          appObserved: true,
        ),
      ]);
      await tester.pumpWidget(_app(HeardPage(model: model)));
      expect(find.text(strings.unknownNode), findsOneWidget);
      await tester.tap(find.text(strings.unknownNode));
      await tester.pumpAndSettle();

      expect(find.byType(HeardDetailPage), findsOneWidget);
      await _scrollTo(tester, find.text(strings.heardAddUnavailable));
      expect(
        find.byKey(const ValueKey<String>('heard-add-contact')),
        findsNothing,
      );
      expect(find.text(strings.heardAddUnavailable), findsOneWidget);
      expect(find.text(strings.heardNeverObserved), findsNothing);
    });

    testWidgets('a connected radio enables Add to contacts for a snapshot', (
      tester,
    ) async {
      _phone(tester);
      final (controller, _) = await menuRadio();
      final model = controller.model;
      model.putHeardNode(
        _heard(
          key: _snapshotKey,
          radioId: model.device!.publicKeyHex,
          appObserved: true,
        ),
      );
      await tester.pumpWidget(
        _app(HeardPage(model: model, controller: controller)),
      );
      await tester.tap(find.text('Falroth'));
      await tester.pumpAndSettle();

      final add = find.byKey(const ValueKey<String>('heard-add-contact'));
      await _scrollTo(tester, add);
      expect(add, findsOneWidget);
      expect(tester.widget<FilledButton>(add).onPressed, isNotNull);
      expect(find.text(strings.heardAddNeedsRadio), findsNothing);
    });

    testWidgets('a disconnected radio disables Add to contacts', (
      tester,
    ) async {
      _phone(tester);
      final model = testModel();
      model.setConnection(RadioConnection.disconnected);
      model.replaceHeardNodes(<HeardNode>[
        _heard(key: _snapshotKey, appObserved: true),
      ]);
      await tester.pumpWidget(_app(HeardPage(model: model)));
      await tester.tap(find.text('Falroth'));
      await tester.pumpAndSettle();

      final add = find.byKey(const ValueKey<String>('heard-add-contact'));
      await _scrollTo(tester, add);
      expect(add, findsOneWidget);
      expect(tester.widget<FilledButton>(add).onPressed, isNull);
      expect(find.text(strings.heardAddNeedsRadio), findsOneWidget);
    });

    testWidgets('clear asks first, cancels safely, then empties the history', (
      tester,
    ) async {
      _phone(tester);
      final model = testModel();
      model.replaceHeardNodes(<HeardNode>[
        _heard(key: _snapshotKey, appObserved: true),
      ]);
      await tester.pumpWidget(_app(HeardPage(model: model)));
      final clear = find.byKey(const ValueKey<String>('heard-clear'));
      expect(clear, findsOneWidget);

      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(find.text(strings.heardClearConfirmTitle), findsOneWidget);
      expect(find.text(strings.heardClearConfirmBody), findsOneWidget);
      await tester.tap(find.text(strings.cancelAction));
      await tester.pumpAndSettle();
      expect(model.heardNodes, hasLength(1));
      expect(find.text('Falroth'), findsOneWidget);

      await tester.tap(clear);
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.heardClearConfirmAction));
      await tester.pumpAndSettle();

      expect(model.heardNodes, isEmpty);
      expect(find.text(strings.heardEmptyTitle), findsOneWidget);
      expect(find.text(strings.heardClearDone), findsOneWidget);
      expect(find.text(strings.heardEmptyBody), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a record cleared while its details are open says so', (
      tester,
    ) async {
      _phone(tester);
      final model = testModel();
      await tester.pumpWidget(
        _app(HeardDetailPage(model: model, publicKeyHex: _snapshotKey)),
      );
      expect(find.text(strings.heardUnavailableTitle), findsOneWidget);
      expect(find.text(strings.heardUnavailableBody), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('heard-add-contact')),
        findsNothing,
      );
    });
  });

  group('Heard actions with a radio and store', () {
    testWidgets(
      'Add to contacts verifies the radio contact and the row becomes saved',
      (tester) async {
        _phone(tester);
        final db = await databaseFactoryFfiNoIsolate.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: AppStore.schemaVersion,
            onCreate: (Database db, int version) => AppStore.createSchema(db),
          ),
        );
        final store = AppStore(db);
        addTearDown(store.close);
        final model = AppModel();
        final controller = RadioController(model, store: store);
        final transport = scriptedTransport();
        await tester.runAsync(() async {
          await controller.attach(transport);
        });
        await tester.pump();
        expect(model.heardNodes, hasLength(1)); // seeded radio contact drifty
        final base = transport.onSend!;
        List<int>? storedFrame;
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.addUpdateContact) {
            final updated = frame.toList()..[0] = 0x03;
            if (updated.length == 144) updated.addAll(le32(4321));
            storedFrame = updated;
            transport.emit(<int>[0x00]);
          } else if (frame[0] == Command.getContacts) {
            transport.emit(<int>[0x02, 2, 0, 0, 0]);
            transport.emit(contactFrame());
            if (storedFrame != null) transport.emit(storedFrame!);
            transport.emit(<int>[0x04, 5, 0, 0, 0]);
          } else {
            base(frame);
          }
        };

        transport.emit(
          _newAdvertFrame(
            pubkeyHex: _snapshotKey,
            name: 'Falroth',
            type: 1,
            lastAdvert: 700,
            lastmod: 1234,
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 120)),
        );
        await tester.pump();
        expect(model.heardNodes, hasLength(2));
        final snapshot = model.heardNodeFor(_snapshotKey)!;
        expect(snapshot.saved, isFalse);
        expect(snapshot.appObserved, isTrue);
        expect(snapshot.canAddToContacts, isTrue);

        await tester.pumpWidget(
          _app(ContactsPage(model: model, controller: controller)),
        );
        await tester.tap(find.byKey(const ValueKey<String>('contacts-heard')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Falroth'));
        await tester.pumpAndSettle();
        expect(find.byType(HeardDetailPage), findsOneWidget);

        final add = find.byKey(const ValueKey<String>('heard-add-contact'));
        await _scrollTo(tester, add);
        expect(tester.widget<FilledButton>(add).onPressed, isNotNull);
        await tester.tap(add);
        for (
          var i = 0;
          i < 40 && find.byType(HeardDetailPage).evaluate().isNotEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();

        // Back on Heard, with the confirmed row now saved.
        expect(find.byType(HeardPage), findsOneWidget);
        expect(find.text(strings.heardAdded), findsOneWidget);
        expect(model.contactByPublicKey(_snapshotKey)?.name, 'Falroth');
        expect(model.heardNodeFor(_snapshotKey)?.saved, isTrue);
        expect(model.heardNodeFor(_snapshotKey)?.radioRetained, isTrue);
        final storedRows = await tester.runAsync(
          () => store.loadHeardNodes(model.device!.publicKeyHex),
        );
        expect(
          storedRows!
              .firstWhere((HeardNode n) => n.publicKeyHex == _snapshotKey)
              .saved,
          isTrue,
        );
        expect(
          transport.sent.where(
            (Uint8List f) => f[0] == Command.addUpdateContact,
          ),
          hasLength(1),
        );

        // A saved row now opens the normal contact page.
        await tester.tap(find.text('Falroth'));
        await tester.pumpAndSettle();
        expect(find.byType(ContactDetailPage), findsOneWidget);
        expect(find.text(strings.messageAction), findsOneWidget);
        await tester.runAsync(() => controller.disconnect());
      },
    );

    testWidgets(
      'a write the radio does not confirm keeps the snapshot unsaved',
      (tester) async {
        _phone(tester);
        final db = await databaseFactoryFfiNoIsolate.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: AppStore.schemaVersion,
            onCreate: (Database db, int version) => AppStore.createSchema(db),
          ),
        );
        final store = AppStore(db);
        addTearDown(store.close);
        final model = AppModel();
        final controller = RadioController(model, store: store);
        final transport = scriptedTransport();
        await tester.runAsync(() async {
          await controller.attach(transport);
        });
        await tester.pump();
        final base = transport.onSend!;
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.addUpdateContact) {
            transport.emit(<int>[0x00]);
          } else if (frame[0] == Command.getContacts) {
            transport.emit(<int>[0x02, 1, 0, 0, 0]);
            transport.emit(contactFrame());
            transport.emit(<int>[0x04, 5, 0, 0, 0]);
          } else {
            base(frame);
          }
        };
        transport.emit(
          _newAdvertFrame(pubkeyHex: _snapshotKey, name: 'Falroth'),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 120)),
        );
        await tester.pump();

        await tester.pumpWidget(
          _app(HeardPage(model: model, controller: controller)),
        );
        await tester.tap(find.text('Falroth'));
        await tester.pumpAndSettle();
        final add = find.byKey(const ValueKey<String>('heard-add-contact'));
        await _scrollTo(tester, add);
        await tester.tap(add);
        for (var i = 0; i < 40; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();

        expect(find.byType(HeardDetailPage), findsOneWidget);
        expect(find.text(strings.heardAddFailed), findsOneWidget);
        expect(model.contactByPublicKey(_snapshotKey), isNull);
        expect(model.heardNodeFor(_snapshotKey)?.saved, isFalse);
        expect(tester.widget<FilledButton>(add).onPressed, isNotNull);
        await tester.runAsync(() => controller.disconnect());
      },
    );

    testWidgets('clear through the controller empties the durable store', (
      tester,
    ) async {
      _phone(tester);
      final db = await databaseFactoryFfiNoIsolate.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: AppStore.schemaVersion,
          onCreate: (Database db, int version) => AppStore.createSchema(db),
        ),
      );
      final store = AppStore(db);
      addTearDown(store.close);
      final model = AppModel();
      final controller = RadioController(model, store: store);
      final transport = scriptedTransport();
      await tester.runAsync(() async {
        await controller.attach(transport);
      });
      await tester.pump();
      transport.emit(_newAdvertFrame(pubkeyHex: _snapshotKey, name: 'Falroth'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)),
      );
      await tester.pump();
      expect(model.heardNodes, hasLength(2));

      await tester.pumpWidget(
        _app(HeardPage(model: model, controller: controller)),
      );
      await tester.tap(find.byKey(const ValueKey<String>('heard-clear')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.heardClearConfirmAction));
      for (var i = 0; i < 40 && model.heardNodes.isNotEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(model.heardNodes, isEmpty);
      final storedRows = await tester.runAsync(
        () => store.loadHeardNodes(model.device!.publicKeyHex),
      );
      expect(storedRows, isEmpty);
      expect(find.text(strings.heardEmptyTitle), findsOneWidget);
      await tester.runAsync(() => controller.disconnect());
    });
  });
}
