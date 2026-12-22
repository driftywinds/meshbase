import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme_preference.dart';

/// A background and foreground pair for an avatar or a claimed name.
@immutable
class MeshbaseTone {
  const MeshbaseTone({required this.background, required this.foreground});

  final Color background;
  final Color foreground;

  /// Eight dark, tonal pairs. Each foreground reads on the ground (above 7:1)
  /// as well as on its own background, so one pair colours an avatar and the
  /// name beside it.
  static const List<MeshbaseTone> darkPalette = <MeshbaseTone>[
    MeshbaseTone(background: Color(0xFF1F3A5F), foreground: Color(0xFF9CC7FF)),
    MeshbaseTone(background: Color(0xFF3B2A5E), foreground: Color(0xFFC9B3FF)),
    MeshbaseTone(background: Color(0xFF4A2340), foreground: Color(0xFFFFADD6)),
    MeshbaseTone(background: Color(0xFF4D2A22), foreground: Color(0xFFFFB4A0)),
    MeshbaseTone(background: Color(0xFF4A3A14), foreground: Color(0xFFF0CD6E)),
    MeshbaseTone(background: Color(0xFF1E4430), foreground: Color(0xFF8FE0AE)),
    MeshbaseTone(background: Color(0xFF13434A), foreground: Color(0xFF7ED8E6)),
    MeshbaseTone(background: Color(0xFF3A3F47), foreground: Color(0xFFC4CAD2)),
  ];

  /// Eight light, tonal pairs with the same contrast guarantees as the dark
  /// set: the foreground reads on the light ground and on its own background.
  static const List<MeshbaseTone> lightPalette = <MeshbaseTone>[
    MeshbaseTone(background: Color(0xFFDCEBFF), foreground: Color(0xFF0B3D78)),
    MeshbaseTone(background: Color(0xFFE7DEFF), foreground: Color(0xFF3F2A82)),
    MeshbaseTone(background: Color(0xFFFFDFED), foreground: Color(0xFF7A1F4A)),
    MeshbaseTone(background: Color(0xFFFFDFD7), foreground: Color(0xFF752B17)),
    MeshbaseTone(background: Color(0xFFFBEBC2), foreground: Color(0xFF5C4300)),
    MeshbaseTone(background: Color(0xFFD7F2E1), foreground: Color(0xFF0D4E2B)),
    MeshbaseTone(background: Color(0xFFD5F0F4), foreground: Color(0xFF0B4B53)),
    MeshbaseTone(background: Color(0xFFE3E8EF), foreground: Color(0xFF374151)),
  ];

  /// The original dark palette, kept as the default for callers that only
  /// need a stable seed-derived colour.
  static const List<MeshbaseTone> palette = darkPalette;

  /// The same seed always yields the same tone, across runs and devices
  /// (`String.hashCode` is not stable, so this uses its own hash).
  static MeshbaseTone of(
    String seed, {
    List<MeshbaseTone> tones = darkPalette,
  }) {
    return tones[_hash(seed) % tones.length];
  }

  static int _hash(String seed) {
    var hash = 17;
    for (final unit in seed.trim().toLowerCase().codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return hash;
  }
}

/// Light and dark semantic colour tokens (ADR-0007).
///
/// Widgets never use a raw colour: they read a token through
/// `context.palette`, which resolves the palette from the active [ThemeData].
/// The accent-dependent fields come from the [ColorScheme] built by
/// [MeshbaseTheme]; the original [dark] palette is the default and is
/// unchanged for users who never open Settings → Appearance.
@immutable
class MeshbasePalette {
  const MeshbasePalette({
    required this.brightness,
    required this.ground,
    required this.terminal,
    required this.surface,
    required this.surfaceRaised,
    required this.surfaceHigh,
    required this.outline,
    required this.outlineStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.accent,
    required this.accentContainer,
    required this.onAccentContainer,
    required this.onAccent,
    required this.danger,
    required this.dangerContainer,
    required this.onDangerContainer,
    required this.onDanger,
    required this.warning,
    required this.warningContainer,
    required this.onOwnBubble,
    required this.onOwnBubbleMuted,
    required this.mapChat,
    required this.mapRepeater,
    required this.mapRoomServer,
    required this.mapSensor,
    required this.shadow,
    required this.tones,
  });

