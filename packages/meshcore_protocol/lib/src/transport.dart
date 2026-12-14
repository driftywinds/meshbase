import 'dart:typed_data';

/// The seam between the protocol and whatever carries its bytes.
///
/// A transport moves whole frames. Framing that belongs to the link — the
/// `'<'`/`'>'` marker and little-endian length prefix used by USB and TCP — is
/// stripped here, so the [MeshcoreTransport] always hands back exactly one host
/// frame per event. Bluetooth needs no prefix: the firmware puts one frame per
/// write and per notification.
///
/// Implementations live outside the package so it stays Flutter-free: the BLE
/// implementation will wrap the Android Bluetooth stack, and the fake one wraps
/// nothing at all.
abstract interface class MeshcoreTransport {
  /// Frames arriving from the radio, each already delimited.
  Stream<Uint8List> get inbound;

  /// Writes one encoded frame to the radio.
  Future<void> send(Uint8List frame);

  /// Releases the link. Safe to call twice.
  Future<void> close();

  /// Human-readable link description, for logs and the connection UI.
  String get description;
}
