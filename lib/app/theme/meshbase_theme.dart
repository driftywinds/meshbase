import 'package:material_ui/material_ui.dart';

/// Colour tokens for the single dark interface (ADR-0002).
///
/// Widgets never use a raw colour: they read a token from here or from the
/// `ColorScheme` derived from it, so a future theme is a token-set change
/// rather than a screen-by-screen rewrite.
abstract final class MeshbaseColors {
  /// Near-black page ground, matching the reference client's character.
  static const ground = Color(0xFF0E0F11);

  /// Cards, bars and sheets sitting on the ground.
  static const surface = Color(0xFF16181B);

  /// Controls raised above a surface, such as the selected navigation pill.
  static const surfaceRaised = Color(0xFF212429);

  /// Body and heading text.
  static const textPrimary = Color(0xFFF2F3F5);

  /// Metadata, captions and disabled content.
  static const textSecondary = Color(0xFF9AA0A6);

  /// The single accent: connection state, selection and primary actions.
  static const accent = Color(0xFF6FD08C);

  /// Destructive actions and failed sends.
  static const danger = Color(0xFFE5615F);

  /// Outbound message bubbles, taken from the reference thread capture.
  static const ownBubble = Color(0xFF0C449E);
}

abstract final class MeshbaseTheme {
  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: MeshbaseColors.accent,
      brightness: Brightness.dark,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: MeshbaseColors.ground,
      appBarTheme: const AppBarTheme(
        backgroundColor: MeshbaseColors.ground,
        foregroundColor: MeshbaseColors.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: MeshbaseColors.surface,
        indicatorColor: MeshbaseColors.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
    );
  }
}
