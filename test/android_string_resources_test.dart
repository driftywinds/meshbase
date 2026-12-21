import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

const _main = 'android/app/src/main';

Map<String, String> _strings() {
  final source = File('$_main/res/values/strings.xml').readAsStringSync();
  final document = XmlDocument.parse(source);
  return <String, String>{
    for (final entry in document.findAllElements('string'))
      entry.getAttribute('name')!: entry.innerText,
  };
}

void main() {
  test('native labels preserve the default English and format arguments', () {
    final strings = _strings();
    expect(strings['link_connected'], r'Connected to %1$s');
    expect(strings['conversation_channel_name'], r'Conversation %1$s');
    expect(strings['notification_new_message'], 'New message');
    expect(strings['notification_public_body'], 'Open Meshbase to read it.');
    expect(strings['notification_preview_hidden'], 'Message preview hidden.');
    expect(strings['notification_reply_hint'], 'Short reply');
    expect(strings['shortcut_connect'], 'Radio connection');
    expect(strings['shortcut_search'], 'Search chats');
    expect(strings['shortcut_outbox'], 'Outbox');
  });

  test('native resource references resolve to nonempty default text', () {
    final strings = _strings();
    final sources = <File>[
      File('$_main/AndroidManifest.xml'),
      File('$_main/res/xml/shortcuts.xml'),
      ...Directory('$_main/kotlin').listSync(recursive: true).whereType<File>(),
    ];
    final reference = RegExp(r'(?:R\.string\.|@string/)([a-z0-9_]+)');
    for (final file in sources) {
      for (final match in reference.allMatches(file.readAsStringSync())) {
        final key = match.group(1)!;
        expect(strings[key]?.trim(), isNotEmpty, reason: '${file.path} $key');
      }
    }
  });
}
