import 'dart:typed_data';

/// Advert/protocol node types carried in the low nibble of a `DISCOVER_RESP`.
///
/// Source: `src/helpers/AdvertDataHelpers.h:7-11` in
/// `meshcore-dev/MeshCore` at tag `companion-v1.19.0`:
/// `ADV_TYPE_CHAT 1`, `ADV_TYPE_REPEATER 2`, `ADV_TYPE_ROOM 3`,
/// `ADV_TYPE_SENSOR 4`.
abstract final class AdvertType {
  static const int none = 0;
  static const int chat = 1;
  static const int repeater = 2;
  static const int room = 3;
  static const int sensor = 4;
}

/// `DISCOVER_REQ` flags: subtype 8 in the upper nibble, `prefix_only` in bit 0.
///
/// Source: `docs/payloads.md` "DISCOVER_REQ (sub_type)" and the firmware
/// handlers (`examples/simple_repeater/MyMesh.cpp:921-925` and
/// `examples/simple_sensor/SensorMesh.cpp:808-812`). Our request leaves
/// `prefix_only` clear, so responders send their full 32-byte public key.
const int discoveryRequestFlags = 0x80;

/// `DISCOVER_RESP` flags: subtype 9 in the upper nibble, node type in the low
/// four bits (`docs/payloads.md` "DISCOVER_RESP (sub_type)";
/// `examples/simple_repeater/MyMesh.cpp:944`).
const int discoveryResponseFlags = 0x90;

/// `type_filter` bit for each [AdvertType]. The firmware tests
/// `(filter & (1 << ADV_TYPE_...)) != 0` in
/// `examples/simple_repeater/MyMesh.cpp:941` and
/// `examples/simple_sensor/SensorMesh.cpp:824`.
const int discoveryRepeaterBit = 1 << AdvertType.repeater;

const int discoveryRoomBit = 1 << AdvertType.room;

const int discoverySensorBit = 1 << AdvertType.sensor;

/// The ticket's `type mask 0x1C`: repeaters, room servers and sensors.
///
/// At the pinned firmware only the repeater and sensor examples implement
/// `onControlDataRecv` for discovery requests; the room-server example has no
/// handler, so it never answers this bit. The mask still asks for all three
/// kinds because the payload specification defines them
/// (`docs/payloads.md`).
const int discoveryTypeFilter =
    discoveryRepeaterBit | discoveryRoomBit | discoverySensorBit;

/// The `DISCOVER_REQ` control payload: 10 bytes.
///
/// Layout (`docs/payloads.md` "DISCOVER_REQ (sub_type)" and the parser at
/// `examples/simple_repeater/MyMesh.cpp:924-938`):
///
/// | offset | bytes | field |
/// | --- | --- | --- |
/// | 0 | 1 | flags: `0x80` (subtype 8, `prefix_only` clear) |
/// | 1 | 1 | `type_filter`, default `0x1C` |
/// | 2 | 4 | random `tag`, little-endian uint32 |
/// | 6 | 4 | `since`, little-endian uint32 (0: no timestamp filter) |
///
/// The firmware treats `since` as optional when only 6 bytes are present; this
/// builder always sends the full 10-byte request. Nothing in the request is
/// encrypted: it is sent as the payload of `CMD_SEND_CONTROL_DATA`, which the
/// companion sends zero-hop (`examples/companion_radio/MyMesh.cpp:2006-2013`,
/// `src/Mesh.cpp:70-76`).
Uint8List buildDiscoveryRequest({
  required int tag,
  int typeFilter = discoveryTypeFilter,
  int since = 0,
}) {
  _requireUint32(tag, 'tag');
  _requireUint32(since, 'since');
  if (typeFilter < 0 || typeFilter > 0xFF) {
    throw ArgumentError.value(
      typeFilter,
      'typeFilter',
      'does not fit in a byte',
    );
  }
  return Uint8List.fromList(<int>[
    discoveryRequestFlags,
    typeFilter,
    tag & 0xFF,
    (tag >> 8) & 0xFF,
    (tag >> 16) & 0xFF,
    (tag >> 24) & 0xFF,
    since & 0xFF,
    (since >> 8) & 0xFF,
    (since >> 16) & 0xFF,
    (since >> 24) & 0xFF,
  ]);
}