  final Brightness brightness;

  /// Page ground.
  final Color ground;

  /// The terminal screens (CLI console and transcript).
  final Color terminal;

  /// Cards, bars and sheets sitting on the ground.
  final Color surface;

  /// Controls raised above a surface, such as the selected navigation pill.
  final Color surfaceRaised;

  /// The highest surface: pressed states, snack bars and menus.
  final Color surfaceHigh;

  /// Hairlines between rows and around quiet containers.
  final Color outline;

  /// Borders of controls that must be seen: outlined buttons, focused fields.
  final Color outlineStrong;

  /// Body and heading text.
  final Color textPrimary;

  /// Metadata, captions and disabled content.
  final Color textSecondary;

  /// The single accent: connection state, selection and primary actions.
  final Color accent;

  /// A tonal wash of the accent: selected pills, tonal chips.
  final Color accentContainer;

  /// Content drawn on [accentContainer].
  final Color onAccentContainer;

  /// Content drawn on [accent], such as a filled button's label.
  final Color onAccent;

  /// Destructive actions and failed sends.
  final Color danger;

  /// A tonal wash of the danger colour.
  final Color dangerContainer;

  /// Content drawn on [dangerContainer].
  final Color onDangerContainer;

  /// Content drawn on [danger], such as a destructive filled button's label.
  final Color onDanger;

  /// Cautions that are not errors, such as an unverified sender.
  final Color warning;

  /// A tonal wash of the warning colour.
  final Color warningContainer;

  /// A subtle tint keeps incoming messages distinct from the stronger reply
  /// fill. Derive both from the resolved accent, including Android wallpaper.
  Color get incomingBubble => Color.lerp(surfaceRaised, accent, 0.08)!;

  /// Dark mode accents are brighter, so reduce them further to keep both
  /// white body text and translucent delivery metadata legible.
  Color get ownBubble => Color.lerp(
    const Color(0xFF000000),
    accent,
    brightness == Brightness.dark ? 0.46 : 0.84,
  )!;

  /// Message text on [ownBubble].
  final Color onOwnBubble;

  /// Metadata (time, delivery state) on [ownBubble].
  final Color onOwnBubbleMuted;

  // Map marker colours adapted from zjs81/meshcore-open at
  // 89c1fb85791b48a80095213ea971cc8ff0299944 (MIT; see
  // `third_party/meshcore-open/LICENSE`).
  final Color mapChat;
  final Color mapRepeater;
  final Color mapRoomServer;
  final Color mapSensor;

  /// The favourite star, kept apart from [accent] so green keeps meaning
  /// action, selection and connection.
  Color get favourite => warning;

  /// Shadows under floating map controls.
  final Color shadow;

  /// The eight avatar/claimed-name tones for this brightness.
  final List<MeshbaseTone> tones;

  /// The original hand-tuned dark palette. Every value is unchanged from
  /// ADR-0002, so Dark remains the default appearance (ADR-0007).
  static const MeshbasePalette dark = MeshbasePalette(
    brightness: Brightness.dark,
    ground: Color(0xFF0E0F11),
    terminal: Color(0xFF07080A),
    surface: Color(0xFF16181B),
    surfaceRaised: Color(0xFF212429),
    surfaceHigh: Color(0xFF2B2F35),
    outline: Color(0xFF2A2D32),
    outlineStrong: Color(0xFF565B62),
    textPrimary: Color(0xFFF2F3F5),
    textSecondary: Color(0xFF9AA0A6),
    accent: Color(0xFF6FD08C),
    accentContainer: Color(0xFF1B3A28),
    onAccentContainer: Color(0xFFA9E8BD),
    onAccent: Color(0xFF0E0F11),
    danger: Color(0xFFE5615F),
    dangerContainer: Color(0xFF4A1F1E),
    onDangerContainer: Color(0xFFFFB4B1),
    onDanger: Color(0xFF0E0F11),
    warning: Color(0xFFE3B341),
    warningContainer: Color(0xFF3A2F12),
    onOwnBubble: Color(0xFFFFFFFF),
    onOwnBubbleMuted: Color(0xD9FFFFFF),
    mapChat: Color(0xFF0EA5E9),
    mapRepeater: Color(0xFF2563EB),
    mapRoomServer: Color(0xFF7C3AED),
    mapSensor: Color(0xFF0F766E),
    shadow: Color(0xFF0E0F11),
    tones: MeshbaseTone.darkPalette,
  );

