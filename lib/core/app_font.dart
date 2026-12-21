import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'font_validation.dart';

/// One private copy, independent of radio history and external picker access.
class AppFont {
  AppFont({this.directory, this.load = _register});
  final Directory? directory;
  final Future<void> Function(String, Uint8List) load;

  Future<File> get _file async => File(
    p.join(directory?.path ?? await getDatabasesPath(), 'app-font.sfnt'),
  );

  static Future<void> _register(String family, Uint8List bytes) async {
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  }

  // Flutter has no font unload API. Avoid registering a file twice.
  final _loaded = <String>{};
  Future<String> preview(Uint8List bytes) async {
    if (!isTextFont(bytes)) throw const FormatException();
    final family = 'Meshbase-${sha256.convert(bytes)}';
    if (!_loaded.contains(family)) {
      await load(family, bytes);
      _loaded.add(family);
    }
    return family;
  }

  Future<String?> restore() async {
    try {
      final file = await _file;
      if (!await file.exists() || await file.length() > maxFontBytes)
        return null;
      return await preview(await file.readAsBytes());
    } on Object {
      // Font or storage errors must never block startup.
      return null;
    }
  }

  Future<String?> save(Uint8List? bytes) async {
    final file = await _file;
    if (bytes == null) {
      if (await file.exists()) await file.delete();
      return null;
    }
    final family = await preview(bytes);
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(file.path);
    return family;
  }
}
