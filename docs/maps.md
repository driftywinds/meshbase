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

## Markers

- **Data source**: `ContactView.latE6`/`lonE6` for contacts and
  `RadioDevice.latE6`/`lonE6` for the radio itself. No phone GPS, no guessed
  positions, no online network layer.
- **Plausibility**: matches MeshCore Open's `isPlausibleLocation` check — both
  coordinates must be present, latitude within ±90, longitude within ±180,
  and not both within `1e-6` of zero. Invalid/missing points are not plotted.
  `mapMarkersFromModel` in `lib/features/map/map_markers.dart` owns this.
- **Styling**: contacts use the adapted MeshCore Open type palette
  (`MeshbaseMapColors`: chat, repeater, room server, sensor; unknown falls back
  to `surfaceRaised`) and type icons; the self marker is a `surface` disc with
  `accent` `person_pin_circle` icon and is drawn last so it sits on top.
  Markers expose separate semantics labels; visible node labels at zoom 14+
  are deferred to the map design prototype.
- **Live updates**: `MapPage` listens to `AppModel`; adding a contact or
  changing the radio's reported location updates markers without reloading the
  app.
- **Initial camera**: multiple plotted points use `CameraFit.coordinates`
  (72 px padding, max zoom 16); one point centres at zoom 12; no points fall
  back to `(0, 0)` at zoom 2. The camera is set once when the map opens; map
  controls come in a later slice.

## Marker card

- Tapping a marker opens a floating bottom card raised above the always-visible
  OpenStreetMap attribution. The close button dismisses it; the selected
  marker stays in place until another marker is tapped.
- Contact cards show the display name, type, reported position (5 decimals),
  last heard age when available, and path label. **Open chat** follows existing
  thread routing: chat and room servers open `contact:<id>`, while repeaters
  and sensors open the `cli:<id>` transcript; **Details** opens
  `ContactDetailPage`.
- **Center** moves the map to the marker at zoom 14 or closer (keeping a closer
  zoom). **Copy** copies the displayed `lat, lon` pair and shows the standard
  copied snackbar.
- Self cards show the radio/node name, `You`, coordinates, Center and Copy
  only — no chat or contact details actions.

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
