import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/chat_library.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late Database db;
  late AppStore store;
  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) => AppStore.createSchema(db),
      ),
    );
    store = AppStore(db);
  });
  tearDown(() => store.close());

  Future<ChatLibrary> reopen() async {
    final fresh = ChatLibrary(db);
    await fresh.restore();
    return fresh;
  }

  test(
    'composer preferences survive reopening and reset to original defaults',
    () async {
      final lib = store.library;
      expect(lib.focusComposer, isFalse);
      expect(lib.capitalize, isTrue);
      await lib.setFocusComposer(true);
      await lib.setCapitalize(false);
      final opened = await reopen();
      expect(opened.focusComposer, isTrue);
      expect(opened.capitalize, isFalse);
      await opened.setFocusComposer(false);
      await opened.setCapitalize(true);
      expect((await reopen()).focusComposer, isFalse);
      expect((await reopen()).capitalize, isTrue);
    },
  );
  test(
    'quick replies survive reopening and allow removing every default',
    () async {
      await store.library.setTemplates(['saved', 'location', 'Ready.']);
      expect((await reopen()).templates, ['saved', 'location', 'Ready.']);
      await store.library.setTemplates([]);
      expect((await reopen()).templates, isEmpty);
      await expectLater(store.library.setTemplates([' ']), throwsArgumentError);
    },
  );

  test('opening clears the reminder without changing archive or pin', () async {
    const key = 'contact:x';
    await store.library.togglePin(key);
    await store.library.toggleArchive(key);
    await store.library.toggleMarked(key);
    final restored = await reopen();
    expect(restored.marked(key), isTrue);
    await restored.opened(key);
    final fresh = await reopen();
    expect(fresh.marked(key), isFalse);
    expect(fresh.pinned(key), isTrue);
    expect(fresh.archived(key), isTrue);
  });
  test(
    'starred search is scoped to original messages and clears with history',
    () async {
      const key = 'contact:x';
      final model = AppModel();
      final first = model.sendMessage(key, 'first');
      await store.insertMessage(key, first);
      await store.insertMessage(key, model.sendMessage(key, 'second'));
      await store.library.toggleStar(key, first.id);
      expect((await reopen()).starred(key, first.id), isTrue);
      expect(
        (await store.filteredMessages('', starred: true)).single.message.id,
        first.id,
      );
      expect(await store.filteredMessages('second', starred: true), isEmpty);
      await store.clearThread(key);
      expect((await reopen()).starred(key, first.id), isFalse);
    },
  );
  test(
    'thread, local calendar day and claimed sender filters combine',
    () async {
      for (final (i, key, sender, day) in [
        (1, 'channel:1', 'Ada', 1),
        (2, 'channel:2', 'Ada', 1),
        (3, 'channel:1', 'Bob', 1),
        (4, 'channel:1', 'Ada', 2),
      ]) {
        await store.insertMessage(
          key,
          ChatMessageView(
            id: '$i',
            text: 'hello',
            isOutbound: false,
            senderName: sender,
            time: DateTime(2026, 11, day, 23, 59),
          ),
        );
      }
      final hits = await store.filteredMessages(
        '',
        thread: 'channel:1',
        sender: 'ada',
        day: DateTime(2026, 11, 1),
      );
      expect(hits.single.message.id, '1');
    },
  );
  test('saved notes are local and removed with all history', () async {
    await store.library.saveNote('remember');
    final note = (await reopen()).notes.single;
    expect(note.value, 'remember');
    expect(await store.searchMessages('remember'), isEmpty);
    await store.library.saveNote('', id: note.key);
    expect((await reopen()).notes, isEmpty);
    await store.library.saveNote('other');
    await store.clearAllHistory();
    expect((await reopen()).notes, isEmpty);
  });
  test(
    'compact spacing persists per thread independently of text size',
    () async {
      await store.library.toggleCompact('contact:a');
      final fresh = await reopen();
      expect(fresh.compact('contact:a'), isTrue);
      expect(fresh.compact('contact:b'), isFalse);
      await fresh.toggleCompact('contact:a');
      expect((await reopen()).compact('contact:a'), isFalse);
    },
  );
  test('avatar tone survives restart and can reset to automatic', () async {
    await store.library.setTone('contact:a', 3);
    expect((await reopen()).tone('contact:a'), 3);
    expect((await reopen()).tone('contact:b'), isNull);
    await store.library.setTone('contact:a', null);
    expect((await reopen()).tone('contact:a'), isNull);
  });
  test('pins survive restart and unpin independently', () async {
    await store.library.togglePin('channel:1');
    expect((await reopen()).pinned('channel:1'), isTrue);
    await store.library.togglePin('channel:1');
    expect((await reopen()).pinned('channel:1'), isFalse);
  });
  test(
    'restart restores each draft except commands and accepted text',
    () async {
      store.library
        ..writeDraft('channel:1', 'hello')
        ..writeDraft('channel:1', ' hello 🌎 ')
        ..writeDraft('contact:x', 'saved')
        ..writeDraft('contact:x', '')
        ..writeDraft('cli:x', 'private');
      final fresh = await reopen();
      expect(fresh.draft('channel:1'), ' hello 🌎 ');
      expect(fresh.draft('contact:x'), isNull);
      expect(fresh.draft('cli:x'), isNull);
      expect(store.library.draft('cli:x'), 'private');
    },
  );
  test(
    'clear removes drafts from memory and disk with exact thread scope',
    () async {
      store.library
        ..writeDraft('channel:1', 'A')
        ..writeDraft('channel:10', 'B');
      await store.clearThread('channel:1');
      expect(store.library.draft('channel:1'), isNull);
      expect((await reopen()).draft('channel:1'), isNull);
      expect((await reopen()).draft('channel:10'), 'B');
      await store.clearAllHistory();
      expect((await reopen()).draft('channel:10'), isNull);
    },
  );
}
