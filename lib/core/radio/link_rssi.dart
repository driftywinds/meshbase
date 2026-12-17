import 'package:flutter/foundation.dart';

/// Why a BLE link RSSI reading is, or is not, available.
enum LinkRssiStatus {
  /// The transport returned a measurement in dBm.
  available,

  /// This transport has no way to read the phone-side link RSSI.
  unsupported,

  /// There is no live Bluetooth link to the radio.
  disconnected,

  /// The Bluetooth stack was asked and did not return a measurement.
  error,
}

/// One reading of the phone↔radio BLE link, in dBm.
///
/// RSSI is a Bluetooth link measurement made by this phone. It is not a LoRa
/// RF measurement and says nothing about a contact or a hop. Only an explicit
/// measurement from the transport is [LinkRssiStatus.available]; every other
/// outcome has no [dbm] value.
@immutable
class LinkRssiReading {
  const LinkRssiReading.available(int this.dbm)
    : status = LinkRssiStatus.available;

  const LinkRssiReading.unavailable(this.status)
    : assert(status != LinkRssiStatus.available),
      dbm = null;

  /// The measured Bluetooth RSSI in dBm, or null when unavailable.
  final int? dbm;

  final LinkRssiStatus status;

  bool get isAvailable => status == LinkRssiStatus.available;
}

/// An attached transport that can read the phone-side BLE link RSSI.
///
/// Kept beside [MeshcoreTransport] rather than in the pure protocol package:
/// RSSI is a property of the Bluetooth link, not of a MeshCore frame. A
/// transport without this capability is reported as unsupported.
abstract interface class LinkRssiSource {
  /// Reads the connected device's RSSI, or returns why it could not.
  Future<LinkRssiReading> readLinkRssi();
}
