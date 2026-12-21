import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/chat_library.dart';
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
