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
- **Permissions**: `android/app/src/main/AndroidManifest.xml` declares
  `android.permission.INTERNET` for tile requests. `ACCESS_FINE_LOCATION` and
  `ACCESS_COARSE_LOCATION` are foreground-only for the phone's own position
  (Map → Go to phone location and the Radio settings location picker); there is
  no background location permission. Only an explicit user tap asks the OS
  for permission.
- **Tile errors**: failed tiles show a non-blocking banner with a Retry action
  that resets the tile layer. The empty state explains that no node has
  reported coordinates yet; only plausible radio/contact advert positions
  count.
- **Tests**: widget tests inject `FakeMapTileProvider` through
  `MapPage.tileProvider` (and `MeshbaseApp.mapTileProvider`); no test touches
  the network or the cache plugin.

## Markers

- **Data source**: `ContactView.latE6`/`lonE6` for contacts and
  `RadioDevice.latE6`/`lonE6` for the radio itself. No guessed positions and
  no online network layer. The phone's own position is never a node: it is a
  separate dot layer with no legend count and no clustering.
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
  Markers expose separate semantics labels; node labels are drawn by the
  separate non-interactive layer described below.
- **Live updates**: `MapPage` listens to `AppModel`; adding a contact or
  changing the radio's reported location updates markers without reloading the
  app.
- **Initial camera**: multiple plotted points use `CameraFit.coordinates`
  (72 px padding, max zoom 16); one point centres at zoom 12; no points fall
  back to `(0, 0)` at zoom 2. The camera is set once when the map opens.

## Clustering, overlap handling and labels

The zoom thresholds, half-step zoom bucket, 64px grid, cluster fit and label
geometry are adapted from MeshCore Open's `lib/screens/map_screen.dart` at
`89c1fb8` (MIT; see `third_party/meshcore-open/LICENSE`). The spatial overlap
stack and chooser are a **Meshbase addition**: the pinned reference has no
spatial spread/peek behaviour and never hides coincident contacts.

- **Zoom state**: `MapPage` tracks the reference bucket
  `(zoom * 2).roundToDouble() / 2` plus a raw-zoom label flag. Both initialize
  from the initial camera zoom, resync when the map is ready, and update from
  controller moves and gestures through `onPositionChanged`; a bucket or
  label-visibility change calls `setState`, while camera persistence is
  unchanged. This matches the reference's half-step rebuild
  (`map_screen.dart:995-1007`).
