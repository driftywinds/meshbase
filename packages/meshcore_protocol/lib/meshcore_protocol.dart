/// Pure-Dart client for the MeshCore companion protocol.
///
/// The radio speaks a binary host protocol over Bluetooth, USB or TCP. This
/// package owns the bytes: framing, command encoding and response decoding.
/// It must never import Flutter, so it can be tested on the Dart VM and reused
/// by other front ends.
library;

export 'src/frame.dart';
