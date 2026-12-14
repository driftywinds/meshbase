# Meshbase

**A modern Material 3 Android client for [MeshCore](https://github.com/meshcore-dev/meshcore) mesh radios.**

Meshbase replaces the reference client's interface with a denser, faster, more
modern one: chats, contacts, a live node map and full device configuration, all
talking to your radio over Bluetooth.

> **Status:** bootstrap. The app is being scaffolded; see `docs/` and the issue
> tracker for the build plan.

## Layout

| Path | What lives there |
| --- | --- |
| `lib/` | Flutter application code |
| `test/` | Unit, widget and integration tests |
| `_research/` | Reference material: screen inventories extracted from competitor captures |
| `docs/` | Architecture, ADRs and agent-facing documentation |
| `.github/workflows/` | CI, Android release automation |

## Development

Flutter SDK and Android toolchain paths are documented in `AGENTS.md`.

## Not in Meshbase

- **Airlink** — never implemented, never mentioned in the product.
- **MeshOS cloud features** — internet messaging and advert assist, the MeshOS
  global channel, spam blocker, wardrive, the community map and MeshOS observer
  toggles. They depend on MeshOS's own backend, not on the MeshCore protocol.
- **A map, for now** — the Maps tab ships as a placeholder in v1.0.

These are deliberate exclusions, not gaps; please do not "restore" them.
