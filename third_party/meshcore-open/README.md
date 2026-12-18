# MeshCore Open — map adaptations

Meshbase's map layout, OpenStreetMap tile configuration and dark tile filter are
adapted from [zjs81/meshcore-open](https://github.com/zjs81/meshcore-open) at
commit `89c1fb85791b48a80095213ea971cc8ff0299944`.

- Upstream license: MIT, `Copyright (c) 2025 zjs81` — see [LICENSE](LICENSE).
- Adapted source: `lib/features/map/map_page.dart` and
  `lib/features/map/map_declutter.dart` carry the upstream copyright and
  license pointer in their headers. The spatial overlap stack and chooser in
  `map_declutter.dart` are a Meshbase addition, not upstream behaviour.
- The full MIT notice is registered with Flutter's `LicenseRegistry` so it is
  visible under Settings → Licences.

OpenStreetMap data/tiles are a separate attribution obligation: the map shows
`© OpenStreetMap contributors` with the copyright URL on screen.
