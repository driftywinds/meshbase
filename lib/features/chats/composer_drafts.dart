/// Unsent composer text, kept in memory per stable thread key for this app
/// session (`contact:<id>`, `channel:<id>` or `cli:<id>`).
///
/// Drafts are never keyed by display titles, which can be renamed or collide.
/// They are deliberately not persisted; a successful send discards the draft,
/// and leaving and reopening after a rename restores the same thread's text.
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
