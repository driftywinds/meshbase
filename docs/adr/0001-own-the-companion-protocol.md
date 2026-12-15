# Own the companion protocol implementation in Dart

Meshbase implements the MeshCore companion protocol itself, as a pure-Dart
package (`packages/meshcore_protocol`), instead of depending on an existing
client library.

The only Dart implementation published to pub.dev, `meshcore_dart`, is
**GPL-3.0**; depending on it would force Meshbase itself to be GPL-3.0, and it
is a small, early (0.2.0) hobby project that does not cover most of the
firmware's commands. Upstream firmware and every official client library
(`meshcore.js`, `meshcore_py`, `meshcore-cli`) are **MIT** and the protocol is
documented in `docs/companion_protocol.md` with the firmware source as the
authority. The app also needs behaviour the official client libraries do not model —
chunking at 176 bytes, app-owned history, and per-radio capability discovery.

**Considered Options**

- *Depend on `meshcore_dart`*: fastest start, but GPL-3.0 relicensing and an
  incomplete command set.
- *Port `meshcore.js`*: MIT and the most complete reference, but a rewrite
  either way and a second-language translation step.
- *Own implementation*: more work up front, no license encumbrance, and a
  package that can be tested against golden frames on the Dart VM.

**Consequences**

The protocol package must stay Flutter-free, and every frame the app sends
needs a golden-byte test derived from firmware source, because the protocol
documents trail the firmware.
