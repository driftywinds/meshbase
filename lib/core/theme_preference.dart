/// The app's theme mode preference (ADR-0007).
///
/// [dark] is the default, so an existing install keeps its appearance until
/// the user chooses Light or System. The stored value is a stable string; an
/// unknown or corrupt value falls back to the default.
enum AppThemeMode {
  dark('dark'),
  light('light'),
  system('system');

  const AppThemeMode(this.storageKey);

  final String storageKey;

  static AppThemeMode fromStorage(String? value) => switch (value) {
    'light' => AppThemeMode.light,
    'system' => AppThemeMode.system,
    _ => AppThemeMode.dark,
  };
}

/// Curated accent/highlight colours (ADR-0007).
///
/// There is no arbitrary hex entry: each accent ships hand-tuned light and dark
/// variants, so the foreground/background pairs are legible in both themes.
/// [green] is the original Meshbase accent and the default.
enum MeshbaseAccent {
  green('green'),
  blue('blue'),
  teal('teal'),
  amber('amber'),
  rose('rose'),
  violet('violet');

  const MeshbaseAccent(this.storageKey);

  final String storageKey;

  static MeshbaseAccent fromStorage(String? value) => switch (value) {
    'blue' => MeshbaseAccent.blue,
    'teal' => MeshbaseAccent.teal,
    'amber' => MeshbaseAccent.amber,
    'rose' => MeshbaseAccent.rose,
    'violet' => MeshbaseAccent.violet,
    _ => MeshbaseAccent.green,
  };
}