- **Clusters below bucket 12.5** (`_clusterOffZoom = 12.5`,
  `map_screen.dart:91-99`): visible non-self contacts, excluding the currently
  selected visible contact, are grouped in a latitude/longitude grid with
  `cellDegrees = 360 / (256 * 2^bucketZoom) * 64`. The key is
  `floor(latitude / cellDegrees):floor(longitude / cellDegrees)`. This is the
  reference's documented non-Mercator approximation, so cells are not square in
  screen pixels away from the equator. A cell with one contact renders its
  normal individual marker (Meshbase keeps the regular 36px marker rather than
  the reference's 15px dot, preserving tap targets); a cell with two or more
  renders a numbered cluster at the **arithmetic mean** of member latitudes and
  longitudes. Cell and member order follow first insertion. The self marker
  never joins this contact-only cluster; self occlusion is resolved separately
  below. At bucket zoom `>= 12.5` contacts expand individually (before the
  Meshbase proximity-stack rule below).
- **Selected contact and self rules**: below bucket 12.5, a selected visible
  contact is excluded from the reference contact grid and appended individually
  last so it stays on top. At bucket `>= 12.5` the selected marker is **not**
  excluded from proximity grouping: a selected member stays in its stack while
  its card is open, the stack is marked selected (accent border and selected
  semantics), stays tappable and still lists every member in the chooser. A
  selected high-zoom singleton is appended individually last. A selected id
  hidden by filters is not appended. Self normally renders as the ordinary
  `map-marker-self` marker: at high zoom it joins proximity grouping like any
  other marker, and at low zoom it stays individual after unselected contacts
  when it overlaps nothing. At low zoom, if self's hitbox overlaps a rendered
  contact cluster or singleton in screen space (center distance below self's
  20px half-hitbox plus the item's 20px single / 23px cluster half-hitbox,
  where the 23px is half the 46px `kMapClusterHitboxPx` declutter geometry
  side, not the cluster's 48dp touch target),
  Meshbase merges self and **all** overlapped rendered items into a stack keyed
  `map-stack-self`, drawn with the self `person_pin_circle` icon and listing
  every merged member. Any selected rendered singleton caught in that merge is
  included too, so nothing is painted over or becomes unreachable.
- **Overlap stacks at bucket `>= 12.5` (Meshbase addition)**: grouping uses
  true Web Mercator screen-space proximity at the bucket zoom, not a degree
  grid. Projection uses the standard `256 * 2^zoom` world:
  `x = (lon + 180) / 360 * worldSize`,
  `y = (1 - ln(tan(pi/4 + latRad/2)) / pi) / 2 * worldSize`, with latitude
  clamped to Web Mercator's ±85.05112878° limit. Visible markers are scanned in
  input order; the first unassigned marker is the group anchor and later
  unassigned markers whose Euclidean Web Mercator center distance is **strictly
  less than 40px** join that anchor's group. There is no chaining, so grouping
  is deterministic; the 40px threshold matches the 40px declutter distance,
  independent of the 48px touch hitbox around the painted marker,
  hitbox side, and the longitude delta wraps across the antimeridian. A group
  of one stays an individual marker; two or more become a `MapOverlapStack`
  keyed by the anchor marker id (`map-stack-<anchorId>`) at the arithmetic
  mean of its members' coordinates, in input order. Centroids unwrap every
  member longitude relative to the first member along the shortest delta,
  average, and normalize to [-180, 180), so a group straddling the antimeridian
  stays near ±180 instead of averaging to 0 in the Gulf of Guinea. The same
  date-line-aware centroid applies to low-zoom self-merged stacks (and is
  unchanged for ordinary non-wrapping clusters/stacks). This fixes old degree-cell
  boundary misses, handles high-latitude Mercator stretching, and keeps
  non-overlapping markers in the same old grid cell individual. A stack uses
  the `layers_outlined` icon, or `person_pin_circle` when it contains self;
  warning-container fill, warning border, count badge, and accent border when
  selected. Stacks dissolve as increasing zoom buckets separate members
  (distance grows). Tapping a stack opens a bottom sheet titled with the count
  that lists **every** live member with type icon, name and type; self is
  listed as `You` with the radio name. Choosing a member closes the sheet and
  opens that marker's normal card. Closing the card clears selection and the
  normal stack returns. The open sheet is live: it rebuilds from the current
  filtered markers and reconciles against the original member ids, so removed
  or filtered-out members disappear, moved members update in place and the
  count changes. While a stack
  still holds two or more original members its whole member list (including
  newly joined members) is kept; once it dissolves without such a stack, the
  chooser lists **every** surviving original member — even when they are now
  several separate individual markers — in original order. An emptied group
  shows `No nodes here now`, and a stale id cannot be selected. Markers are
  never moved to invented offsets.
  This is Meshbase's truthful reachability answer for exact same-coordinate
  contacts, which otherwise have no separate tap target: the chooser lists all
  of them. The pinned reference does **not** solve spatial overlap: it has no
  spatial clustering at high zoom, no spread/peek and no chooser; it only
  highlights hop-key prefix collisions below.
- **Cluster tap**: fits the members' minimum/maximum latitude/longitude bounds
  with `CameraFit.bounds(bounds: LatLngBounds(minLat, minLon, maxLat, maxLon),
  padding: EdgeInsets.all(72), maxZoom: 16)` — the reference `_zoomToCluster`
  semantics (`map_screen.dart:1744-1835`). After the fit, decluttering
  recomputes; zooming past the cluster-off bucket expands the cluster into
  individual markers or Meshbase stacks. The fit control still fits all visible
  underlying markers with the existing `CameraFit.coordinates` rules.
- **Overlap-prefix highlight (reference adaptation)**: computed on the
  already-filtered visible underlying markers (clusters/stacks do not change
  the input), including a selected marker. The hop-hash byte width is the
  radio's `pathHashMode + 1`, clamped to 1–3 (default 1 when no device is
  known). Only repeaters and room servers with at least `byteWidth * 2` hex
  characters participate; they collide when their lowercase public-key first
  `byteWidth * 2` characters match. Colliding individual markers keep their
  type fill but get the theme's warning border, and their labels are prefixed
  `<hexprefix>:<name>` (when a name exists) using the same lowercase prefix.
  Meshbase uses the full `byteWidth * 2` prefix in labels for all widths; the
  reference's label hard-slices the first two hex characters even for wider hop
  hashes — an intentional documented difference. Collisions are never lost
  when markers are grouped: a cluster containing any colliding member gets a
  warning border and a danger warning badge
  (`map-collision-cluster-<cellkey>`), and a stack containing any colliding
  member gets a danger warning badge (`map-collision-stack-<anchorId>`).
  Chat, sensor and unknown markers never participate. This mirrors only the
  reference's prefix-collision highlight (`map_screen.dart:1570-1618`); it is
  not spatial grouping. Filters and live model updates (including radio
  `pathHashMode` changes) recompute it.
- **Labels**: a separate `MarkerLayer` after the marker layer holds
  `IgnorePointer` + `ExcludeSemantics` markers keyed `map-label-<id>` /
  `map-label-self`: a pill that hugs its text, capped at the 140x26 marker
  size, `Alignment.topCenter`, translated up 20px, one line with ellipsis, and
  only theme palette tokens (normal `surface` / `textPrimary` / `outline`;
  overlap `warningContainer` / `warning`). Normal
  contact labels and the self label `You` appear only at **raw** camera zoom
  `>= 14` (`_labelZoomThreshold`), independent of the half-step bucket. A
  visible selected contact's label is unconditional when that contact is drawn
  individually, even below 14 (reference). Clusters and stacks emit no labels;
  at high zoom a selected contact stays inside its stack (reachable through the
  chooser and card) rather than emitting an individual label. Existing marker
  semantics and tap targets stay on the marker layer; labels add no semantics
  and do not intercept taps.
- **Counts and controls**: legend counts, per-type legend counts, fit, search
  visibility and filter empty states use the filtered underlying markers,
  never cluster/stack widgets. Type, last-seen and public-key-prefix filters
  apply before decluttering and highlight detection; live `AppModel`
  add/move/remove updates recompute all three. No network, guessed positions or
  tile cache changes were added. All widget tests inject
  `FakeMapTileProvider`.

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
  open): zoom in, zoom out, fit visible markers, and Center on radio location
  (`Icons.settings_input_antenna`) when a plausible self location exists. Zoom
  stays within the tile layer's 2–19
  range. Fit uses the same camera rules as the initial camera over the
  currently visible markers (fallback `(0, 0)`, zoom 2 when filters hide all
  markers; single point zoom 12; multiple points `CameraFit.coordinates`,
  72 px padding, max zoom 16). Center-on-self uses zoom 14 or keeps a closer
  zoom. Adapted from MeshCore Open's map control rail (`map_screen.dart` at
  89c1fb8).
