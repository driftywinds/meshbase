import '../../core/chat_library.dart';

/// Session-only fallback for standalone threads without a history database.
abstract final class ComposerDrafts {
  static final session = ChatLibrary();
  static String? read(String key) => session.draft(key);
  static void write(String key, String text) => session.writeDraft(key, text);
  static void discard(String key) => session.writeDraft(key, '');
  static void clearAll() => session.forget();
}
