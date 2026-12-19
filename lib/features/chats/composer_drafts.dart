/// Unsent composer text, kept in memory per thread for this app session.
///
/// Drafts are deliberately not persisted: they live only as long as the
/// process, keyed by the thread key (`contact:<id>`, `channel:<id>`, or
/// `cli:<id>`), so leaving a conversation and coming back restores what was
/// typed. A successful send discards the draft.
abstract final class ComposerDrafts {
  static final Map<String, String> _drafts = <String, String>{};

  /// The unsent text for [threadKey], or null when there is none.
  static String? read(String threadKey) {
    final text = _drafts[threadKey];
    return text == null || text.isEmpty ? null : text;
  }

  /// Stores [text] for [threadKey]; empty text removes the draft.
  static void write(String threadKey, String text) {
    if (text.isEmpty) {
      _drafts.remove(threadKey);
    } else {
      _drafts[threadKey] = text;
    }
  }

  /// Drops the draft for [threadKey] (after a successful send).
  static void discard(String threadKey) {
    _drafts.remove(threadKey);
  }

  /// Clears every draft. Tests call this so state cannot leak between cases.
  static void clearAll() {
    _drafts.clear();
  }
}
