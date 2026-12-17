# Maps

The Maps destination is being built in slices from the Wayfinder map
[Maps tab — MeshCore Open map feature parity](https://github.com/driftywinds/meshbase/issues/93).
The implementation source of truth is `lib/features/map/`.

## Current foundation

- **Base layer**: OpenStreetMap raster tiles at
  `https://tile.openstreetmap.org/{z}/{x}/{y}.png`, rendered through
  `flutter_map` 8.4.0 with the Meshbase dark tile filter. There is no API key
  or keyed tile provider.
- **Attribution**: `© OpenStreetMap contributors` and
  `https://www.openstreetmap.org/copyright` are always visible on the map.
- **Identity**: tile requests identify the app with
  `User-Agent: Meshbase (+https://github.com/driftywinds/meshbase)` and
  `userAgentPackageName: com.dw.meshbase`.
- **Lazy loading**: `HomeShell` creates the map only when the Map tab is first
  opened, keeps it alive in the tab stack, and never loads tiles from the
  Chats, Contacts or Settings tabs.
- **Network permission**: `android/app/src/main/AndroidManifest.xml` declares
  `android.permission.INTERNET` for tile requests. The map adds no location
  permission and uses no phone GPS.
- **Tile errors**: failed tiles show a non-blocking banner with a Retry action
  that resets the tile layer. The empty state explains that no node has
  reported coordinates yet; only plausible radio/contact advert positions
  count.
- **Tests**: widget tests inject `FakeMapTileProvider` through
  `MapPage.tileProvider` (and `MeshbaseApp.mapTileProvider`); no test touches
  the network or the cache plugin.

## Attribution and licenses

The tile URL and dark filter are adapted from
[`zjs81/meshcore-open`](https://github.com/zjs81/meshcore-open) at commit
`89c1fb85791b48a80095213ea971cc8ff0299944` (MIT). The full upstream notice is
in `third_party/meshcore-open/LICENSE`, registered under Settings → Licences
through `LicenseRegistry`, with provenance in
`third_party/meshcore-open/README.md`.

OpenStreetMap data is © OpenStreetMap contributors, available under the Open
Database License; the public tile server has its own usage policy. Meshbase
uses it only for interactive live viewing: no bulk download, prefetch or
offline tile archive.

## Deferred roadmap

Recorded in the map's fog on issue #93: online network layer and opt-in upload,
guessed locations from repeater paths, shared map pins and coordinate links,
offline tile cache/downloads, path trace maps, line-of-sight analysis,
telemetry-driven location refresh, GPX export and in-app pin deep links.

Out of scope: phone GPS/Android location permission, keyed tile providers,
firmware/protocol changes, and light theme.