  /// The light palette. Accent fields here are the default green; the other
  /// curated accents come from [MeshbaseAccentColors] through
  /// [MeshbaseTheme.light].
  static const MeshbasePalette light = MeshbasePalette(
    brightness: Brightness.light,
    ground: Color(0xFFF6F7F9),
    terminal: Color(0xFFF1F3F6),
    surface: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFEDF0F4),
    surfaceHigh: Color(0xFFE2E6EC),
    outline: Color(0xFFD9DEE5),
    outlineStrong: Color(0xFF7C8794),
    textPrimary: Color(0xFF15181C),
    textSecondary: Color(0xFF58626E),
    accent: Color(0xFF1B7A46),
    accentContainer: Color(0xFFD9F3E2),
    onAccentContainer: Color(0xFF0B4A2B),
    onAccent: Color(0xFFFFFFFF),
    danger: Color(0xFFB3261E),
    dangerContainer: Color(0xFFFCE0DD),
    onDangerContainer: Color(0xFF6B120C),
    onDanger: Color(0xFFFFFFFF),
    warning: Color(0xFF6B4E00),
    warningContainer: Color(0xFFFFEFC2),
    onOwnBubble: Color(0xFFFFFFFF),
    onOwnBubbleMuted: Color(0xD9FFFFFF),
    // Light marker fills are pastel so the dark textPrimary icon and border
    // stay legible on the light map, mirroring the dark-theme pairing.
    mapChat: Color(0xFF7DD3FC),
    mapRepeater: Color(0xFF93C5FD),
    mapRoomServer: Color(0xFFC4B5FD),
    mapSensor: Color(0xFF5EEAD4),
    shadow: Color(0xFF000000),
    tones: MeshbaseTone.lightPalette,
  );

  /// The default palette for [brightness] plus the chosen [accent].
  static MeshbasePalette forAccent(
    Brightness brightness,
    MeshbaseAccent accent,
  ) {
    final base = brightness == Brightness.dark ? dark : light;
    final colors = MeshbaseAccentColors.of(accent);
    final isDark = brightness == Brightness.dark;
    return base.copyWith(
      accent: isDark ? colors.darkAccent : colors.lightAccent,
      accentContainer: isDark
          ? colors.darkAccentContainer
          : colors.lightAccentContainer,
      onAccentContainer: isDark
          ? colors.darkOnAccentContainer
          : colors.lightOnAccentContainer,
      onAccent: isDark ? base.ground : const Color(0xFFFFFFFF),
    );
  }

  /// Resolves the active semantic palette from [theme]. The colour scheme is
  /// the source of truth for the accent-dependent tokens.
  static MeshbasePalette fromTheme(ThemeData theme) {
    final scheme = theme.colorScheme;
    final base = theme.brightness == Brightness.dark ? dark : light;
    return base.copyWith(
      brightness: theme.brightness,
      ground: scheme.surface,
      surface: scheme.surfaceContainerLow,
      surfaceRaised: scheme.surfaceContainerHigh,
      surfaceHigh: scheme.surfaceContainerHighest,
      outline: scheme.outlineVariant,
      outlineStrong: scheme.outline,
      textPrimary: scheme.onSurface,
      textSecondary: scheme.onSurfaceVariant,
      accent: scheme.primary,
      accentContainer: scheme.primaryContainer,
      onAccentContainer: scheme.onPrimaryContainer,
      onAccent: scheme.onPrimary,
      danger: scheme.error,
      dangerContainer: scheme.errorContainer,
      onDangerContainer: scheme.onErrorContainer,
      onDanger: scheme.onError,
    );
  }

  static MeshbasePalette of(BuildContext context) =>
      fromTheme(Theme.of(context));

