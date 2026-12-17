import 'package:material_ui/material_ui.dart';

/// Colour tokens for the single dark interface (ADR-0002).
///
/// Widgets never use a raw colour: they read a token from here or from the
/// `ColorScheme` derived from it, so a future theme is a token-set change
/// rather than a screen-by-screen rewrite.
abstract final class MeshbaseColors {
  /// Near-black page ground.
  static const ground = Color(0xFF0E0F11);

  /// The terminal screens (CLI console and transcript): a shade below ground.
  static const terminal = Color(0xFF07080A);

  /// Cards, bars and sheets sitting on the ground.
  static const surface = Color(0xFF16181B);

  /// Controls raised above a surface, such as the selected navigation pill.
  static const surfaceRaised = Color(0xFF212429);

  /// The highest surface: pressed states, snack bars and menus.
  static const surfaceHigh = Color(0xFF2B2F35);

  /// Hairlines between rows and around quiet containers.
  static const outline = Color(0xFF2A2D32);

  /// Borders of controls that must be seen: outlined buttons, focused fields.
  static const outlineStrong = Color(0xFF565B62);

  /// Body and heading text.
  static const textPrimary = Color(0xFFF2F3F5);

  /// Metadata, captions and disabled content.
  static const textSecondary = Color(0xFF9AA0A6);

  /// The single accent: connection state, selection and primary actions.
  static const accent = Color(0xFF6FD08C);

  /// A tonal wash of the accent: selected pills, tonal chips.
  static const accentContainer = Color(0xFF1B3A28);

  /// Content drawn on [accentContainer].
  static const onAccentContainer = Color(0xFFA9E8BD);

  /// Destructive actions and failed sends.
  static const danger = Color(0xFFE5615F);

  /// A tonal wash of the danger colour.
  static const dangerContainer = Color(0xFF4A1F1E);

  /// Content drawn on [dangerContainer].
  static const onDangerContainer = Color(0xFFFFB4B1);

  /// Cautions that are not errors, such as an unverified sender.
  static const warning = Color(0xFFE3B341);

  /// A tonal wash of the warning colour.
  static const warningContainer = Color(0xFF3A2F12);

  /// Outbound message bubbles.
  static const ownBubble = Color(0xFF0C449E);

  /// Message text on [ownBubble].
  static const onOwnBubble = Color(0xFFFFFFFF);

  /// Metadata (time, delivery state) on [ownBubble]: white at about 72%, which
  /// keeps a contrast ratio above 4.5:1 on the blue.
  static const onOwnBubbleMuted = Color(0xB8FFFFFF);
}

/// Marker colours adapted from zjs81/meshcore-open at
/// 89c1fb85791b48a80095213ea971cc8ff0299944 (MIT; see
/// `third_party/meshcore-open/LICENSE`).
abstract final class MeshbaseMapColors {
  static const chat = Color(0xFF0EA5E9);
  static const repeater = Color(0xFF2563EB);
  static const roomServer = Color(0xFF7C3AED);
  static const sensor = Color(0xFF0F766E);
}

/// A background and foreground pair for an avatar or a claimed name.
@immutable
class MeshbaseTone {
  const MeshbaseTone({required this.background, required this.foreground});

  final Color background;
  final Color foreground;

  /// Eight dark, tonal pairs. Each foreground reads on the ground (above 7:1)
  /// as well as on its own background, so one pair colours an avatar and the
  /// name beside it.
  static const List<MeshbaseTone> palette = <MeshbaseTone>[
    MeshbaseTone(background: Color(0xFF1F3A5F), foreground: Color(0xFF9CC7FF)),
    MeshbaseTone(background: Color(0xFF3B2A5E), foreground: Color(0xFFC9B3FF)),
    MeshbaseTone(background: Color(0xFF4A2340), foreground: Color(0xFFFFADD6)),
    MeshbaseTone(background: Color(0xFF4D2A22), foreground: Color(0xFFFFB4A0)),
    MeshbaseTone(background: Color(0xFF4A3A14), foreground: Color(0xFFF0CD6E)),
    MeshbaseTone(background: Color(0xFF1E4430), foreground: Color(0xFF8FE0AE)),
    MeshbaseTone(background: Color(0xFF13434A), foreground: Color(0xFF7ED8E6)),
    MeshbaseTone(background: Color(0xFF3A3F47), foreground: Color(0xFFC4CAD2)),
  ];

