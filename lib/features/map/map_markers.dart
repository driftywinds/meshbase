import 'package:latlong2/latlong.dart';

import '../../core/app_model.dart';
import '../../core/location/coordinates.dart';
import '../../core/strings.dart';

enum MapMarkerKind { self, chat, repeater, roomServer, sensor, unknown }

String mapMarkerKindLabel(MapMarkerKind kind) => switch (kind) {
  MapMarkerKind.self => Strings.mapSelfLabel,
  MapMarkerKind.chat => Strings.mapChatLabel,
  MapMarkerKind.repeater => Strings.mapRepeaterLabel,
  MapMarkerKind.roomServer => Strings.mapRoomServerLabel,
  MapMarkerKind.sensor => Strings.mapSensorLabel,
  MapMarkerKind.unknown => Strings.mapUnknownLabel,
};

/// One plotted marker derived from reported coordinates in [AppModel].
class MapMarker {
  const MapMarker({
    required this.id,
    required this.kind,
    required this.label,
    required this.kindLabel,
    required this.point,
    this.publicKeyHex = '',
  });

  final String id;
  final MapMarkerKind kind;
  final String label;
  final String kindLabel;
  final LatLng point;

  /// The contact's public key in hex, when the marker is a contact. The
  /// radio's self marker carries the device key. Map overlap detection uses
  /// it to find colliding hop-hash prefixes.
  final String publicKeyHex;

  bool get isSelf => kind == MapMarkerKind.self;

  String get semanticsLabel => isSelf ? kindLabel : '$label, $kindLabel';
}

/// Same plausibility rule as MeshCore Open's `isPlausibleLocation`:
/// valid latitude/longitude ranges, excluding the all-zero "no fix" value.
bool isPlausibleMapPosition(int? latE6, int? lonE6) {
  if (latE6 == null || lonE6 == null) return false;
  final lat = latE6 / 1e6;
  final lon = lonE6 / 1e6;
  const epsilon = 1e-6;
  return (lat.abs() > epsilon || lon.abs() > epsilon) &&
      lat >= -90 &&
      lat <= 90 &&
      lon >= -180 &&
      lon <= 180;
}

MapMarkerKind _kindFor(ContactType type) => switch (type) {
  ContactType.chat => MapMarkerKind.chat,
  ContactType.repeater => MapMarkerKind.repeater,
  ContactType.roomServer => MapMarkerKind.roomServer,
  ContactType.sensor => MapMarkerKind.sensor,
  ContactType.unknown => MapMarkerKind.unknown,
};

MapMarkerKind mapMarkerKindForContact(ContactType type) => _kindFor(type);

String formatMapCoordinates(LatLng point) =>
    formatCoordinates(point.latitude, point.longitude);

/// Plots contacts with a plausible advertised position, then the radio's own
/// plausible advertised position last so it draws on top.
List<MapMarker> mapMarkersFromModel(AppModel model) {
  final markers = <MapMarker>[];
  for (final contact in model.contacts) {
    if (!isPlausibleMapPosition(contact.latE6, contact.lonE6)) continue;
    markers.add(
      MapMarker(
        id: contact.id,
        kind: _kindFor(contact.type),
        label: contact.displayName,
        kindLabel: contact.typeLabel,
        point: LatLng(contact.latE6! / 1e6, contact.lonE6! / 1e6),
        publicKeyHex: contact.publicKeyHex,
      ),
    );
  }
  final device = model.device;
  if (device != null && isPlausibleMapPosition(device.latE6, device.lonE6)) {
    final name = device.nodeName.trim().isEmpty
        ? device.name.trim()
        : device.nodeName.trim();
    markers.add(
      MapMarker(
        id: 'self',
        kind: MapMarkerKind.self,
        label: name,
        kindLabel: Strings.mapSelfLabel,
        point: LatLng(device.latE6 / 1e6, device.lonE6 / 1e6),
        publicKeyHex: device.publicKeyHex,
      ),
    );
  }
  return markers;
}

/// Applies the local map's contact filters to already plotted markers.
///
/// The self marker is always kept. Contacts are retained when their type is
/// enabled; a non-zero [maxAgeHours] keeps only contacts whose `lastAdvert`
/// age is at most that many whole hours (`0` means all-time). Contacts with
/// no reported `lastAdvert` are hidden while a time limit is active. This
/// follows MeshCore Open's `mapTimeFilterHours` check
/// (`lib/screens/map_screen.dart` at 89c1fb8) against Meshbase's nullable
/// `lastAdvert`.
List<MapMarker> filterMapMarkers(
  AppModel model,
  Iterable<MapMarker> markers, {
  required Set<MapMarkerKind> visibleKinds,
  int maxAgeHours = 0,
  bool keyPrefixEnabled = false,
  String keyPrefix = '',
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  final prefix = keyPrefix.trim().toLowerCase();
  final prefixActive =
      keyPrefixEnabled &&
      prefix.length >= 2 &&
      prefix.length <= 64 &&
      RegExp(r'^[0-9a-f]+$').hasMatch(prefix);
  return <MapMarker>[
    for (final marker in markers)
      if (marker.isSelf ||
          (visibleKinds.contains(marker.kind) &&
              (maxAgeHours <= 0 ||
                  _isWithinAge(
                    model.contactById(marker.id)?.lastAdvert,
                    current,
                    maxAgeHours,
                  )) &&
              (!prefixActive ||
                  (model
                          .contactById(marker.id)
                          ?.publicKeyHex
                          .toLowerCase()
                          .startsWith(prefix) ??
                      false))))
        marker,
  ];
}

bool _isWithinAge(DateTime? lastAdvert, DateTime now, int maxAgeHours) {
  if (lastAdvert == null) return false;
  return now.difference(lastAdvert).inHours <= maxAgeHours;
}