  /// Chooses the stable avatar/claimed-name tone for [seed] in this palette.
  MeshbaseTone toneFor(String seed) => MeshbaseTone.of(seed, tones: tones);

  MeshbasePalette copyWith({
    Brightness? brightness,
    Color? ground,
    Color? terminal,
    Color? surface,
    Color? surfaceRaised,
    Color? surfaceHigh,
    Color? outline,
    Color? outlineStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? accent,
    Color? accentContainer,
    Color? onAccentContainer,
    Color? onAccent,
    Color? danger,
    Color? dangerContainer,
    Color? onDangerContainer,
    Color? onDanger,
    Color? warning,
    Color? warningContainer,
    Color? onOwnBubble,
    Color? onOwnBubbleMuted,
    Color? mapChat,
    Color? mapRepeater,
    Color? mapRoomServer,
    Color? mapSensor,
    Color? shadow,
    List<MeshbaseTone>? tones,
  }) {
    return MeshbasePalette(
      brightness: brightness ?? this.brightness,
      ground: ground ?? this.ground,
      terminal: terminal ?? this.terminal,
      surface: surface ?? this.surface,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      surfaceHigh: surfaceHigh ?? this.surfaceHigh,
      outline: outline ?? this.outline,
      outlineStrong: outlineStrong ?? this.outlineStrong,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      accent: accent ?? this.accent,
      accentContainer: accentContainer ?? this.accentContainer,
      onAccentContainer: onAccentContainer ?? this.onAccentContainer,
      onAccent: onAccent ?? this.onAccent,
      danger: danger ?? this.danger,
      dangerContainer: dangerContainer ?? this.dangerContainer,
      onDangerContainer: onDangerContainer ?? this.onDangerContainer,
      onDanger: onDanger ?? this.onDanger,
      warning: warning ?? this.warning,
      warningContainer: warningContainer ?? this.warningContainer,
      onOwnBubble: onOwnBubble ?? this.onOwnBubble,
      onOwnBubbleMuted: onOwnBubbleMuted ?? this.onOwnBubbleMuted,
      mapChat: mapChat ?? this.mapChat,
      mapRepeater: mapRepeater ?? this.mapRepeater,
      mapRoomServer: mapRoomServer ?? this.mapRoomServer,
      mapSensor: mapSensor ?? this.mapSensor,
      shadow: shadow ?? this.shadow,
      tones: tones ?? this.tones,
    );
  }
}

/// Convenience accessors for the active palette.
extension MeshbasePaletteContext on BuildContext {
  /// Semantic colours for the current brightness and accent.
  MeshbasePalette get palette => MeshbasePalette.of(this);
}

/// The hand-tuned variants of one curated accent. The contrast between each
/// foreground and its container is pinned by `test/theme_test.dart`.
@immutable
class MeshbaseAccentColors {
  const MeshbaseAccentColors({
    required this.darkAccent,
    required this.darkAccentContainer,
    required this.darkOnAccentContainer,
    required this.lightAccent,
    required this.lightAccentContainer,
    required this.lightOnAccentContainer,
  });

  final Color darkAccent;
  final Color darkAccentContainer;
  final Color darkOnAccentContainer;
  final Color lightAccent;
  final Color lightAccentContainer;
  final Color lightOnAccentContainer;

  Color accentFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkAccent : lightAccent;

  Color containerFor(Brightness brightness) => brightness == Brightness.dark
      ? darkAccentContainer
      : lightAccentContainer;