- **Go to phone location** (lower-right, above the attribution, while no marker
  card is open): uses `Icons.my_location`, distinct from the rail's radio icon,
  and asks the phone, not the radio, for its position through
  `DeviceLocationService`. While waiting the control shows a progress
  indicator and is disabled. A fix moves the camera to
  `max(current zoom, 14)` — 14 is Center-on-self's street-level zoom — and
  draws a distinct accent dot in its own marker layer. The dot is labelled
  "Your location (phone)", is not a contact or self node, is excluded from
  the summary and legend, and never enters clustering. Permission, disabled
  service and unavailable results show the shared SnackBars; permanently
  denied offers Settings that opens app settings, while disabled location
  services offer Settings that opens location settings — both through the
  service.
- **Floating controls** — search, filters, offline maps, field layers and the
  zoom rail use one shared tile style: `surface` background, `textPrimary`
  icon, `MeshbaseRadius.md`, the same elevation and 48 dp targets. The accent
  is used only while a control is active: filters applied, layers on (any
  visible layer, trail or drawing), an offline region selected, or search open.
  Resting actions stay `textPrimary`.
- **Radio location picker**: Radio settings → Location replaces typed
  coordinates with a full-screen map using the same tile layer, dark filter
  and attribution. The map centre, shown by a fixed crosshair, is the chosen
  point; panning moves it and a tap recentres there. "Use current location"
  uses the phone's position, "Enter manually" validates latitude ±90 and
  longitude ±180, and "Set location" returns the point to the existing
  `setAdvertLatLon` save path. During camera motion, confirmation uses the
  requested destination. A map gesture takes over from the animation.
  Panning, tapping or opening manual entry also supersedes a pending
  phone location lookup. Back cancels with no write. Opening the picker
  never asks for permission. The control panel scrolls when space is tight,
  leaving at least 45% of the body for the map.
