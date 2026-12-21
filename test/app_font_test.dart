import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_font.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/features/settings/app_font_tile.dart';

import 'font_validation_test.dart' show fixture;

class _MemoryFont extends AppFont {
  _MemoryFont() : super(load: (_, _) async {});
  @override
  Future<String?> save(Uint8List? bytes) async =>
      bytes == null ? null : await preview(bytes);
}

void main() {
  late Directory directory;
  late AppFont fonts;
  var loads = 0;
  setUp(() {
    directory = Directory.systemTemp.createTempSync('meshbase-font');
    loads = 0;
    fonts = AppFont(
      directory: directory,
      load: (_, _) async {
        loads++;
      },
    );
  });
  tearDown(() => directory.deleteSync(recursive: true));

  test(
    'preview is transient, save survives restart and rejected replacements',
    () async {
      final name = await fonts.preview(fixture());
      expect(await fonts.restore(), isNull);
      expect(await fonts.save(fixture()), name);
      expect(loads, 1);
      final next = AppFont(directory: directory, load: (_, _) async {});
      expect(await next.restore(), name);
      await expectLater(next.save(Uint8List(1)), throwsFormatException);
      expect(await next.restore(), name);
      final replacement = await next.save(fixture(cff: true));
      expect(replacement, isNot(name));
      expect(await next.restore(), replacement);
      await next.save(null);
      expect(await next.restore(), isNull);
    },
  );

  test('bad saved data or loader failures fall back to default', () async {
    await fonts.save(fixture());
    expect(
      await AppFont(
        directory: directory,
        load: (_, _) async => throw const FormatException(),
      ).restore(),
      isNull,
    );
    (directory.listSync().single as File).writeAsStringSync('broken');
    expect(await fonts.restore(), isNull);
  });

  testWidgets(
    'preview, cancel, apply and reset preserve normal reaction and UI font separation',
    (tester) async {
      final model = AppModel(fonts: _MemoryFont());
      addTearDown(model.dispose);
      await tester.pumpWidget(
        ListenableBuilder(
          listenable: model,
          builder: (_, _) => MaterialApp(
            theme: MeshbaseTheme.light(font: model.appFont),
            home: Scaffold(
              body: AppFontTile(
                model,
                pick: () async => XFile.fromData(fixture(), path: 'Field.ttf'),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(String title) async {
        await tester.tap(find.text(title));
        await tester.pumpAndSettle();
      }

      await tap('App font');
      expect(find.text('Field.ttf'), findsOneWidget);
      await tap('Cancel');
      expect(model.appFont, isNull);
      await tap('App font');
      await tester.tap(find.text('Apply font'));
      await tester.pumpAndSettle();
      expect(model.appFont, startsWith('Meshbase-'));
      for (final theme in [
        MeshbaseTheme.dark(font: model.appFont),
        MeshbaseTheme.wallpaper(
          Brightness.light,
          0xff00ff00,
          font: model.appFont,
        ),
        Theme.of(tester.element(find.byType(AppFontTile))),
      ]) {
        expect(theme.textTheme.bodyMedium!.fontFamily, model.appFont);
        expect(theme.appBarTheme.titleTextStyle!.fontFamily, model.appFont);
      }
      await tester.tap(find.byTooltip('Restore default font'));
      await tester.pumpAndSettle();
      expect(model.appFont, isNull);
    },
  );
}
