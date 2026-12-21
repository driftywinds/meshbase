import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/chat_text_size.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ships the supplied JoyPixels 11 color font intact', () async {
    final data = await rootBundle.load('assets/JoyPixels.ttf');
    expect(
      sha256
          .convert(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          )
          .toString(),
      'b5a1cacb6ae29f5484db804a9c1f0b67aeb653c30ef472f989fdfe987437f08a',
    );
  });

  test('ordinary text and chat digits never select the reaction font', () {
    for (final theme in [MeshbaseTheme.dark(), MeshbaseTheme.light()]) {
      for (final style in [
        theme.appBarTheme.titleTextStyle!,
        theme.textTheme.titleMedium!,
        theme.textTheme.labelLarge!,
        theme.primaryTextTheme.bodyMedium!,
        theme.dialogTheme.contentTextStyle!,
        theme.listTileTheme.subtitleTextStyle!,
        for (final size in ChatTextSize.values)
          chatBubbleTextStyle(theme, size, color: theme.colorScheme.onSurface),
      ]) {
        expect(style.fontFamily, isNot('JoyPixels'));
        expect(style.fontFamilyFallback ?? [], isNot(contains('JoyPixels')));
      }
    }
  });
}
