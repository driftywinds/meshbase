# Theme modes and curated accent colours

**Status:** Accepted. Supersedes
[ADR-0002](0002-dark-only-interface.md) for theme modes, and partly for the
token architecture (the "semantic tokens, not literals" consequence is kept).

## Context

ADR-0002 shipped a single hand-tuned dark theme for v1 and deferred light mode.
Owner feedback on
[map #132](https://github.com/driftywinds/meshbase/issues/132) (issue #138)
explicitly asks for Settings → Appearance to offer **Dark (the default),
Light and System**, plus highlight/accent colour choice, while keeping the
existing dark appearance unchanged for anyone who does not choose otherwise.

A light surface cannot reuse the dark-only token values: near-black grounds,
`#F2F3F5` text and a bright green `#6FD08C` accent do not have enough contrast
on a light background. The old `MeshbaseColors` statics were compile-time
constants, so there was no way for a widget to read a different value for each
brightness.

## Decision

- **Modes.** A persisted `AppThemeMode` (`dark`, `light`, `system`) defaults to
  `dark`. It is stored in the app's SQLite `meta` table under `themeMode`,
  loaded into `AppModel` by the controller at restore and handshake, and
  applied through `MaterialApp.themeMode`. System follows the phone's
  brightness. The dark mode and its palette are the original ADR-0002 values;
  the serialized default is unchanged for existing installs.
- **One semantic palette, resolved from context.** `MeshbasePalette` carries
  every colour token for one brightness (ground, surfaces, outlines, text,
  accent, danger, warning, message bubbles, map markers, shadows and tone
  pairs). `MeshbasePalette.of(context)` / `context.palette` resolves it from
  the active `ThemeData`; `MeshbaseTheme.dark()` and `MeshbaseTheme.light()`
  build the `ColorScheme` and widget themes from a palette. Widgets use
  `context.palette.<token>` instead of static dark constants. The old
  `MeshbaseColors` / `MeshbaseMapColors` static classes are removed.
- **Curated accents, not a hex picker.** `MeshbaseAccent` offers green
  (default), blue, teal, amber, rose and violet. Each has a hand-tuned dark and
  light accent, container and on-container colour. The accent choice is
  stored under `themeAccent`, loaded and applied like the mode, and shown in
  Settings → App → Appearance as circular swatches. Selecting a swatch changes
  `primary`, `primaryContainer`, `onPrimaryContainer` and the related
  `ColorScheme` fields; there is no arbitrary colour entry.
- **Contrast is a test.** `test/theme_test.dart` computes WCAG contrast for
  every brightness/accent combination: text on grounds/surfaces, accent,
  danger and warning text, on-accent/container pairs, own-bubble metadata,
  all avatar/claimed-name tones, and light map-marker fills. The dark palette
  is separately pinned to the original ADR-0002 hex values.
- **QR stays white.** The contact QR tile is deliberately pure dark-on-white
  in both modes: contrast and scan reliability are the point, not theme
  fidelity.
- **Map tiles follow the mode.** The adapted dark tile `ColorFilter` is applied
  only when the active theme is dark. Light mode shows the OSM tiles in their
  own colours. Map marker fills use the palette's per-brightness type colours;
  the light set is pastel so the dark `textPrimary` icon remains legible.
- **Dialogs, sheets, menus and shared widgets** receive their colours from the
  palette-backed `ThemeData` (`MeshbaseTheme._build`) and continue to use the
  same tokens instead of raw colours.

## Consequences

- Every existing `MeshbaseColors` usage was migrated; a future colour is added
  as a token to both palettes (and contrast-tested), not as a widget literal.
- The app rebuilds `MaterialApp` when the model's mode or accent changes;
  restore loads the preferences even when no radio is saved, so the choice is
  not tied to `device`.
- Light mode has its own semantic values, including a light terminal surface,
  dark-on-light bubble/badge pairings and a low-alpha muted own-bubble colour
  that still passes contrast.
- The dark default's colours, typography and widgets do not change. Accent
  choices are the only intentional variation in dark mode.
- The docs describe the light/dark dual palette and no longer say the app is
  dark-only; `docs/maps.md` no longer lists light theme as out of scope.

## Alternatives considered

- *Keep `MeshbaseColors` as static constants and add a second light class*:
  rejected, because every widget would have to branch on brightness at every
  use and the two sets would drift.
- *Follow the system by default*: rejected; the owner chose Dark as the
  default, and existing installs should not change appearance after upgrade.
- *Free-form colour picker*: rejected; arbitrary colours cannot be tuned for
  contrast in both modes. The curated set is the supported surface.

## Android appearance extension

Dark and the six curated accents remain the defaults and fallback. Android
12 and later can use the system accent seed to generate paired Material
primary tones while retaining semantic surfaces. Recheck the seed on resume.
Android 13 themed launchers can use the monochrome foreground layer.
Edge-to-edge windows use contrasting system icons. Reduced motion skips
animated chat navigation, send-control fades, theme changes and the subtle
feedback used when switching themes or accents.
