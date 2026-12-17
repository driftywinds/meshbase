# Map port requirements: MeshCore Open to Meshbase

Research for [#94](https://github.com/driftywinds/meshbase/issues/94) and the
Maps map, [#93](https://github.com/driftywinds/meshbase/issues/93). This note
is research only: it does not add dependencies or production code.

Inputs:

- Meshbase at `f41dec494fe28c032a20e03c5e43f0c0980618b7` (Flutter 3.50.3,
  Dart 3.14.3, as reported by the local SDK).
- `zjs81/meshcore-open` at
  [`89c1fb85791b48a80095213ea971cc8ff0299944`](https://github.com/zjs81/meshcore-open/tree/89c1fb85791b48a80095213ea971cc8ff0299944),
  MIT. The file the ticket calls `docs/map-and-location.md` is
  [`documentation/map-and-location.md`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/documentation/map-and-location.md)
  in the pinned tree.
- OSM policy and `flutter_map` sources/pages read on 2026-12-17. Web policy can
  change; the quoted policy is the current text at that date.

## Answers in brief

1. The reference constraints resolve on this toolchain:
   `flutter_map: ^8.4.0` -> **8.4.0**, `latlong2: ^0.9.1` -> **0.9.1**. They
   add **two direct dependencies** and 13 lock entries in total. `flutter_map`
   requires Flutter >= 3.41.0 and Dart >= 3.10.0, both satisfied here. The
   release Android manifest needs the `INTERNET` permission; the debug/profile
   manifests already have it.
2. Only the local map (tiles, markers, dark filter, attribution) can be built
   from the existing `AppModel` / `AppStore` / `RadioController` seams. It needs
   no new state service. Every other reference map feature depends on a
   service, data source, or dependency Meshbase does not have; they stay
   deferred.
3. Inject a fake `TileProvider` into `MapPage` for widget tests. Override
   `getImage` to return `MemoryImage(TileProvider.transparentImage)`; no HTTP,
   cache plugin, or network override is then touched. This was compiled and
   run successfully as an ad-hoc widget test on the local toolchain.
4. OSM requires the exact HTTPS URL, a visible attribution
   (`© OpenStreetMap contributors`, linked to the copyright page), an
   app-identifying `User-Agent` (not a library default), and compliant local
   caching. Bulk download, prefetch, and "offline use" are prohibited on
   `tile.openstreetmap.org`. MIT requires the upstream copyright and
   permission notice to accompany copied or substantially adapted code/docs.
5. The reference's deferred features and their primary files are listed in
   the feature inventory below. In particular, its OSM offline-download
   feature is disabled for OSM and enabled only for Stadia; OSM's policy now
   explicitly forbids bulk/offline downloads, so that part must not be ported
   as-is.

## 1. Dependencies and Android configuration

### Resolved on Meshbase's toolchain

I copied Meshbase's root `pubspec.yaml`, `pubspec.lock`, and
`packages/meshcore_protocol` into a scratch directory and ran the actual pub
resolver with Flutter 3.50.3 / Dart 3.14.3. Adding the reference constraints
as caret constraints produced:

| Package | Constraint | Resolved |
| --- | --- | --- |
| `flutter_map` | `^8.4.0` | 8.4.0 |
| `latlong2` | `^0.9.1` | 0.9.1 |

So the smallest direct-dependency change for the core map is:

```yaml
dependencies:
  flutter_map: ^8.4.0
  latlong2: ^0.9.1
```

`latlong2` 0.10.1 is published and resolves if the dependency is left
unpinned, but `^0.9.1` intentionally excludes it. Staying on the reference
pair avoids an unnecessary API/version change. `flutter_map` itself accepts
`latlong2 >=0.9.1 <0.11.0`; no newer `flutter_map` than 8.4.0 was selected.

Compatibility evidence:

- `flutter_map` 8.4.0 `pubspec.yaml`:
  `environment: sdk: ">=3.10.0 <4.0.0"`, `flutter: ">=3.41.0"`; Meshbase
  declares Dart `^3.14.3` ([pubspec.yaml](../../pubspec.yaml#L6-L8)) and the
  installed SDK reports Flutter 3.50.3. The changelog entry for 8.4.0 records
  the Flutter 3.41 / Dart 3.10 floor.
- `latlong2` 0.9.1 `pubspec.yaml`: `sdk: ">=3.0.0 <4.0.0"`.
- The current reference is `flutter_map: ^8.4.0`, `latlong2: ^0.9.1` in
  [`pubspec.yaml:57-58`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/pubspec.yaml#L57-L58).

### What the two dependencies bring

`flutter_map` 8.4.0's `pubspec.yaml` lists:
`async`, `collection`, `dart_earcut`, `dart_polylabel2`, `flutter`, `http`,
`latlong2`, `meta`, `path`, `path_provider`, `proj4dart`, `uuid`.
`latlong2` 0.9.1 only adds `intl` (already in Meshbase's lock).

The resolver's lock delta against Meshbase's existing lock is 13 packages:

| New lock entry | Version | Comes via |
| --- | --- | --- |
| `flutter_map` | 8.4.0 | direct |
| `latlong2` | 0.9.1 | direct |
| `dart_earcut` | 1.2.0 | `flutter_map` |
| `dart_polylabel2` | 1.0.0 | `flutter_map` |
| `proj4dart` | 3.0.1 | `flutter_map` |
| `uuid` | 4.7.0 | `flutter_map` |
| `fixnum` | 1.1.1 | `uuid` |
| `mgrs_dart` | 3.0.0 | `proj4dart` |
| `wkt_parser` | 2.0.0 | `proj4dart` |
| `unicode` | 1.1.9 | `mgrs_dart` |
| `archive` | 4.7.1 | `unicode` |
| `posix` | 6.5.4 | `archive` |
| `simple_sparse_list` | 0.1.4 | `unicode` |

`http` (1.7.0), `path_provider` (2.1.6), `async`, `collection`, `intl`,
`meta`, `path`, and `vector_math` were already in Meshbase's lock as
transitive dependencies. They are not new direct dependencies. In particular,
do not treat "Meshbase has no direct `http`/`path_provider`" as "these plugins
are absent from the lock": both packages are already present indirectly.
`flutter_map` now depends on them directly, so its tile requests and built-in
cache use them.

### Android/platform configuration

- `flutter_map`'s official installation page lists exactly one Android setup
  step for network tiles: add
  `<uses-permission android:name="android.permission.INTERNET"/>` to
  `android/app/src/main/AndroidManifest.xml`.
- Meshbase's main manifest currently has no `INTERNET` permission
  ([AndroidManifest.xml:1-72](../../android/app/src/main/AndroidManifest.xml));
  the debug and profile manifests do. A release build would therefore get
  blocked tile requests until the main manifest is changed.
- Meshbase's application ID, and thus the value for
  `TileLayer.userAgentPackageName`, is `com.dw.meshbase`
  ([build.gradle.kts:33-46](../../android/app/build.gradle.kts#L33-L46)).
- `flutter_map` 8.4.0's own pubspec declares no Flutter plugin section; it is
  a Dart/Flutter package with raster/vector layers and attribution widgets.
  Its `path_provider` dependency is a plugin; its built-in cache uses
  `getApplicationCacheDirectory()/fm_cache` (see caching below), so no
  externally visible storage or location permission is required by the map.
- No API key is needed for the owner's OSM URL. The reference's Stadia API key
  and provider-selection settings are not part of the core port.

The package's OSM warning is debug-only printing in `TileLayer`; supplying
`userAgentPackageName` removes the inadequate-UA part of the warning. It is
not a runtime permission requirement.

## 2. Feature inventory, dependencies, and Meshbase seams

### Core local map that fits existing seams

Reference core pieces that are useful source material:

- `MapScreen` builds `FlutterMap` with `MapOptions`, `TileLayer`, `MarkerLayer`,
  and dark-filtered tiles
  ([`map_screen.dart:930-1117`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/map_screen.dart#L930-L1117)).
  Tile construction lives in
  [`MapTileCacheService.buildTileLayer:488-530`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/services/map_tile_cache_service.dart#L488-L530):
  `TileLayer` -> optional `ColorFiltered` with the dark matrix
  ([`:437-458`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/services/map_tile_cache_service.dart#L437-L458)).
  The matrix and layer shape are portable; the reference's cache/provider
  architecture is deferred.
- The reference's node markers use contact type for icon/colour
  ([`documentation/map-and-location.md:21-31`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/documentation/map-and-location.md#L21-L31)).
  Meshbase's `ContactType` already has chat, repeater, roomServer, sensor and
  unknown ([app_model.dart:21,201-207](../../lib/core/app_model.dart#L21));
  `ContactView` has `name`, `type`, `publicKeyHex`, `lastAdvert`, path and
  nullable coordinates ([app_model.dart:126-163](../../lib/core/app_model.dart#L126-L163)).
- Meshbase's own radio position is `RadioDevice.latE6/lonE6`
  ([app_model.dart:24-70](../../lib/core/app_model.dart#L24-L70)); contact
  positions are nullable. The controller normalises a contact's `(0,0)` to
  `null` ([radio_controller.dart:1291-1304](../../lib/core/radio/radio_controller.dart#L1291-L1304)),
  while `RadioDevice` defaults both fields to 0; the map must treat `(0,0)` as
  unknown rather than as a point in the Gulf of Guinea.
- The radio controller already keeps the model live: new adverts call
  `model.putContact` ([radio_controller.dart:1503-1519](../../lib/core/radio/radio_controller.dart#L1503-L1519)),
  refreshed adverts do the same ([`:1562-1575`](../../lib/core/radio/radio_controller.dart#L1562-L1575)),
  and self-info refreshes `model.updateDevice` ([`:448-484`](../../lib/core/radio/radio_controller.dart#L448-L484)).
  `AppModel` is a `ChangeNotifier` ([app_model.dart:257-308](../../lib/core/app_model.dart#L257-L308));
  a `ListenableBuilder(listenable: model)` in the map page is the Meshbase
  equivalent of the reference's Provider consumers.
- The existing store already persists radio and contact positions, including
  `latE6`/`lonE6` columns ([app_store.dart:150-165](../../lib/core/app_store.dart#L150-L165))
  and saves/loads them ([`:239-315`](../../lib/core/app_store.dart#L239-L315),
  [`402-470`](../../lib/core/app_store.dart#L402-L470)). No schema migration
  is needed for reported positions.
- `HomeShell` already receives `model` and `controller`
  ([home_shell.dart:14-30](../../lib/app/shell/home_shell.dart#L14-L30)) but
  currently constructs `const MapPage()` at line 29. MapPage must accept those
  seams. The current placeholder
  ([map_page.dart:8-19](../../lib/features/map/map_page.dart#L8-L19)) and its
  shell assertion ([app_shell_test.dart:34-42](../../test/app_shell_test.dart#L34-L42))
  must change when implementation starts.
- Existing routes for the owner's marker action card already accept the same
  model/controller. `ThreadRoute` takes `model`, `threadKey` (use
  `ContactView.key`, i.e. `contact:<id>`), and `controller`
  ([thread_route.dart:24-34](../../lib/features/chats/thread_route.dart#L24-L34));
  `ContactDetailPage` takes `model`, `contactId`, `controller`
  ([contact_detail_page.dart:22-32](../../lib/features/contacts/contact_detail_page.dart#L22-L32)).
- `MapPage` must be added to the app shell; there is no other map route or
  router table to change.

The owner's "visible OpenStreetMap attribution" is **not** present in the
reference's `lib` implementation. Searching the pinned `lib` for the
`flutter_map` attribution widgets, `openstreetmap.org/copyright`, or
`© OpenStreetMap contributors` found no match; `buildTileLayer` returns only
the filtered `TileLayer`. Meshbase must add its own attribution layer from the
requirements in section 4 rather than copying the reference's omission.

### Deferred features and what they would pull in

| Feature | Reference implementation and source | Why it is not in the core port |
| --- | --- | --- |
| Online network layer and opt-in upload | `network_map_api_client.dart` (imports `http`, `latlong2`) defines `https://map.meshcoreopen.org`, `/v1/repeaters`, `/v1/links`, and a 20-degree bbox limit ([1-60](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/services/network_map/network_map_api_client.dart#L1-L60), [199-260](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/services/network_map/network_map_api_client.dart#L199-L254)); `NetworkMapOnlineController` debounces/loads layers ([`network_map_online_layer.dart:19-92`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/widgets/network_map_online_layer.dart#L19-L92)); uploader imports `http`, `package_info_plus`, `shared_preferences`, uses a 24h install ID and receives raw RX frames ([`network_map_upload_service.dart:19-51`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/services/network_map/network_map_upload_service.dart#L19-L51), [119-150](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/services/network_map/network_map_upload_service.dart#L119-L150)); opt-in UI uses `provider` and `url_launcher` ([`network_map_opt_in_dialog.dart:1-35`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/widgets/network_map_opt_in_dialog.dart#L1-L35)). | New network data contract, consent/privacy design, settings, upload queue, and raw-frame pipeline. Meshbase has no such consent/settings or uploader. Viewing alone does not require upload, but fetching an external network still needs a product/privacy decision. Dependencies absent as direct deps: `http`, `package_info_plus`, `shared_preferences`, `url_launcher`; reference state uses `provider` (Meshbase uses `ChangeNotifier`/`ListenableBuilder`). |
| Guessed/estimated locations | Estimator is `estimateGuessedLocations` ([`guessed_location_estimator.dart:22-129`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/helpers/guessed_location_estimator.dart#L22-L129)); map gathers current paths plus persisted recent paths and computes in an isolate ([`map_screen.dart:677-724`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/map_screen.dart#L677-L724), [`1261-1361`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/map_screen.dart#L1261-L1361)); history service has cache/version and up to 100 entries ([`path_history_service.dart:13-36`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/services/path_history_service.dart#L13-L36), [`467-478`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/services/path_history_service.dart#L467-L478)). | Meshbase stores only each contact's current out-path and has no path-history table or service (store schema: [app_store.dart:142-201](../../lib/core/app_store.dart#L142-L201)); an estimate is a heuristic and must never be presented as reported. No new third-party package in the estimator itself (`latlong2` only). Needs path-history persistence and labelled UI. |
| Shared map pins and location messages | Wire format is parsed by `parseMarkerText` (`m:<lat>,<lon>|<label>|<flags>`) ([`marker_message.dart:15-29`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/helpers/marker_message.dart#L15-L29)); formatting/sanitising is in [`marker_label_dialog.dart:10-31`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/widgets/marker_label_dialog.dart#L10-L31); the map collects pins from chat/channel message history ([`map_screen.dart:2964-3068`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/map_screen.dart#L2964-L3068)); chat pin taps push `MapScreen(highlightPosition:, highlightMarkerKey:)` ([`chat_screen.dart:2307-2328`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/chat_screen.dart#L2307-L2328)); plain coordinates open `CoordinateMapScreen` ([`coordinate_map_screen.dart:16-33`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/coordinate_map_screen.dart#L16-L33)). | Needs a chat message-format decision and integration with Meshbase's message store/UI. Persistent removed-pin IDs use SharedPreferences via [`map_marker_service.dart:1-16`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/services/map_marker_service.dart#L1-L16); Meshbase could use its existing `meta` table but that is later work. `provider`, `url_launcher` and `flutter_linkify` appear in this reference flow; core parser only needs `latlong2`. |
| Offline tile cache and downloads | `MapTileCacheService` imports `cached_network_image`, `flutter_cache_manager`, `flutter_map` ([1-6](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/services/map_tile_cache_service.dart#L1-L6)), configures a `CacheManager` and cached provider ([327-356](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/services/map_tile_cache_service.dart#L327-L356), [879-893](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/services/map_tile_cache_service.dart#L879-L893)), and exposes `downloadRegion` ([646-719](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/services/map_tile_cache_service.dart#L646-L719)); its SQLite cache index uses `path_provider` and `sqflite_common_ffi` ([`map_tile_cache_repository_io.dart:1-15`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/services/map_tile_cache_repository_io.dart#L1-L15)). `MapCacheScreen` gates download on `allowsBulkDownload` and the 20,000-tile cap ([`map_cache_screen.dart:263-295`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/map_cache_screen.dart#L263-L295), [682-737](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/map_cache_screen.dart#L682-L737)). | Needs new cache/storage dependencies and UI (plus `provider` in reference). More importantly, OSM's policy forbids bulk download/offline use. The reference itself marks OSM sources `allowsBulkDownload: false` and only Stadia true ([`map_tile_cache_service.dart:92-175`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/services/map_tile_cache_service.dart#L92-L175)); its docs say OSM is for live viewing/cached tiles and Stadia is for bulk offline ([map-and-location.md:190-219](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/documentation/map-and-location.md#L190-L219)). With no keyed providers allowed, this feature needs a self-hosted/other-provider decision, not a straight port. |
| Path trace maps and animations | `PathTraceMapScreen` imports `flutter_map`, `latlong2`, `provider`, path-history/protocol helpers ([`path_trace_map.dart:1-33`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/path_trace_map.dart#L1-L33)); it builds/sends `buildTraceReq` and parses returned per-hop SNR ([`:438-482`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/path_trace_map.dart#L438-L482), [`576-602`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/path_trace_map.dart#L576-L602)); manual typed-hash trace uses `UiViewStateService` and a session draft ([`manual_path_trace_screen.dart:19-64`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/manual_path_trace_screen.dart#L19-L64)); main menu entry is [map_screen.dart:850-874](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/map_screen.dart#L850-L874). | Depends on trace request/response handling, path history/hop resolution, and playback UI. Meshbase's controller currently emits `TraceReceived` ([radio_controller.dart:1479-1480](../../lib/core/radio/radio_controller.dart#L1479-L1480)), but the map/playback and draft state do not exist. Not a first-slice feature. |
| Line-of-sight terrain analysis | Service imports `http` and calls `https://api.open-meteo.com/v1/elevation` ([`line_of_sight_service.dart:5-6`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/services/line_of_sight_service.dart#L5-L6), [`409-413`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/services/line_of_sight_service.dart#L409-L413)); UI uses `flutter_map`, `http`, `latlong2`, `provider`; entry from main map menu is [map_screen.dart:875-917](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/map_screen.dart#L875-L917). | Adds an external elevation service, privacy/error/caching policy, and a substantial chart UI. Meshbase has no elevation service or direct `http` dependency (it is only transitive). Deferred. |
| Telemetry-driven location refresh | `requestTelemetryLocation` listens for telemetry frames, sends a telemetry request, and updates the contact ([`telemetry_location_request.dart:42-130`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/services/telemetry_location_request.dart#L42-L130)); the connector's `updateContactLocationFromTelemetry` changes the contact and persists it ([`meshcore_connector.dart:994-1014`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/connector/meshcore_connector.dart#L994-L1014)); telemetry screen also applies a GPS fix ([`telemetry_screen.dart:204-221`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/telemetry_screen.dart#L204-L221)); map button is [map_screen.dart:2762-2787](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/map_screen.dart#L2762-L2787). | Meshbase can already request telemetry (`requestTelemetry`, [radio_controller.dart:911-916](../../lib/core/radio/radio_controller.dart#L911-L916)) and emits `TelemetryReceived` ([`:1477-1478`](../../lib/core/radio/radio_controller.dart#L1477-L1478)), but it has no contact-location update/persistence path. `ContactView.copyWith` does not currently accept latitude/longitude ([app_model.dart:215-253](../../lib/core/app_model.dart#L215-L253)). Requires telemetry-location semantics and model/store work. |
| GPX export | `GpxExport` imports `package:gpx` and `file_selector` ([`gpx_export.dart:1-9`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/utils/gpx_export.dart#L1-L9)), selects repeaters/contacts/all ([`:59-115`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/utils/gpx_export.dart#L59-L115)), builds GPX 1.1 waypoints ([`:124-155`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/utils/gpx_export.dart#L124-L155)), and saves/shares via `file_save.dart`, which imports `file_selector` and `share_plus` ([`file_save.dart:1-5`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/utils/file_save.dart#L1-L5)); export options live in [`export_screen.dart:57-114`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/export_screen.dart#L57-L114). | Not a map-widget feature; needs new `gpx`, `file_selector`, and `share_plus` direct dependencies plus export/share UI. Deferred. |
| "Deep links" (in-app pin/coordinate navigation, not an OS URL handler) | Docs call tapping a shared pin a "Deep-link from a shared location pin" ([map-and-location.md:12](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/documentation/map-and-location.md#L12)). `MapScreen` accepts `highlightPosition`/`highlightZoom`/`highlightLabel`/`highlightMarkerKey` ([`map_screen.dart:70-84`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/map_screen.dart#L70-L84)) and centers on a highlighted pin ([`:367-388`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/map_screen.dart#L367-L388)); chat pin tap pushes it ([`chat_screen.dart:2307-2328`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/chat_screen.dart#L2307-L2328)). Plain coordinate taps open `CoordinateMapScreen` ([`coordinate_map_screen.dart:16-33`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/coordinate_map_screen.dart#L16-L33), [83-144](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/lib/screens/coordinate_map_screen.dart#L83-L144)). No `app_links`/incoming `meshcore://` map URL handler was found in the pinned app. | The shared-pin/chat part depends on the shared-pin and coordinate-link work above; there is no evidence for OS-level map deep links. Treat the map issue's "deep links" as in-app pin/coordinate navigation unless a separate product decision adds an OS URI scheme. |

## 3. Deterministic flutter_map tile/widget tests

### Package APIs that make this possible

- `TileProvider` is the public extension point. Its documentation says to
  prefer extending it; override
  `ImageProvider getImage(TileCoordinates coordinates, TileLayer options)`
  ([`base_tile_provider.dart:8-17,61-79`](https://github.com/fleaflet/flutter_map/blob/v8.4.0/lib/src/layer/tile_layer/tile_provider/base_tile_provider.dart#L8-L79)).
  The default `supportsCancelLoading` is false, so `getImage` is the method
  called. `TileProvider.transparentImage` is a public 1x1 transparent PNG
  byte array ([`:252-325`](https://github.com/fleaflet/flutter_map/blob/v8.4.0/lib/src/layer/tile_layer/tile_provider/base_tile_provider.dart#L252-L325)).
- `TileLayer` takes a `TileProvider? tileProvider` and otherwise creates a
  `NetworkTileProvider`. Its constructor inserts
  `User-Agent: flutter_map (<userAgentPackageName>)` into the provider's
  headers only if absent ([`tile_layer.dart:230-287`](https://github.com/fleaflet/flutter_map/blob/v8.4.0/lib/src/layer/tile_layer/tile_layer.dart#L230-L287)).
  Passing an explicit provider therefore bypasses network tile construction
  entirely while still letting the test exercise `TileLayer`, map widgets,
  markers and attribution.
- `NetworkTileProvider` also accepts `http.Client? httpClient` and a
  `cachingProvider` ([`network/tile_provider.dart:34-42,108-125`](https://github.com/fleaflet/flutter_map/blob/v8.4.0/lib/src/layer/tile_layer/tile_provider/network/tile_provider.dart#L34-L42)).
  If one wants to test real HTTP-header/URL behavior instead of a fake image,
  injecting an `http.Client` fake and `const DisabledMapCachingProvider()` is
  the narrower unit-test route. It is unnecessary for map-widget tests and
  would otherwise touch the built-in cache plugin. The network image provider
  is `@internal`, so do not subclass it as a test seam.
- Built-in caching is enabled by default on native platforms for
  `NetworkTileProvider` ([`built_in_caching_provider.dart:9-24,25-107`](https://github.com/fleaflet/flutter_map/blob/v8.4.0/lib/src/layer/tile_layer/tile_provider/network/caching/built_in/built_in_caching_provider.dart#L9-L107)),
  uses `path_provider` (`getApplicationCacheDirectory()/fm_cache`), has a 1 GB
  default limit, and uses HTTP freshness headers with a **7-day fallback**
  ([`tile_metadata.dart:25-36,88-93`](https://github.com/fleaflet/flutter_map/blob/v8.4.0/lib/src/layer/tile_layer/tile_provider/network/caching/tile_metadata.dart#L25-L36)).
  `NetworkTileImageProvider` sends conditional `If-Modified-Since`/`If-None-Match`
  requests for expired tiles ([`image_provider.dart:233-269`](https://github.com/fleaflet/flutter_map/blob/v8.4.0/lib/src/layer/tile_layer/tile_provider/network/image_provider/image_provider.dart#L233-L269)).
  A test that injects a fake `TileProvider` never reaches this code, so it
  cannot fail on a missing path-provider plugin or write test files.

### Recommended MapPage test hook

Inject the tile provider at the feature boundary; keep the production default
in one place:

```dart
class MapPage extends StatefulWidget {
  const MapPage({
    super.key,
    required this.model,
    this.controller,
    this.tileProvider,
  });

  final AppModel model;
  final RadioController? controller;
  final TileProvider? tileProvider;
}
```

In the state, use the injected value or create the production provider once:

```dart
late final TileProvider _tileProvider =
    widget.tileProvider ??
    NetworkTileProvider(
      headers: <String, String>{
        'User-Agent': 'Meshbase (+https://github.com/driftywinds/meshbase)',
      },
    );
```

Pass `_tileProvider` to `TileLayer`, alongside the fixed OSM URL and the
BuiltIn caching default. Do not construct a new `NetworkTileProvider` inside
`build` on every rebuild; it owns an HTTP client and caching lifecycle.

Test fake (this exact pattern compiled and passed on Flutter 3.50.3 with
`flutter_map 8.4.0` / `latlong2 0.9.1`):

```dart
class _FakeTileProvider extends TileProvider {
  int requests = 0;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    requests++;
    return MemoryImage(TileProvider.transparentImage);
  }
}

testWidgets('map paints without network', (WidgetTester tester) async {
  final tiles = _FakeTileProvider();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: FlutterMap(
          options: const MapOptions(
            initialCenter: LatLng(0, 0),
            initialZoom: 2,
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              tileProvider: tiles,
              tileDisplay: const TileDisplay.instantaneous(),
              userAgentPackageName: 'com.dw.meshbase',
            ),
            SimpleAttributionLayer.singleLink(
              text: '© OpenStreetMap contributors',
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  expect(tiles.requests, greaterThan(0));
  expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
});
```

`TileDisplay.instantaneous()` avoids fade-in animation timers in the fake;
otherwise `pumpAndSettle` can have tile fade work to finish. `MemoryImage` of
the package's transparent 1x1 PNG uses Flutter's real image decoder but no
network. Do not use `NetworkImage`, the default `NetworkTileProvider`, or a
live HTTP request in a `flutter test`: the test binding blocks network images
and those paths are nondeterministic. If a test checks the real HTTP stack,
inject a mock `http.Client` into `NetworkTileProvider` and explicitly disable
caching with `DisabledMapCachingProvider()`; keep that a service-level test,
not the map widget default.

The fake also proves the widget path without an `HttpOverrides` global; no
network interception is needed. Assertions on marker counts, tap payloads,
dark `ColorFiltered`, and the attribution text can use the same widget.

## 4. OSM tile obligations and MIT notice obligations

### OpenStreetMap tile server

Primary sources:

- [OSMF Tile Usage Policy](https://operations.osmfoundation.org/policies/tiles/)
  (current text read 2026-12-17).
- [OSMF Attribution Guidelines](https://osmfoundation.org/wiki/Licence/Attribution_Guidelines)
  (last edited 2026-09-10 in the fetched page).
- [OpenStreetMap copyright page](https://www.openstreetmap.org/copyright).
- [`flutter_map` direct-OSM guide](https://docs.fleaflet.dev/tile-servers/using-openstreetmap-direct)
  and its [Android installation page](https://docs.fleaflet.dev/getting-started/installation).

Requirements that apply to Meshbase's Android use of
`https://tile.openstreetmap.org/{z}/{x}/{y}.png`:

1. **Exact URL and HTTPS.** Use
   `https://tile.openstreetmap.org/{z}/{x}/{y}.png`. Do not use the HTTP URL,
   alternate hostnames, or `a/b/c` subdomains. The `flutter_map` docs also warn
   against subdomains. No API key is involved.
2. **Visible licence attribution on the map.** Show
   `© OpenStreetMap contributors` (or the other acceptable forms in the
   guidelines) clearly on the map, with a way to reach
   `https://www.openstreetmap.org/copyright` (which explains ODbL). The
   attribution guidelines require it to be legible, near the map, and not
   require interaction to see. The tile policy explicitly says not to hide it
   beneath UI, behind toggles, or off-screen. Use the v8.4
   `SimpleAttributionLayer` (or a custom always-visible overlay), not a
   collapsed disclosure. `ExpandableAttributionLayer` defaults to showing for
   3 seconds then collapsing; the package's own docs warn that this does not
   meet OSM's attribution rules. In v8.4 `RichAttributionWidget` and
   `SimpleAttributionWidget` are the deprecated predecessors of the new
   `*AttributionLayer` widgets.
3. **Identify the app with a valid `User-Agent`.** The policy requires a
   clear, stable identifier naming the app; generic/client-library defaults
   can be blocked. Passing `TileLayer.userAgentPackageName` alone is the
   library's supported configuration: it sends
   `flutter_map (<value>)`. For a stronger, explicit identity use
   `NetworkTileProvider(headers: {'User-Agent': 'Meshbase (+https://github.com/driftywinds/meshbase)'})`
   (or a versioned variant), with a contact URL/email if the owner chooses
   one. Never leave the default `flutter_map (unknown)` or use
   `com.example.app`. The reference's `com.meshcore.open` value is not
   Meshbase's identity. `TileLayer` uses `putIfAbsent`, so an explicitly
   supplied header is preserved. (On Windows/web browser restrictions differ;
   Meshbase's Android app can send it.)
4. **Cache interactively.** The policy requires honouring `Cache-Control`,
   `Expires`, `ETag`, etc.; if the cache cannot read them, cache each tile for
   at least 7 days. Do not send `Cache-Control: no-cache` or
   `Pragma: no-cache` by default. `flutter_map` 8.4's default native
   `BuiltInMapCachingProvider` is designed for this: it stores tiles in an app
   cache directory, computes freshness from HTTP headers with a 7-day fallback
   ([tile_metadata.dart:25-36](https://github.com/fleaflet/flutter_map/blob/v8.4.0/lib/src/layer/tile_layer/tile_provider/network/caching/tile_metadata.dart#L25-L36)),
   and sends conditional requests when stale. Do not disable it in production.
   This is ordinary interactive caching, not an "offline map" feature.
5. **No bulk downloading, prefetching, or offline use.** The policy's section
   4 calls any pre-emptive fetching other than the tiles a user is actively
   viewing prohibited, explicitly including "Download city/country for offline
   use", "Save area for later", pre-seeding, and tile archives. The reference's
   `MapCacheScreen` download flow must **not** be enabled for OSM. The current
   reference already refuses it for OSM via `allowsBulkDownload` and offers
   bulk downloads only for Stadia; with no keyed provider allowed by the map
   decision, bulk offline support needs a separate self-hosted or
   explicitly-offline-permitting provider decision.
6. **No-cache headers, masquerading, or generic proxies.** Do not set
   no-cache defaults, pretend to be another app/browser, or hide behind a
   generic proxy. The policy is best-effort, has no SLA, and may block usage or
   change at any time. Web-specific `Referer` rules do not apply to a native
   Android client. The policy recommends, but does not make mandatory, a
   "Report a map issue" link and HTTP/2 or HTTP/3.

The tile server is for OSM *data* under ODbL; using OSM's public tile server is
subject to its separate tile policy. Attribution is not replaced by the MIT
notice, and the MIT notice is not replaced by OSM attribution.

### MIT licence for MeshCore Open

Primary source:
[`zjs81/meshcore-open@89c1fb8/LICENSE`](https://github.com/zjs81/meshcore-open/blob/89c1fb85791b48a80095213ea971cc8ff0299944/LICENSE).
It is the ordinary MIT text, line 3: `Copyright (c) 2025 zjs81`; lines 11-13
require:

> The above copyright notice and this permission notice shall be included in
> all copies or substantial portions of the Software.

Lines 14-20 disclaim warranty and liability. Thus:

- Keep a verbatim copy of the complete upstream `LICENSE` in the Meshbase
  repository and in the distributed artifact's notices (e.g.
  `third_party/meshcore-open/LICENSE`). A bare "MIT" label, a link, or only the
  copyright line is not the required full notice.
- Add provenance beside it: upstream URL, the pinned commit
  `89c1fb85791b48a80095213ea971cc8ff0299944`, and the files adapted. A small
  `third_party/meshcore-open/README.md` can do this.
- Put a short adaptation header on each copied or substantially adapted source
  file, retaining the upstream copyright and pointing to the full licence, for
  example:

  ```dart
  // Adapted from zjs81/meshcore-open at
  // 89c1fb85791b48a80095213ea971cc8ff0299944.
  // Copyright (c) 2025 zjs81. MIT License; see third_party/meshcore-open/LICENSE.
  ```

  The same attribution/provenance applies to documentation that is copied or
  substantially adapted from `documentation/map-and-location.md` (the file the
  map notes called `docs/map-and-location.md`). Independent explanatory prose
  or unmodified behavioural facts are not a "copy", but an adapted document
  should carry the notice to stay clearly within the licence.
- Meshbase's Settings -> Licences page calls `showLicensePage`
  ([settings_page.dart:188-196](../../lib/features/settings/settings_page.dart#L188-L196)).
  Flutter's `LicensePage` reads `LicenseRegistry`; the tool automatically
  collects each *package's* `LICENSE` file, but files copied into this app
  need registering. Add an `LicenseRegistry.addLicense` entry (or otherwise
  surface the full notice) so users of the distributed app can access the
  upstream MIT text. See Flutter's
  [`LicenseRegistry`](https://api.flutter.dev/flutter/foundation/LicenseRegistry-class.html).

The licence permits use, copy, modification, distribution, sublicensing and
sale; the condition is the retained copyright + permission notice. This note
describes the licence text, not legal advice for a particular distribution.

## Open questions / follow-ups

- **Attribution link mechanics:** The reference has no visible OSM attribution
  to copy. A non-tappable `© OpenStreetMap contributors` label with a visible
  `https://www.openstreetmap.org/copyright` URL avoids another dependency;
  making the label open a browser is better UX and needs a direct
  `url_launcher` dependency (the reference uses `^6.3.0`). Choose one before
  the map slice lands. In either case use the v8.4 attribution-layer API, not
  the deprecated widgets.
- **User-Agent contact details:** The suggested
  `Meshbase (+https://github.com/driftywinds/meshbase)` is a stable app name
  plus contact URL. The owner may prefer an email or versioned identifier;
  do not use the reference's `com.meshcore.open` string.
- **Offline downloads:** Keep out of the OSM slice. A later feature must pick a
  tile source whose terms explicitly permit offline/prefetching (self-hosted
  or contracted) and revisit cache-storage dependencies.
- **"Deep links":** The pinned reference only shows in-app navigation from a
  shared pin/coordinate tap. It has no incoming OS URL handler. Confirm
  whether #93's use of "deep links" means only this in-app flow before anybody
  creates an OS-internet deep-link ticket.
- **Reference OSM attribution gap:** Do not copy the reference's omission;
  the owner explicitly requires visible OSM attribution and the live policy
  makes it a condition of using the public tile server.

## Reproduction commands used

Run from a scratch copy of Meshbase's pubspec/lock with its path package;
never from the docs-only worktree's committed tree:

```powershell
. W:\repos\meshbase\tool\dev-env.ps1
flutter --version                       # Flutter 3.50.3 / Dart 3.14.3
flutter pub get                         # with flutter_map: ^8.4.0, latlong2: ^0.9.1
flutter pub deps --style=compact
flutter test test\map_tile_probe_test.dart   # 1 test passed (fake TileProvider)
```

The scratch copies were created under `.tooling/temp/` (ignored) and are not
part of this committed note. No Meshbase production source, dependency file,
lock file, or test was changed.
