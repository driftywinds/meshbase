/// Pure-Dart client for the MeshCore companion protocol.
///
/// The radio speaks a binary host protocol over Bluetooth, USB or TCP. This
/// package owns the bytes: framing, command encoding and response decoding.
/// It must never import Flutter, so it can be tested on the Dart VM and reused
/// by other front ends.
///
/// Test doubles live in `package:meshcore_protocol/testing.dart` so they never
/// ship inside the app.
library;

export 'src/bytes.dart';
export 'src/cayenne_lpp.dart';
export 'src/client.dart';
export 'src/commands.dart';
export 'src/discovery.dart';
export 'src/frame.dart';
export 'src/messages.dart';
export 'src/packets.dart';
export 'src/responses.dart';
export 'src/session.dart';
export 'src/transport.dart';
