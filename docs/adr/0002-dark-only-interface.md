# Dark-only interface for v1

**Status: Superseded for theme modes by
[ADR-0007](0007-theme-modes-and-accent-colours.md).** The token-first
consequence remains in force, but the app now offers Dark (default), Light and
System plus curated accents. This ADR is kept for the historical reasoning.

Meshbase ships one hand-tuned dark theme, with no light theme and no
`ThemeMode` switch.

The app exists to be read at night, outdoors, next to a radio: near-black
ground with text at high contrast suits that setting, and one theme lets every
screen be tuned once rather than maintaining two surfaces that both need
verification.

**Considered Options**

- *Light and dark, following the system*: the conventional Material choice, but
  it doubles the visual surface to build and test for a v1, and nobody asked
  for a light mode.
- *Dark with a light variant behind a setting*: the same double surface, hidden
  in a setting that would be only half-tested.

**Consequences**

Colours must be expressed as semantic theme tokens even though there is only one
theme today; a future light theme is then a token-set addition rather than a
screen-by-screen rewrite. Widget tests assert against tokens, not literals.