  static const Map<MeshbaseAccent, MeshbaseAccentColors> all =
      <MeshbaseAccent, MeshbaseAccentColors>{
        MeshbaseAccent.green: MeshbaseAccentColors(
          darkAccent: Color(0xFF6FD08C),
          darkAccentContainer: Color(0xFF1B3A28),
          darkOnAccentContainer: Color(0xFFA9E8BD),
          lightAccent: Color(0xFF1B7A46),
          lightAccentContainer: Color(0xFFD9F3E2),
          lightOnAccentContainer: Color(0xFF0B4A2B),
        ),
        MeshbaseAccent.blue: MeshbaseAccentColors(
          darkAccent: Color(0xFF7AB8FF),
          darkAccentContainer: Color(0xFF1A3047),
          darkOnAccentContainer: Color(0xFFA9D2FF),
          lightAccent: Color(0xFF0B5CAD),
          lightAccentContainer: Color(0xFFDCE9FF),
          lightOnAccentContainer: Color(0xFF0B3566),
        ),
        MeshbaseAccent.teal: MeshbaseAccentColors(
          darkAccent: Color(0xFF5BD6D0),
          darkAccentContainer: Color(0xFF123638),
          darkOnAccentContainer: Color(0xFF9BEBE5),
          lightAccent: Color(0xFF0E6B70),
          lightAccentContainer: Color(0xFFD6F2EF),
          lightOnAccentContainer: Color(0xFF0B4749),
        ),
        MeshbaseAccent.amber: MeshbaseAccentColors(
          darkAccent: Color(0xFFF2C14E),
          darkAccentContainer: Color(0xFF3A2E0B),
          darkOnAccentContainer: Color(0xFFFFE08A),
          lightAccent: Color(0xFF8A5A00),
          lightAccentContainer: Color(0xFFFFF0C7),
          lightOnAccentContainer: Color(0xFF5A3900),
        ),
        MeshbaseAccent.rose: MeshbaseAccentColors(
          darkAccent: Color(0xFFFF8FB8),
          darkAccentContainer: Color(0xFF3D1B2B),
          darkOnAccentContainer: Color(0xFFFFBDD3),
          lightAccent: Color(0xFFA3285B),
          lightAccentContainer: Color(0xFFFFE0EA),
          lightOnAccentContainer: Color(0xFF6B1435),
        ),
        MeshbaseAccent.violet: MeshbaseAccentColors(
          darkAccent: Color(0xFFB9A0FF),
          darkAccentContainer: Color(0xFF2E2447),
          darkOnAccentContainer: Color(0xFFD9C9FF),
          lightAccent: Color(0xFF6042B8),
          lightAccentContainer: Color(0xFFECE4FF),
          lightOnAccentContainer: Color(0xFF33206E),
        ),
      };

  static MeshbaseAccentColors of(MeshbaseAccent accent) => all[accent]!;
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

/// Minimum interactive size for app controls (Android Material touch target).
abstract final class MeshbaseTarget {
  static const double minSize = 48;
}

/// Pure white for the QR tile in both themes. A scanner needs a clear
/// luminance edge between the dark modules and their light background
/// (ADR-0007); do not tint this with the appearance palette.
const Color qrTileColor = Color(0xFFFFFFFF);

abstract final class MeshbaseRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double pill = 999;
}

/// Clip for popup menus: pressed, hover and splash ink must stay inside the
/// rounded [PopupMenuThemeData.shape]. [PopupMenuButton] defaults to
/// [Clip.none], and the popup menu theme has no clip property, so
/// [MeshbasePopupMenuButton] passes this to every menu.
const Clip kMenuClip = Clip.antiAlias;

abstract final class MeshbaseTheme {
  /// The dark theme. With no arguments this is pixel-for-pixel the original
  /// hand-tuned dark appearance (ADR-0002, preserved by ADR-0007).
  static ThemeData dark({
    MeshbaseAccent accent = MeshbaseAccent.green,
    String? font,
  }) => _build(MeshbasePalette.forAccent(Brightness.dark, accent), font);

  /// The light theme. [accent] selects one of the curated accent variants.
  static ThemeData light({
    MeshbaseAccent accent = MeshbaseAccent.green,
    String? font,
  }) => _build(MeshbasePalette.forAccent(Brightness.light, accent), font);

  static ThemeData wallpaper(Brightness brightness, int seed, {String? font}) {
    final scheme = ColorScheme.fromSeed(
      seedColor: Color(seed),
      brightness: brightness,
    );
    final base = brightness == Brightness.dark
        ? MeshbasePalette.dark
        : MeshbasePalette.light;
    return _build(
      base.copyWith(
        accent: scheme.primary,
        onAccent: scheme.onPrimary,
        accentContainer: scheme.primaryContainer,
        onAccentContainer: scheme.onPrimaryContainer,
      ),
      font,
    );
  }

