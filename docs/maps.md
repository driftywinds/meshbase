# Maps

The Maps destination is being built in slices from the Wayfinder map
[Maps tab — MeshCore Open map feature parity](https://github.com/driftywinds/meshbase/issues/93).
The implementation source of truth is `lib/features/map/`.

## Current foundation

- **Base layer**: OpenStreetMap raster tiles at
  `https://tile.openstreetmap.org/{z}/{x}/{y}.png`, rendered through
  `flutter_map` 8.4.0 with the Meshbase dark tile filter only in dark mode;
  light mode shows the tiles in their own colours (ADR-0007). There is no API key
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
- **Styling**: contacts use the adapted MeshCore Open type palette from the
  active theme (`context.palette.mapChat`, `mapRepeater`, `mapRoomServer`,
  `mapSensor`; unknown falls back to `surfaceRaised`) and type icons; the self
  marker is a `surface` disc with an `accent` `person_pin_circle` icon and is
  drawn last so it sits on top. Light-mode marker fills are pastel so the
  dark `textPrimary` icon stays legible.
  Markers expose separate semantics labels; visible node labels at zoom 14+
  are deferred to the map design prototype.
- **Live updates**: `MapPage` listens to `AppModel`; adding a contact or
  changing the radio's reported location updates markers without reloading the
  app.
- **Initial camera**: multiple plotted points use `CameraFit.coordinates`
  (72 px padding, max zoom 16); one point centres at zoom 12; no points fall
  back to `(0, 0)` at zoom 2. The camera is set once when the map opens.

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

## Controls, legend and filters

- **Control rail** (lower-left, while markers are visible and no marker card is
  open): zoom in, zoom out, fit visible markers, and Center on your radio when
  a plausible self location exists. Zoom stays within the tile layer's 2–19
  range. Fit uses the same camera rules as the initial camera over the
  currently visible markers (fallback `(0, 0)`, zoom 2 when filters hide all
  markers; single point zoom 12; multiple points `CameraFit.coordinates`,
  72 px padding, max zoom 16). Center-on-self uses zoom 14 or keeps a closer
  zoom. Adapted from MeshCore Open's map control rail (`map_screen.dart` at
  89c1fb8).
- **Legend** (upper-left, non-interactive): shows total shown, contact count
  and self count, plus a per-type legend count for each visible kind (chat,
  repeater, room server, sensor, unknown fallback, self). Counts update live
  when markers or filters change.
- **Filter button** (upper-right, badge shows the active filter count) opens a
  bottom sheet with:
  - node-type chips for chat, repeater, room server and sensor; the unknown
    fallback stays visible;
  - last-seen chips: All time, 1 hour, 24 hours, 7 days, 30 days, 6 months.
    `All time` is `0`; otherwise a contact stays visible when
    `now.difference(lastAdvert).inHours <= limit`, matching MeshCore Open's
    `mapTimeFilterHours` check against Meshbase's nullable `lastAdvert`.
    Contacts without a reported `lastAdvert` are hidden while a time limit is
    active. The self marker is always kept.
- **Clear filters** resets the in-memory state from the sheet or from the
  filtered-empty card. When contacts exist but every contact is filtered out,
  the map shows a distinct "No nodes match these filters" card with Clear
  filters, not the no-reported-locations state.
- **Persistence** lives in the existing SQLite `meta` table under `mapState`
  as versioned JSON (see `docs/message-store.md`). Camera center/zoom and the
  filter selection restore when the map is reopened after an app relaunch.
  Saves are debounced (250 ms) and flushed on dispose so map gestures do not
  block on SQLite; the filter sheet and camera controls feed the same save.
  Missing, corrupt or unknown-version values return null and the map keeps its
  normal defaults (initial camera fit and all contact types / all time).
- **Search** (upper-right magnifier) opens a compact overlay field. It matches
  contact display names/radio names/advert names by exact, prefix, word-start
  and substring ranks, then public-key prefixes (reference ranking semantics
  from `map_screen.dart`/`contact_search.dart` at 89c1fb8, adapted without the
  fuzzy typo layer). Results show type and reported-position state; selecting a
  currently visible marker closes search, centers it at zoom ≥14 and opens its
  card. Results with no reported position or hidden by filters are shown
  disabled with that reason.
- **Public-key prefix filter** (filter sheet switch + field): 2–64 hex
  characters, applied along with type and last-seen filters. An invalid or
  empty prefix never hides markers: it shows the hex validation error, is not
  counted as active and leaves the current map visible. Valid prefixes count
  as one active filter and clear/reset with the other filters.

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
firmware/protocol changes, and new map tile styles beyond the light/dark
behaviour in ADR-0007.
