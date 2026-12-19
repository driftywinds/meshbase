import 'package:latlong2/latlong.dart';

/// Formats one latitude/longitude pair for display. Five decimal degrees is
/// about one metre at the equator, and is the precision the map and the radio
/// settings already show.
String formatCoordinates(double latitude, double longitude) =>
    '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';

/// Parses latitude and longitude in decimal degrees. Returns null for
/// unparseable or non-finite input and for values outside the geographic range
/// (latitude -90..90, longitude -180..180).
///
/// The range check is the same one the Radio settings page applied when the
/// coordinates were typed into its prompt.
LatLng? parseCoordinates(String latitudeText, String longitudeText) {
  final latitude = double.tryParse(latitudeText.trim());
  final longitude = double.tryParse(longitudeText.trim());
  if (latitude == null || longitude == null) return null;
  if (!latitude.isFinite || !longitude.isFinite) return null;
  if (latitude < -90 || latitude > 90) return null;
  if (longitude < -180 || longitude > 180) return null;
  return LatLng(latitude, longitude);
}
