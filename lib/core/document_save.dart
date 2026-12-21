import 'package:flutter/services.dart';

const _documents = MethodChannel('com.dw.meshbase/document');

/// Save bytes to a user-selected Android document. Returns false only when
/// the picker is cancelled. Platform failures propagate to the calling UI.
Future<bool> saveDocument(String name, Uint8List bytes, String mime) async {
  if (name.trim().isEmpty ||
      name.contains(RegExp(r'[/\\\x00]')) ||
      !mime.contains('/'))
    throw ArgumentError('Invalid document details');
  final saved = await _documents.invokeMethod<bool>('save', {
    'name': name,
    'mime': mime,
    'bytes': bytes,
  });
  if (saved == null) throw StateError('Missing document result');
  return saved;
}