/// A parsed `DISCOVER_RESP` control payload.
///
/// Layout (`docs/payloads.md` "DISCOVER_RESP (sub_type)";
/// `examples/simple_repeater/MyMesh.cpp:940-953` and
/// `examples/simple_sensor/SensorMesh.cpp:825-840`):
///
/// | offset | bytes | field |
/// | --- | --- | --- |
/// | 0 | 1 | `0x90 \| nodeType` (low nibble is an [AdvertType]) |
/// | 1 | 1 | signed `snr * 4`: the SNR at which the responder heard the request |
/// | 2 | 4 | the request `tag`, little-endian uint32, reflected back |
/// | 6 | 8 or 32 | responder public key prefix or full public key |
///
/// The full 32-byte key is sent when the request's `prefix_only` flag is clear
/// (`simple_repeater/MyMesh.cpp:946,951`), which is how Meshbase asks.
/// The reply arrives in `PUSH_CODE_CONTROL_DATA`, whose own SNR/RSSI/path
/// header is the radio's reception of the reply (`companion_radio/MyMesh.cpp:
/// 797-817`), not part of this payload.
final class DiscoveryReply {
  const DiscoveryReply({
    required this.nodeType,
    required this.remoteSnr,
    required this.tag,
    required this.pubkey,
  });

  /// Low nibble of the response flags, an [AdvertType].
  final int nodeType;

  /// The SNR at which the responder heard the request, in dB. The firmware
  /// stores `packet->_snr` (SNR × 4) in byte 1
  /// (`examples/simple_repeater/MyMesh.cpp:945`).
  final double remoteSnr;

  /// The request tag echoed by the responder (bytes 2–5, little-endian).
  final int tag;

  /// The responder's public key: 32 bytes, or the first 8 when the responder
  /// honoured `prefix_only`.
  final Uint8List pubkey;

  bool get hasFullKey => pubkey.length == 32;

  bool get isPrefixOnly => pubkey.length == 8;
}

/// Parses a `DISCOVER_RESP` control payload, throwing [FormatException] when
/// [data] is not one or does not have one of the two specified key lengths
/// (14 bytes with an 8-byte prefix, 38 bytes with the full 32-byte key).
///
/// Also throws for a node type above [AdvertType.sensor] and for an all-zero
/// public key.
DiscoveryReply parseDiscoveryReplyData(List<int> data) {
  if (data.isEmpty || (data[0] & 0xF0) != discoveryResponseFlags) {
    throw FormatException(
      'not a DISCOVER_RESP: flags byte is '
      '${data.isEmpty ? 'missing' : '0x${data[0].toRadixString(16)}'}',
    );
  }
  if (data.length != 14 && data.length != 38) {
    throw FormatException(
      'DISCOVER_RESP is ${data.length} bytes; needs 14 (8-byte prefix) '
      'or 38 (32-byte key)',
    );
  }
  final rawSnr = data[1];
  final snr = (rawSnr >= 128 ? rawSnr - 256 : rawSnr) / 4.0;
  // `ADV_TYPE_NONE..ADV_TYPE_SENSOR` are the whole known range
  // (`src/helpers/AdvertDataHelpers.h:7-12`: `//FUTURE: 5..15`). The firmware
  // ors a known type into the low nibble
  // (`examples/simple_repeater/MyMesh.cpp:944`), so anything else is a
  // foreign control subtype (or corrupt), not a node.
  final nodeType = data[0] & 0x0F;
  if (nodeType > AdvertType.sensor) {
    throw FormatException(
      'DISCOVER_RESP node type $nodeType is outside '
      '${AdvertType.none}..${AdvertType.sensor}',
    );
  }
  // A key never sent by a MeshCore identity: the firmware fills the key from
  // `self_id.pub_key` (`examples/simple_repeater/MyMesh.cpp:947`), never zero.
  var allZeroKey = true;
  for (var i = 6; i < data.length; i++) {
    if (data[i] != 0) {
      allZeroKey = false;
      break;
    }
  }
  if (allZeroKey) {
    throw const FormatException('DISCOVER_RESP has an all-zero public key');
  }
  final tag = data[2] | (data[3] << 8) | (data[4] << 16) | (data[5] << 24);
  return DiscoveryReply(
    nodeType: nodeType,
    remoteSnr: snr,
    tag: tag,
    pubkey: Uint8List.fromList(data.sublist(6)),
  );
}

/// [parseDiscoveryReplyData] without throwing: null when [data] is not a
/// well-formed `DISCOVER_RESP` (for example a different control subtype, a
/// truncated reply, or another node's control payload).
DiscoveryReply? tryParseDiscoveryReplyData(List<int> data) {
  try {
    return parseDiscoveryReplyData(data);
  } on FormatException {
    return null;
  }
}

void _requireUint32(int value, String name) {
  if (value < 0 || value > 0xFFFFFFFF) {
    throw ArgumentError.value(value, name, 'must fit a uint32');
  }
}
