import 'dart:typed_data';

import 'package:meshbase/core/radio/link_rssi.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';

/// Wraps the protocol [FakeTransport] and adds the optional BLE RSSI seam.
///
/// The wrapped transport still answers every protocol frame as scripted; only
/// [readLinkRssi] is supplied by the test. Counting reads lets a test prove
/// that opening/refreshing asks the link again and that a disconnected
/// controller does not ask at all.
final class FakeRssiTransport implements MeshcoreTransport, LinkRssiSource {
  FakeRssiTransport(
    this.inner, {
    Future<LinkRssiReading> Function()? onReadLinkRssi,
  }) : onReadLinkRssi =
           onReadLinkRssi ?? (() async => const LinkRssiReading.available(-60));

  final FakeTransport inner;
  Future<LinkRssiReading> Function() onReadLinkRssi;
  int reads = 0;

  @override
  Stream<Uint8List> get inbound => inner.inbound;

  @override
  Future<void> send(Uint8List frame) => inner.send(frame);

  @override
  Future<void> close() => inner.close();

  @override
  String get description => 'fake RSSI transport over ${inner.description}';

  @override
  Future<LinkRssiReading> readLinkRssi() {
    reads++;
    return onReadLinkRssi();
  }
}