- **Legend** (upper-left, non-interactive): shows total shown, contact count
  and self count, plus a per-type legend count for each visible kind (chat,
  repeater, room server, sensor, unknown fallback, self). Counts update live
  when markers or filters change. The count and contact/self summary are
  separate `Wrap` children with spacing so they never touch; the per-type
  counts stay on the second `Wrap` line.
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

Zoom bucketing, clustering thresholds, the grid approximation, overlap-prefix
highlighting and label geometry are adapted in
`lib/features/map/map_declutter.dart` with the same upstream notice. The
spatial overlap stack and chooser are Meshbase's own addition.

OpenStreetMap data is © OpenStreetMap contributors, available under the Open
Database License; the public tile server has its own usage policy. Meshbase
uses it only for interactive live viewing: no bulk download, prefetch or
offline tile archive.

## Offline vector regions

Map → Offline maps → Download this area uses the map center and a default
3 × 3 zoom-13 extract. Expand the options to choose a 1 × 1, 3 × 3 or 5 × 5
grid. Overview, Standard and Detailed select source zoom 12, 13 and 14.
The width estimate uses the center latitude. The live OpenStreetMap picker
shows the exact tile grid and lets you pan or enter a center. Downloading
shares the area with OpenFreeMap. It requests metadata then up to 25 tiles
serially, at most 1.9 MB each (49.4 MB total), with no background refresh
or raster prefetch ([offline terms](https://openfreemap.org/tos/)).
Roads, trails, waterways, parks and places take priority over buildings.
Detailed also includes available building outlines and named points of
interest. Dense areas can omit smaller features. Attribution is
automatic. Data © OpenMapTiles and © OpenStreetMap contributors,
[ODbL](https://www.openstreetmap.org/copyright).

The library also accepts a GeoJSON FeatureCollection from the Android
file picker or a direct HTTPS link to an authorized offline extract. Name
the area and enter its required attribution. No redirects, automatic
downloads, tile prefetch or sharing. Cancel a download before saving. The
library shows payload size and supports permanent deletion. Package data
is separate from chat history in field_maps.db. The link is never persisted.

Choose Downloaded to use the most recent saved area or tap another area
from the list. The Map tab remembers the selection across restarts and
skips live tile requests. Choose Live to resume online tiles. Switch
away from the selected area before deleting it. Data is WGS84 longitude, latitude
within Web Mercator limits. Supported shapes are points with optional name,
line strings, polygon outlines and their multi variants. Limit per extract
is 8 MiB, 50,000 coordinates, 500 pins and 5,000 lines. This is for local
field extracts. There is no bundled street atlas or route guidance.

## Offline raster maps

Choose **Offline maps > Import MBTiles**, select a trusted file licensed for
offline use and check the name and attribution before saving. Open the saved
region to see its tiles. Gaps in coverage or missing zoom levels can leave
areas blank. Switch to Live to resume network tiles.

Meshbase reads a temporary copy of the [MBTiles archive](https://github.com/mapbox/mbtiles-spec/blob/master/1.3/spec.md)
and accepts flat metadata and tiles tables with TMS coordinates at zooms 0-19.
Each tile must decode as a single square PNG or JPEG of 256 or 512 pixels per
side. Limits are 128 MiB per file, 10,000 tiles and 512 KiB per tile.
Vector tiles and SQL views are unsupported. Cancelling the tile import rolls
back the new region. Previously saved GeoJSON regions remain available.

## Field layers

The layer control above phone location works on online and offline maps.
Existing node filters remain independent. Additional layers show snapshots
taken on selection. Toggle off and back on to refresh. Shared pins use only
exact received decimal latitude/longitude pairs (optional geo: prefix)
in loaded messages. Their origins are unverified. The GPS layer uses the
latest saved GPS entry for each known node. Activity uses advert times.

Private waypoints, completed contact trace responses and explicitly saved
coverage sessions use field_notes.db on this phone, separate from message
history. Remove them from their layer tools. Coverage records only while
the recorder is visible. It matches receive-log events against phone GPS
fixes up to 30 seconds old. Both timestamps, reported accuracy, position,
RSSI and SNR are saved, with no packet contents. Sessions stop on background
or after 500 points. A phone fix describes the area of reception, never the
sender location. Missing samples do not imply absent coverage. Viewing
points on the online map may request tiles for the area.

Observed paths lists up to 30 measured trace replies per radio, newest
first. Expand multiple traces to compare and select one to step through
numbered candidates. The replay bar steps through every hop and shows its
measured SNR. Unknown positions leave the map unchanged. End replay to keep
the numbered map pins. Hashes use TraceData.hashSize. No hop
position is supplied by the trace. Match only unique local prefixes and
label them as possible matches using current advert positions. Never draw
an inferred link through missing hops. Configured contact paths remain
separate from received traces.

## Deferred roadmap

Recorded in the map's fog on issue #93: online network layer and opt-in upload,
guessed locations from repeater paths, shared map pins and coordinate links,
animated trace playback, telemetry-driven location refresh and in-app pin deep links.

See [coverage heatmaps](coverage-heatmap.md) for measured signal comparisons
and [terrain profiles](terrain.md) for experimental line-of-sight estimates.

Out of scope: keyed tile providers, firmware/protocol changes, and new map tile
styles beyond the light/dark behaviour in ADR-0007.

## Local trails

Open Map → Field layers → Trails. Recording requests foreground phone location
only after consent and stops on app deactivation or leaving the recorder.
Save or discard the in-memory draft. Saved trails remain in field_notes.db
until deleted. Nothing is broadcast. Showing a trail pans the map, so live
map providers may receive tile requests for that area.

Import accepts UTF-8 GPX tracks, routes and waypoints within Web Mercator
limits, with up to 2 MiB, 5,000 points and 256 segments. Export writes a
GPX 1.1 track, preserving gaps, coordinates, available elevations and
timezone-qualified times in UTC. Other metadata is discarded. Exported files
contain sensitive location data and are independent of saved trails.

## Local drawings

Map → Field layers → Drawings starts a route, boundary, circle or annotated
point. Pan until the crosshair is over the intended location and tap Add
point. Use Undo to correct placement, then Save to name the shape or enter
the point annotation. Circle placement takes the centre and one edge point.
Distance and perimeter are spherical estimates, independent of terrain.
Each line or boundary supports up to 128 vertices. Up to 100 drawings can
be kept in the local field notes database. No drawing is broadcast.

Tap a saved drawing to focus it, switch visibility without moving the map,
or delete with confirmation. Visibility and unfinished drafts are temporary.
Touch a drawing marker on the map for its label and measurements.