  /// The same seed always yields the same tone, across runs and devices
  /// (`String.hashCode` is not stable, so this uses its own hash).
  static MeshbaseTone of(String seed) {
    var hash = 17;
    for (final unit in seed.trim().toLowerCase().codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return palette[hash % palette.length];
  }
}

/// Spacing and radius tokens, so screens share one rhythm.
abstract final class MeshbaseSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// Standard horizontal page gutter.
  static const double gutter = 16;
}

abstract final class MeshbaseRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double pill = 999;
}

abstract final class MeshbaseTheme {
  static ThemeData dark() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: MeshbaseColors.accent,
          brightness: Brightness.dark,
        ).copyWith(
          primary: MeshbaseColors.accent,
          onPrimary: MeshbaseColors.ground,
          primaryContainer: MeshbaseColors.accentContainer,
          onPrimaryContainer: MeshbaseColors.onAccentContainer,
          secondaryContainer: MeshbaseColors.accentContainer,
          onSecondaryContainer: MeshbaseColors.onAccentContainer,
          surface: MeshbaseColors.ground,
          onSurface: MeshbaseColors.textPrimary,
          onSurfaceVariant: MeshbaseColors.textSecondary,
          surfaceContainerLowest: MeshbaseColors.ground,
          surfaceContainerLow: MeshbaseColors.surface,
          surfaceContainer: MeshbaseColors.surface,
          surfaceContainerHigh: MeshbaseColors.surfaceRaised,
          surfaceContainerHighest: MeshbaseColors.surfaceHigh,
          outline: MeshbaseColors.outlineStrong,
          outlineVariant: MeshbaseColors.outline,
          error: MeshbaseColors.danger,
          onError: MeshbaseColors.ground,
          errorContainer: MeshbaseColors.dangerContainer,
          onErrorContainer: MeshbaseColors.onDangerContainer,
          surfaceTint: Colors.transparent,
        );

    // Sparse styles: ThemeData merges them over the platform typography, so
    // only the choices that differ from Material's defaults are written here.
    const textTheme = TextTheme(
      headlineSmall: TextStyle(
        fontSize: 24,
        height: 1.25,
        fontWeight: FontWeight.w600,
        color: MeshbaseColors.textPrimary,
      ),
      titleLarge: TextStyle(
        fontSize: 21,
        height: 1.25,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: MeshbaseColors.textPrimary,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        height: 1.3,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
        color: MeshbaseColors.textPrimary,
      ),
      titleSmall: TextStyle(
        fontSize: 14,
        height: 1.3,
        fontWeight: FontWeight.w600,
        color: MeshbaseColors.textPrimary,
      ),
      bodyLarge: TextStyle(
        fontSize: 16,
        height: 1.35,
        color: MeshbaseColors.textPrimary,
      ),
      bodyMedium: TextStyle(
        fontSize: 15,
        height: 1.35,
        color: MeshbaseColors.textPrimary,
      ),
      bodySmall: TextStyle(
        fontSize: 12.5,
        height: 1.3,
        color: MeshbaseColors.textSecondary,
      ),
      labelLarge: TextStyle(
        fontSize: 14,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.3,
      ),
      labelSmall: TextStyle(
        fontSize: 11,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
      ),
    );

    const fieldRadius = BorderRadius.all(Radius.circular(MeshbaseRadius.lg));

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: MeshbaseColors.ground,
      canvasColor: MeshbaseColors.ground,
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: MeshbaseColors.ground,
        foregroundColor: MeshbaseColors.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 21,
          height: 1.25,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
          color: MeshbaseColors.textPrimary,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: MeshbaseColors.surface,
        indicatorColor: MeshbaseColors.accentContainer,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData>(
          (Set<WidgetState> states) => IconThemeData(
            size: 24,
            color: states.contains(WidgetState.selected)
                ? MeshbaseColors.onAccentContainer
                : MeshbaseColors.textSecondary,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>(
          (Set<WidgetState> states) => TextStyle(
            fontSize: 12,
            height: 1.2,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? MeshbaseColors.textPrimary
                : MeshbaseColors.textSecondary,
          ),
        ),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: MeshbaseColors.textPrimary,
        unselectedLabelColor: MeshbaseColors.textSecondary,
        indicatorColor: MeshbaseColors.accent,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: MeshbaseColors.outline,
        dividerHeight: 1,
        labelStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        unselectedLabelStyle: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith<Color>(
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? MeshbaseColors.ground
              : MeshbaseColors.textSecondary,
        ),
        trackColor: WidgetStateProperty.resolveWith<Color>(
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? MeshbaseColors.accent
              : MeshbaseColors.surfaceRaised,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith<Color>(
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? Colors.transparent
              : MeshbaseColors.outlineStrong,
        ),
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: MeshbaseSpace.lg),
        minVerticalPadding: 10,
        iconColor: MeshbaseColors.textSecondary,
        textColor: MeshbaseColors.textPrimary,
        subtitleTextStyle: TextStyle(
          fontSize: 13,
          height: 1.3,
          color: MeshbaseColors.textSecondary,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: MeshbaseColors.outline,
        space: 1,
        thickness: 1,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: MeshbaseColors.surfaceRaised,
        hintStyle: TextStyle(color: MeshbaseColors.textSecondary),
        contentPadding: EdgeInsets.symmetric(
          horizontal: MeshbaseSpace.lg,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide(color: MeshbaseColors.accent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide(color: MeshbaseColors.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide(color: MeshbaseColors.danger, width: 1.5),
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: MeshbaseColors.accent,
        selectionColor: MeshbaseColors.accent.withValues(alpha: 0.35),
        selectionHandleColor: MeshbaseColors.accent,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: MeshbaseColors.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(MeshbaseRadius.xl)),
        ),
        titleTextStyle: TextStyle(
          fontSize: 20,
          height: 1.3,
          fontWeight: FontWeight.w600,
          color: MeshbaseColors.textPrimary,
        ),
        contentTextStyle: TextStyle(
          fontSize: 15,
          height: 1.4,
          color: MeshbaseColors.textSecondary,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: MeshbaseColors.surface,
        modalBackgroundColor: MeshbaseColors.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: MeshbaseColors.outlineStrong,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(MeshbaseRadius.xl + 4),
          ),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: MeshbaseColors.surfaceHigh,
        contentTextStyle: TextStyle(
          fontSize: 14,
          color: MeshbaseColors.textPrimary,
        ),
        actionTextColor: MeshbaseColors.accent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(MeshbaseRadius.md)),
        ),
      ),
      popupMenuTheme: const PopupMenuThemeData(
        color: MeshbaseColors.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shadowColor: Colors.black,
        position: PopupMenuPosition.under,
        menuPadding: EdgeInsets.symmetric(vertical: MeshbaseSpace.xs),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(MeshbaseRadius.lg)),
          side: BorderSide(color: MeshbaseColors.outline),
        ),
        textStyle: TextStyle(fontSize: 15, color: MeshbaseColors.textPrimary),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: MeshbaseColors.accent,
        foregroundColor: MeshbaseColors.ground,
        elevation: 2,
        highlightElevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(MeshbaseRadius.lg)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          foregroundColor: MeshbaseColors.textPrimary,
          side: const BorderSide(color: MeshbaseColors.outlineStrong),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: MeshbaseColors.accent,
        linearTrackColor: MeshbaseColors.surfaceRaised,
      ),
      tooltipTheme: const TooltipThemeData(
        decoration: BoxDecoration(
          color: MeshbaseColors.surfaceHigh,
          borderRadius: BorderRadius.all(Radius.circular(MeshbaseRadius.sm)),
        ),
        textStyle: TextStyle(fontSize: 12, color: MeshbaseColors.textPrimary),
      ),
    );
  }
}