  static ThemeData _build(MeshbasePalette p, String? customFont) {
    // Styles without a family fall back to the phone maker's system font, while
    // the Material text theme names Roboto. Name it so one screen never mixes two.
    final font = customFont ?? 'Roboto';
    final scheme =
        ColorScheme.fromSeed(
          seedColor: p.accent,
          brightness: p.brightness,
        ).copyWith(
          primary: p.accent,
          onPrimary: p.onAccent,
          primaryContainer: p.accentContainer,
          onPrimaryContainer: p.onAccentContainer,
          secondaryContainer: p.accentContainer,
          onSecondaryContainer: p.onAccentContainer,
          surface: p.ground,
          onSurface: p.textPrimary,
          onSurfaceVariant: p.textSecondary,
          surfaceContainerLowest: p.ground,
          surfaceContainerLow: p.surface,
          surfaceContainer: p.surface,
          surfaceContainerHigh: p.surfaceRaised,
          surfaceContainerHighest: p.surfaceHigh,
          outline: p.outlineStrong,
          outlineVariant: p.outline,
          error: p.danger,
          onError: p.onDanger,
          errorContainer: p.dangerContainer,
          onErrorContainer: p.onDangerContainer,
          surfaceTint: Colors.transparent,
        );

    // Sparse styles: ThemeData merges them over the platform typography, so
    // only the choices that differ from Material's defaults are written here.
    final textTheme = TextTheme(
      headlineSmall: TextStyle(
        fontSize: 24,
        height: 1.25,
        fontWeight: FontWeight.w600,
        color: p.textPrimary,
      ),
      titleLarge: TextStyle(
        fontSize: 21,
        height: 1.25,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: p.textPrimary,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        height: 1.3,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
        color: p.textPrimary,
      ),
      titleSmall: TextStyle(
        fontSize: 14,
        height: 1.3,
        fontWeight: FontWeight.w600,
        color: p.textPrimary,
      ),
      bodyLarge: TextStyle(fontSize: 16, height: 1.35, color: p.textPrimary),
      bodyMedium: TextStyle(fontSize: 15, height: 1.35, color: p.textPrimary),
      bodySmall: TextStyle(fontSize: 12.5, height: 1.3, color: p.textSecondary),
      labelLarge: const TextStyle(
        fontSize: 14,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
      ),
      labelMedium: const TextStyle(
        fontSize: 12,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.3,
      ),
      labelSmall: const TextStyle(
        fontSize: 11,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
      ),
    );

    const fieldRadius = BorderRadius.all(Radius.circular(MeshbaseRadius.lg));

    return ThemeData(
      fontFamily: font,
      useMaterial3: true,
      brightness: p.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.ground,
      canvasColor: p.ground,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        systemOverlayStyle:
            (p.brightness == Brightness.dark
                    ? SystemUiOverlayStyle.light
                    : SystemUiOverlayStyle.dark)
                .copyWith(
                  statusBarColor: Colors.transparent,
                  systemNavigationBarColor: Colors.transparent,
                  systemNavigationBarIconBrightness:
                      p.brightness == Brightness.dark
                      ? Brightness.light
                      : Brightness.dark,
                ),
        backgroundColor: p.ground,
        foregroundColor: p.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: font,
          fontSize: 21,
          height: 1.25,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
          color: p.textPrimary,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.surface,
        indicatorColor: p.accentContainer,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData>(
          (Set<WidgetState> states) => IconThemeData(
            size: 24,
            color: states.contains(WidgetState.selected)
                ? p.onAccentContainer
                : p.textSecondary,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>(
          (Set<WidgetState> states) => TextStyle(
            fontFamily: font,
            fontSize: 12,
            height: 1.2,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? p.textPrimary
                : p.textSecondary,
          ),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: p.textPrimary,
        unselectedLabelColor: p.textSecondary,
        indicatorColor: p.accent,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: p.outline,
        dividerHeight: 1,
        labelStyle: TextStyle(
          fontFamily: font,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelStyle: TextStyle(
          fontFamily: font,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith<Color>(
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? p.onAccent
              : p.textSecondary,
        ),
        trackColor: WidgetStateProperty.resolveWith<Color>(
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? p.accent
              : p.surfaceRaised,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith<Color>(
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? Colors.transparent
              : p.outlineStrong,
        ),
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: MeshbaseSpace.lg,
        ),
        minVerticalPadding: 10,
        iconColor: p.textSecondary,
        // No `textColor` here: ListTile paints it over the subtitle too, which
        // would discard the quieter subtitle colour below.
        titleTextStyle: TextStyle(
          fontFamily: font,
          fontSize: 16,
          height: 1.35,
          color: p.textPrimary,
        ),
        subtitleTextStyle: TextStyle(
          fontFamily: font,
          fontSize: 13,
          height: 1.3,
          color: p.textSecondary,
        ),
      ),
      dividerTheme: DividerThemeData(color: p.outline, space: 1, thickness: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surfaceRaised,
        hintStyle: TextStyle(color: p.textSecondary),
        // App display policy, not a radio limit: helper and error text wrap up
        // to six lines so range hints and validation messages are shown in
        // full at phone widths and large text scales instead of being
        // ellipsized to a single line.
        helperMaxLines: 6,
        errorMaxLines: 6,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: MeshbaseSpace.lg,
          vertical: 14,
        ),
        border: const OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide.none,
        ),
        enabledBorder: const OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide(color: p.accent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide(color: p.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide(color: p.danger, width: 1.5),
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.accent,
        selectionColor: p.accent.withValues(alpha: 0.35),
        selectionHandleColor: p.accent,
      ),
      dialogTheme: DialogThemeData(
        insetPadding: const EdgeInsets.symmetric(
          horizontal: MeshbaseSpace.gutter,
          vertical: MeshbaseSpace.md,
        ),
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 560),
        backgroundColor: p.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(MeshbaseRadius.xl)),
        ),
        titleTextStyle: TextStyle(
          fontFamily: font,
          fontSize: 20,
          height: 1.3,
          fontWeight: FontWeight.w600,
          color: p.textPrimary,
        ),
        contentTextStyle: TextStyle(
          fontFamily: font,
          fontSize: 15,
          height: 1.4,
          color: p.textSecondary,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        modalBackgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: p.outlineStrong,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(MeshbaseRadius.xl + 4),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.surfaceHigh,
        contentTextStyle: TextStyle(
          fontFamily: font,
          fontSize: 14,
          color: p.textPrimary,
        ),
        actionTextColor: p.accent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(MeshbaseRadius.md)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shadowColor: Colors.black,
        position: PopupMenuPosition.under,
        menuPadding: const EdgeInsets.symmetric(vertical: MeshbaseSpace.xs),
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(
            Radius.circular(MeshbaseRadius.lg),
          ),
          side: BorderSide(color: p.outline),
        ),
        textStyle: TextStyle(
          fontFamily: font,
          fontSize: 15,
          color: p.textPrimary,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        elevation: 2,
        highlightElevation: 4,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(MeshbaseRadius.lg)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          textStyle: TextStyle(
            fontFamily: font,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          foregroundColor: p.textPrimary,
          side: BorderSide(color: p.outlineStrong),
          textStyle: TextStyle(
            fontFamily: font,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          textStyle: TextStyle(
            fontFamily: font,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        checkColor: WidgetStatePropertyAll<Color>(p.onAccent),
        fillColor: WidgetStateProperty.resolveWith<Color>(
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? p.accent
              : states.contains(WidgetState.disabled)
              ? p.surfaceRaised
              : p.surface,
        ),
        overlayColor: WidgetStateProperty.resolveWith<Color>(
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? p.onAccent.withValues(alpha: 0.08)
              : p.accent.withValues(alpha: 0.08),
        ),
        side: WidgetStateBorderSide.resolveWith(
          (Set<WidgetState> states) => BorderSide(
            color: states.contains(WidgetState.selected)
                ? p.accent
                : p.outlineStrong,
            width: 2,
          ),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.accent,
        linearTrackColor: p.surfaceRaised,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: p.surfaceHigh,
          borderRadius: const BorderRadius.all(
            Radius.circular(MeshbaseRadius.sm),
          ),
        ),
        textStyle: TextStyle(
          fontFamily: font,
          fontSize: 12,
          color: p.textPrimary,
        ),
      ),
    );
  }
}
