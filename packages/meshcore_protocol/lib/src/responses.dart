import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'bytes.dart';
import 'frame.dart';
import 'packets.dart';

/// A contact as the firmware reports it (`RESP_CODE_CONTACT`, 148 bytes).
///
/// Layout: `examples/companion_radio/MyMesh.cpp:171-192` at companion-v1.19.0
/// (`RESP_CODE_CONTACT` = 0x03; `writeContactRespFrame`): type byte, pubkey
/// 32, type 1, flags 1, out_path_len 1, out_path 64, name 32, last advert u32,
/// latE6 i32, lonE6 i32, lastmod u32 = 148 bytes total. Flags from
/// `src/helpers/ContactInfo.h:29-33`: bit 0 favourite, bit 1 telemetry base,
/// bit 2 telemetry location, bit 3 telemetry environment, bit 4 remote CLI.
final class Contact {
  const Contact({
    required this.pubkey,
    required this.type,
    required this.flags,
    required this.outPathLen,
    required this.outPath,
    required this.name,
    required this.lastAdvertTimestamp,
    required this.latE6,
    required this.lonE6,
    required this.lastmod,
  });

  final Uint8List pubkey;

  /// 1 chat, 2 repeater, 3 room server, 4 sensor.
  final int type;
  final int flags;

  /// Encoded path metadata; 0xFF means unknown (flood).
  final int outPathLen;

  /// 64 raw path bytes; meaningful length follows from [outPathLen].
  final Uint8List outPath;
  final String name;

  /// The sender's clock at its last advert, unix seconds.
  final int lastAdvertTimestamp;

  /// Millionths of a degree.
  final int latE6;
  final int lonE6;

  /// The radio's clock, used for incremental sync.
  final int lastmod;

  bool get favourite => flags & 0x01 != 0;
  bool get telemetryBaseAllowed => flags & 0x02 != 0;
  bool get telemetryLocationAllowed => flags & 0x04 != 0;
  bool get telemetryEnvironmentAllowed => flags & 0x08 != 0;
  bool get remoteCliAllowed => flags & 0x10 != 0;
  bool get pathUnknown => outPathLen == 0xFF;

  /// The first six bytes — what a direct message is addressed by.
  Uint8List get prefix => Uint8List.sublistView(pubkey, 0, 6);
}

Contact parseContact(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 148) {
    throw FormatException(
      'contact frame is ${d.length} bytes; the firmware writes 148',
    );
  }
  return Contact(
    pubkey: d.bytes(1, 32),
    type: d.u8(33),
    flags: d.u8(34),
    outPathLen: d.u8(35),
    outPath: d.bytes(36, 64),
    name: d.paddedUtf8(100, 32),
    lastAdvertTimestamp: d.u32(132),
    latE6: d.i32(136),
    lonE6: d.i32(140),
    lastmod: d.u32(144),
  );
}

/// What the radio says about itself, from `RESP_CODE_SELF_INFO` (0x05).
///
/// Layout: `examples/companion_radio/MyMesh.cpp:1073-1106` at companion-v1.19.0
/// (`RESP_CODE_SELF_INFO` = 0x05): type, advertType, tx_power_dbm,
/// max_tx_power, pubkey 32, latE6 i32, lonE6 i32, multi_acks, advert_loc_policy,
/// telemetry_mode (env<<4 | loc<<2 | base), manual_add_contacts, freq kHz u32,
/// bw Hz u32, sf, cr, node name. Sent in answer to
/// `CMD_APP_START`.
final class SelfInfo {
  const SelfInfo({
    required this.advertType,
    required this.txPowerDbm,
    required this.maxTxPowerDbm,
    required this.pubkey,
    required this.latE6,
    required this.lonE6,
    required this.multiAcks,
    required this.advertLocationPolicy,
    required this.telemetryMode,
    required this.manualAddContacts,
    required this.freqKhz,
    required this.bandwidthHz,
    required this.spreadingFactor,
    required this.codingRate,
    required this.nodeName,
  });

  final int advertType;
  final int txPowerDbm;
  final int maxTxPowerDbm;
  final Uint8List pubkey;
  final int latE6;
  final int lonE6;
  final int multiAcks;
  final int advertLocationPolicy;

  /// Packed: bits 0–1 base, 2–3 location, 4–5 environment.
  final int telemetryMode;
  final int manualAddContacts;

  /// Wire values: frequency in kHz, bandwidth in Hz.
  final int freqKhz;
  final int bandwidthHz;
  final int spreadingFactor;
  final int codingRate;
  final String nodeName;

  String get publicKeyHex =>
      pubkey.map((int b) => b.toRadixString(16).padLeft(2, '0')).join();

  String get publicKeyPrefix => publicKeyHex.substring(
    0,
    publicKeyHex.length < 12 ? publicKeyHex.length : 12,
  );
}

SelfInfo parseSelfInfo(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 58) {
    throw FormatException(
      'SELF_INFO is ${d.length} bytes; the layout needs at least 58',
    );
  }
  return SelfInfo(
    advertType: d.u8(1),
    txPowerDbm: d.i8(2),
    maxTxPowerDbm: d.u8(3),
    pubkey: d.bytes(4, 32),
    latE6: d.i32(36),
    lonE6: d.i32(40),
    multiAcks: d.u8(44),
    advertLocationPolicy: d.u8(45),
    telemetryMode: d.u8(46),
    manualAddContacts: d.u8(47),
    freqKhz: d.u32(48),
    bandwidthHz: d.u32(52),
    spreadingFactor: d.u8(56),
    codingRate: d.u8(57),
    nodeName: d.utf8(58),
  );
}

/// The radio's answer to a send: `RESP_CODE_SENT` (0x06).
///
/// Layout: `MyMesh.cpp:1156-1160`. The timeout is the radio's suggestion in
/// milliseconds; the app must not invent its own.
final class SentInfo {
  const SentInfo({
    required this.flood,
    required this.expectedAck,
    required this.estimatedTimeoutMs,
  });

  final bool flood;

  /// The expected ACK for a plain text message; a tag for request commands;
  /// the first four pubkey bytes for a login.
  final int expectedAck;
  final int estimatedTimeoutMs;
}

SentInfo parseSentInfo(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 10) {
    throw FormatException('SENT is ${d.length} bytes; the layout needs 10');
  }
  return SentInfo(
    flood: d.u8(1) == 1,
    expectedAck: d.u32(2),
    estimatedTimeoutMs: d.u32(6),
  );
}

/// A channel slot, from `RESP_CODE_CHANNEL_INFO` (0x12).
///
/// Layout: `examples/companion_radio/MyMesh.cpp:1743-1757` at
/// companion-v1.19.0 (`CMD_GET_CHANNEL`): type, channel idx (1), name as a
/// 32-byte C string (2-33), 16-byte PSK (34-49). The name is copied with
/// `strcpy`; bytes after the first NUL are not guaranteed to be zero.
final class ChannelInfo {
  const ChannelInfo({
    required this.index,
    required this.name,
    required this.secret,
  });

  final int index;
  final String name;
  final Uint8List secret;

  /// The one-byte on-air channel hash: `SHA256(secret)[0]`
  /// (`src/helpers/BaseChatMesh.cpp:937,958-960` computes it into `channel.hash`).
  int get hash => sha256.convert(secret).bytes.first;
}

ChannelInfo parseChannelInfo(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 50) {
    throw FormatException(
      'CHANNEL_INFO is ${d.length} bytes; the layout needs 50',
    );
  }
  return ChannelInfo(
    index: d.u8(1),
    name: d.paddedUtf8(2, 32),
    secret: d.bytes(34, 16),
  );
}

/// `PACKET_CURRENT_TIME` (0x09): unix seconds.
int parseCurrentTime(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 5) {
    throw FormatException('CURRENT_TIME is ${d.length} bytes; needs 5');
  }
  return d.u32(1);
}

/// The error code in a `PACKET_ERROR` (0x01) frame, if present.
int? parseErrorCode(Frame frame) {
  final d = DocBytes(frame);
  return d.length >= 2 ? d.u8(1) : null;
}

/// A delivery confirmation push: `PUSH_CODE_SEND_CONFIRMED` (0x82).
///
/// Layout: `MyMesh.cpp:404-425` — ack u32, trip time ms u32.
final class SendConfirmed {
  const SendConfirmed({required this.ack, required this.tripTimeMs});

  final int ack;
  final int tripTimeMs;
}

SendConfirmed parseSendConfirmed(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 9) {
    throw FormatException('SEND_CONFIRMED is ${d.length} bytes; needs 9');
  }
  return SendConfirmed(ack: d.u32(1), tripTimeMs: d.u32(5));
}

/// `PACKET_OK` carries an optional u32 value; most responders ignore it.
bool isOk(Frame frame) => frame.type == PacketCode.ok;

bool isError(Frame frame) => frame.type == PacketCode.error;

/// Decodes the encoded path-length byte into the number of path bytes that
/// follow it: low six bits count, high two bits hash size minus one.
/// Source: `src/Packet.cpp` `isValidPathLen` / `writePath`.
int encodedPathByteLength(int encoded) {
  final count = encoded & 0x3F;
  final size = (encoded >> 6) + 1;
  if (size == 4) {
    throw FormatException('reserved path hash size in $encoded');
  }
  final length = count * size;
  if (length > 64) {
    throw FormatException('path of $count x $size bytes exceeds 64');
  }
  return length;
}

// ------------------------------------------------------------------- stats

/// Radio statistics from `RESP_CODE_STATS` (0x18).
///
/// Source: `examples/companion_radio/MyMesh.cpp:1905-1955` at
/// companion-v1.19.0 (`RESP_CODE_STATS` = 0x18): type, stats type, then
/// either core (battery mV u16, uptime u32, err_flags u16, queue_len u8) at
/// 1907-1918, radio link (noise floor i16, last RSSI i8, last SNR*4 i8, tx
/// air s u32, rx air s u32) at 1919-1933, or packet counters (seven u32:
/// recv, sent, sent flood, sent direct, recv flood, recv direct, recv
/// errors) at 1934-1952.
sealed class RadioStats {
  const RadioStats();
}

final class CoreStats extends RadioStats {
  const CoreStats({
    required this.batteryMv,
    required this.uptimeSeconds,
    required this.errFlags,
    required this.outboundQueueLength,
  });

  final int batteryMv;
  final int uptimeSeconds;
  final int errFlags;
  final int outboundQueueLength;
}

final class LinkStats extends RadioStats {
  const LinkStats({
    required this.noiseFloor,
    required this.lastRssi,
    required this.lastSnr,
    required this.txAirSeconds,
    required this.rxAirSeconds,
  });

  /// dBm.
  final int noiseFloor;

  /// dBm.
  final int lastRssi;

  /// dB; the wire carries SNR × 4.
  final double lastSnr;
  final int txAirSeconds;
  final int rxAirSeconds;
}

final class PacketStats extends RadioStats {
  const PacketStats({
    required this.recv,
    required this.sent,
    required this.sentFlood,
    required this.sentDirect,
    required this.recvFlood,
    required this.recvDirect,
    required this.recvErrors,
  });

  final int recv;
  final int sent;
  final int sentFlood;
  final int sentDirect;
  final int recvFlood;
  final int recvDirect;
  final int recvErrors;
}

RadioStats parseStats(Frame frame) {
  final d = DocBytes(frame);
  final type = d.u8(1);
  switch (type) {
    case 0:
      if (d.length < 11) {
        throw FormatException('core stats is ${d.length} bytes; needs 11');
      }
      return CoreStats(
        batteryMv: d.u16(2),
        uptimeSeconds: d.u32(4),
        errFlags: d.u16(8),
        outboundQueueLength: d.u8(10),
      );
    case 1:
      if (d.length < 14) {
        throw FormatException('link stats is ${d.length} bytes; needs 14');
      }
      return LinkStats(
        noiseFloor: d.i16(2),
        lastRssi: d.i8(4),
        lastSnr: d.i8(5) / 4.0,
        txAirSeconds: d.u32(6),
        rxAirSeconds: d.u32(10),
      );
    case 2:
      if (d.length < 30) {
        throw FormatException('packet stats is ${d.length} bytes; needs 30');
      }
      return PacketStats(
        recv: d.u32(2),
        sent: d.u32(6),
        sentFlood: d.u32(10),
        sentDirect: d.u32(14),
        recvFlood: d.u32(18),
        recvDirect: d.u32(22),
        recvErrors: d.u32(26),
      );
    default:
      throw FormatException('unknown stats type $type');
  }
}

// ------------------------------------------------------------ simple values

/// `RESP_CODE_CUSTOM_VARS` (0x15): comma-separated `name:value` pairs.
Map<String, String> parseCustomVars(Frame frame) {
  final text = utf8Decode(frame.payload);
  final values = <String, String>{};
  if (text.isEmpty) return values;
  for (final pair in text.split(',')) {
    final colon = pair.indexOf(':');
    if (colon <= 0) continue;
    values[pair.substring(0, colon)] = pair.substring(colon + 1);
  }
  return values;
}

/// `RESP_CODE_AUTOADD_CONFIG` (0x19): config mask and max hops.
final class AutoAddConfig {
  const AutoAddConfig({required this.configMask, required this.maxHops});

  final int configMask;
  final int maxHops;
}

AutoAddConfig parseAutoAddConfig(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 3) {
    throw FormatException('AUTOADD_CONFIG is ${d.length} bytes; needs 3');
  }
  return AutoAddConfig(configMask: d.u8(1), maxHops: d.u8(2));
}

/// One allowed repeat-frequency window, in kHz (equal lower/upper = a spot).
final class RepeatFrequencyRange {
  const RepeatFrequencyRange({required this.lowerKhz, required this.upperKhz});

  final int lowerKhz;
  final int upperKhz;
}

/// `RESP_ALLOWED_REPEAT_FREQ` (0x1A): pairs of u32 kHz bounds.
List<RepeatFrequencyRange> parseAllowedRepeatFreq(Frame frame) {
  final d = DocBytes(frame);
  final ranges = <RepeatFrequencyRange>[];
  final body = d.length - 1;
  if (body % 8 != 0) {
    throw FormatException(
      'ALLOWED_REPEAT_FREQ is $body bytes; expected pairs of 4-byte bounds',
    );
  }
  for (var offset = 1; offset < d.length; offset += 8) {
    ranges.add(
      RepeatFrequencyRange(
        lowerKhz: d.u32(offset),
        upperKhz: d.u32(offset + 4),
      ),
    );
  }
  return ranges;
}

/// `RESP_CODE_DEFAULT_FLOOD_SCOPE` (0x1C). Empty fields mean "no scope".
final class FloodScope {
  const FloodScope({this.name, this.key});

  final String? name;
  final Uint8List? key;
}

FloodScope parseDefaultFloodScope(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 48) return const FloodScope();
  final name = d.paddedUtf8(1, 31);
  if (name.isEmpty) return const FloodScope();
  return FloodScope(name: name, key: d.bytes(32, 16));
}

/// `RESP_CODE_ADVERT_PATH` (0x16): timestamp, encoded path length, path bytes.
///
/// Layout: `examples/companion_radio/MyMesh.cpp:1895-1901` at
/// companion-v1.19.0 (`CMD_GET_ADVERT_PATH` handler): type byte,
/// `recv_timestamp` u32 (1-4), `path_len` (5), then the path bytes written
/// by `mesh::Packet::writePath` (6..). `recv_timestamp` is the radio's RTC.
final class AdvertPath {
  const AdvertPath({
    required this.receivedAt,
    required this.pathLength,
    required this.path,
  });

  /// The radio's clock when the advert was received.
  final int receivedAt;

  /// Encoded path length byte.
  final int pathLength;

  /// Path bytes (hashes), length derived from [pathLength].
  final Uint8List path;
}

AdvertPath parseAdvertPath(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 6) {
    throw FormatException('ADVERT_PATH is ${d.length} bytes; needs 6');
  }
  final pathLength = d.u8(5);
  final count = encodedPathByteLength(pathLength);
  return AdvertPath(
    receivedAt: d.u32(1),
    pathLength: pathLength,
    path: d.bytes(6, count),
  );
}

/// `RESP_CODE_TUNING_PARAMS` (0x17): milli-units (value × 1000).
final class TuningParams {
  const TuningParams({
    required this.rxDelayMilli,
    required this.airtimeFactorMilli,
  });

  final int rxDelayMilli;
  final int airtimeFactorMilli;
}

TuningParams parseTuningParams(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 9) {
    throw FormatException('TUNING_PARAMS is ${d.length} bytes; needs 9');
  }
  return TuningParams(rxDelayMilli: d.u32(1), airtimeFactorMilli: d.u32(5));
}

/// `RESP_CODE_SIGN_START` (0x13): the maximum data the session accepts.
///
/// Layout: `examples/companion_radio/MyMesh.cpp:1772-1777` at
/// companion-v1.19.0 (`CMD_SIGN_START`): type, reserved 0 (1), then
/// `MAX_SIGN_DATA_LEN` u32 (2-5). `MAX_SIGN_DATA_LEN` is 8 KiB
/// (`MyMesh.cpp:142`).
int parseSignStart(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 6) {
    throw FormatException('SIGN_START is ${d.length} bytes; needs 6');
  }
  return d.u32(2);
}

/// `RESP_CODE_SIGNATURE` (0x14): 64-byte Ed25519 signature.
Uint8List parseSignature(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 65) {
    throw FormatException('SIGNATURE is ${d.length} bytes; needs 65');
  }
  return d.bytes(1, 64);
}

/// `RESP_CODE_PRIVATE_KEY` (0x0E): 64-byte private key, no public key.
Uint8List parsePrivateKey(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 65) {
    throw FormatException('PRIVATE_KEY is ${d.length} bytes; needs 65');
  }
  return d.bytes(1, 64);
}

/// `RESP_CODE_EXPORT_CONTACT` (0x0B): raw MESH packet bytes.
Uint8List parseExportContact(Frame frame) => Uint8List.fromList(frame.payload);

/// `RESP_CODE_CLI_REPLY` (0x1D): reply text, UTF-8.
String parseCliReply(Frame frame) => utf8Decode(frame.payload);

// -------------------------------------------------------------- push frames

/// `PUSH_CODE_LOGIN_SUCCESS` (0x85). Legacy rooms send 8 bytes; current rooms
/// send 14 with permissions and firmware level.
///
/// Layout: `examples/companion_radio/MyMesh.cpp:686-703` at
/// companion-v1.19.0 (`onContactResponse`): type, is_admin (1), pubkey
/// prefix 6 (2-7). Legacy `OK` path (686-690) stops at 8 bytes. Current
/// `RESP_SERVER_LOGIN_OK` path (691-703) adds server timestamp u32 (8-11),
/// ACL permissions byte (12) and firmware level byte (13).
final class LoginSuccess {
  const LoginSuccess({
    required this.pubkeyPrefix,
    required this.isAdmin,
    required this.legacy,
    this.serverTimestamp,
    this.aclPermissions,
    this.firmwareLevel,
  });

  final Uint8List pubkeyPrefix;
  final bool isAdmin;
  final bool legacy;
  final int? serverTimestamp;
  final int? aclPermissions;
  final int? firmwareLevel;

  /// Bits 1–2 of the ACL permissions byte: room and CLI access.
  bool get roomAccess => (aclPermissions ?? 0) & 0x02 != 0;
  bool get cliAccess => (aclPermissions ?? 0) & 0x04 != 0;
}

LoginSuccess parseLoginSuccess(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 8) {
    throw FormatException('LOGIN_SUCCESS is ${d.length} bytes; needs 8');
  }
  final legacy = d.length < 14;
  return LoginSuccess(
    pubkeyPrefix: d.bytes(2, 6),
    isAdmin: d.u8(1) != 0,
    legacy: legacy,
    serverTimestamp: legacy ? null : d.u32(8),
    aclPermissions: legacy ? null : d.u8(12),
    firmwareLevel: legacy ? null : d.u8(13),
  );
}

/// `PUSH_CODE_LOGIN_FAIL` (0x86): the failed contact's pubkey prefix.
final class LoginFail {
  const LoginFail({required this.pubkeyPrefix});

  final Uint8List pubkeyPrefix;
}

LoginFail parseLoginFail(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 8) {
    throw FormatException('LOGIN_FAIL is ${d.length} bytes; needs 8');
  }
  return LoginFail(pubkeyPrefix: d.bytes(2, 6));
}

/// `PUSH_CODE_STATUS_RESPONSE` (0x87): prefix + status payload.
final class StatusResponse {
  const StatusResponse({required this.pubkeyPrefix, required this.data});

  final Uint8List pubkeyPrefix;
  final Uint8List data;
}

StatusResponse parseStatusResponse(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 8) {
    throw FormatException('STATUS_RESPONSE is ${d.length} bytes; needs 8');
  }
  return StatusResponse(
    pubkeyPrefix: d.bytes(2, 6),
    data: d.bytes(8, d.length - 8),
  );
}

/// `PUSH_CODE_TELEMETRY_RESPONSE` (0x8B): prefix + CayenneLPP bytes.
final class TelemetryResponse {
  const TelemetryResponse({required this.pubkeyPrefix, required this.data});

  final Uint8List pubkeyPrefix;
  final Uint8List data;
}

TelemetryResponse parseTelemetryResponse(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 8) {
    throw FormatException('TELEMETRY_RESPONSE is ${d.length} bytes; needs 8');
  }
  return TelemetryResponse(
    pubkeyPrefix: d.bytes(2, 6),
    data: d.bytes(8, d.length - 8),
  );
}

/// `PUSH_CODE_BINARY_RESPONSE` (0x8C): a tag and the response bytes.
///
/// For an unsolicited response the tag is the first four bytes of the raw
/// response, so the same layout parses both forms.
final class BinaryResponse {
  const BinaryResponse({required this.tag, required this.data});

  final int tag;
  final Uint8List data;
}

BinaryResponse parseBinaryResponse(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 6) {
    throw FormatException('BINARY_RESPONSE is ${d.length} bytes; needs 6');
  }
  return BinaryResponse(tag: d.u32(2), data: d.bytes(6, d.length - 6));
}

/// `PUSH_CODE_TRACE_DATA` (0x89): path hashes, per-hop SNRs and the final SNR.
///
/// Layout: `examples/companion_radio/MyMesh.cpp:842-863` at
/// companion-v1.19.0 (`onTraceRecv`): type, reserved (1), path_len (2),
/// flags (3), tag u32 (4-7), auth_code u32 (8-11), path hash bytes
/// `path_len` (12..), per-hop SNRs `path_len >> (flags & 3)` bytes (each
/// SNR x 4), final SNR byte (x 4). `flags & 3` is a bit shift on the
/// forwarded trace flags (`MyMesh.cpp:844-862`), not the packed
/// `Packet::path_len` encoding.
final class TraceData {
  const TraceData({
    required this.pathLength,
    required this.flags,
    required this.tag,
    required this.authCode,
    required this.pathHashes,
    required this.hopSnrs,
    required this.snrToNode,
  });

  /// Raw count of path hash bytes.
  final int pathLength;
  final int flags;
  final int tag;
  final int authCode;
  final Uint8List pathHashes;

  /// SNR per hop in dB (the wire carries ×4).
  final List<double> hopSnrs;

  /// SNR of the final leg to this node, dB.
  final double snrToNode;

  int get hashSize => 1 << (flags & 0x03);
  int get hopCount => pathLength >> (flags & 0x03);
}

TraceData parseTraceData(Frame frame) {
  final d = DocBytes(frame);
  // The firmware forwards the trace flags as sent by the originator
  // (`src/Mesh.cpp:49-57`) and shifts path_len by `flags & 0x03`
  // (`examples/companion_radio/MyMesh.cpp:844-862`). All four shift values
  // are accepted; value 2 is only reserved in `Packet::isValidPathLen`'s
  // packed path byte (`src/Packet.cpp:13-17`).
  final pathLength = d.u8(2);
  final flags = d.u8(3);
  final snrCount = pathLength >> (flags & 0x03);
  final expected = 12 + pathLength + snrCount + 1;
  // `onTraceRecv` drops layouts over `sizeof(out_frame)` = MAX_FRAME_SIZE + 1
  // = 177 bytes including the type byte, so the longest payload the firmware
  // can emit is 176 bytes (`MyMesh.cpp:845-848`, `MyMesh.h:244`,
  // `src/helpers/BaseSerialInterface.h:5`). A longer declaration is not an
  // emitted trace.
  if (expected > maxFrameSize) {
    throw FormatException(
      'TRACE_DATA path of $pathLength bytes needs $expected bytes; '
      'more than the $maxFrameSize byte payload the firmware can emit',
    );
  }
  // Shorter than the 13-byte header (type + reserved + path_len + flags +
  // tag + auth) or than the firmware's layout: 12 header bytes, `path_len`
  // hashes, `path_len >> (flags & 3)` per-hop SNRs and the final SNR byte
  // (`MyMesh.cpp:849-866`).
  if (d.length < expected) {
    throw FormatException(
      'TRACE_DATA is ${d.length} bytes; layout needs $expected',
    );
  }
  final hopSnrs = <double>[
    for (var i = 0; i < snrCount; i++) d.i8(12 + pathLength + i) / 4.0,
  ];
  return TraceData(
    pathLength: pathLength,
    flags: flags,
    tag: d.u32(4),
    authCode: d.u32(8),
    pathHashes: d.bytes(12, pathLength),
    hopSnrs: hopSnrs,
    snrToNode: d.i8(expected - 1) / 4.0,
  );
}

/// `PUSH_CODE_PATH_DISCOVERY_RESPONSE` (0x8D): out and in paths.
///
/// Layout: `examples/companion_radio/MyMesh.cpp:774-788` at
/// companion-v1.19.0 (`onContactPathRecv`): type, reserved (1), pubkey
/// prefix 6 (2-7), out path length (8), out path bytes written by
/// `mesh::Packet::writePath`, in path length, in path bytes.
final class PathDiscoveryResponse {
  const PathDiscoveryResponse({
    required this.pubkeyPrefix,
    required this.outPathLength,
    required this.outPath,
    required this.inPathLength,
    required this.inPath,
  });

  final Uint8List pubkeyPrefix;
  final int outPathLength;
  final Uint8List outPath;
  final int inPathLength;
  final Uint8List inPath;
}

PathDiscoveryResponse parsePathDiscoveryResponse(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 9) {
    throw FormatException(
      'PATH_DISCOVERY_RESPONSE is ${d.length} bytes; needs 9',
    );
  }
  final outPathLength = d.u8(8);
  final outCount = encodedPathByteLength(outPathLength);
  final inAt = 9 + outCount;
  final inPathLength = d.u8(inAt);
  final inCount = encodedPathByteLength(inPathLength);
  return PathDiscoveryResponse(
    pubkeyPrefix: d.bytes(2, 6),
    outPathLength: outPathLength,
    outPath: d.bytes(9, outCount),
    inPathLength: inPathLength,
    inPath: d.bytes(inAt + 1, inCount),
  );
}

/// `PUSH_CODE_RAW_DATA` (0x84): SNR, RSSI and the raw payload.
///
/// Layout: `examples/companion_radio/MyMesh.cpp:820-833` at
/// companion-v1.19.0 (`onRawDataRecv`): type, last SNR x 4 i8 (1), last
/// RSSI i8 (2), reserved 0xFF (3), then the packet payload (4..). The pass
/// only runs when `payload_len + 4 <= sizeof(out_frame)`.
final class RawDataPush {
  const RawDataPush({
    required this.snr,
    required this.rssi,
    required this.data,
  });

  final double snr;
  final int rssi;
  final Uint8List data;
}

RawDataPush parseRawDataPush(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 4) {
    throw FormatException('RAW_DATA is ${d.length} bytes; needs 4');
  }
  return RawDataPush(
    snr: d.i8(1) / 4.0,
    rssi: d.i8(2),
    data: d.bytes(4, d.length - 4),
  );
}

/// `PUSH_CODE_CONTROL_DATA` (0x8E): SNR, RSSI, path length and payload.
final class ControlDataPush {
  const ControlDataPush({
    required this.snr,
    required this.rssi,
    required this.pathLength,
    required this.data,
  });

  final double snr;
  final int rssi;
  final int pathLength;
  final Uint8List data;
}

ControlDataPush parseControlDataPush(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 4) {
    throw FormatException('CONTROL_DATA is ${d.length} bytes; needs 4');
  }
  return ControlDataPush(
    snr: d.i8(1) / 4.0,
    rssi: d.i8(2),
    pathLength: d.u8(3),
    data: d.bytes(4, d.length - 4),
  );
}

/// `PUSH_CODE_LOG_RX_DATA` (0x88): SNR, RSSI and the received frame bytes.
final class LogRxDataPush {
  const LogRxDataPush({
    required this.snr,
    required this.rssi,
    required this.data,
  });

  final double snr;
  final int rssi;
  final Uint8List data;
}

LogRxDataPush parseLogRxData(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 3) {
    throw FormatException('LOG_RX_DATA is ${d.length} bytes; needs 3');
  }
  return LogRxDataPush(
    snr: d.i8(1) / 4.0,
    rssi: d.i8(2),
    data: d.bytes(3, d.length - 3),
  );
}

/// `PUSH_CODE_CHANNEL_DATA_RECV` (0x1B): channel data datagram.
final class ChannelData {
  const ChannelData({
    required this.snr,
    required this.channelIndex,
    required this.pathLength,
    required this.dataType,
    required this.data,
  });

  final double snr;
  final int channelIndex;
  final int pathLength;
  final int dataType;
  final Uint8List data;
}

ChannelData parseChannelData(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 9) {
    throw FormatException('CHANNEL_DATA is ${d.length} bytes; needs 9');
  }
  final length = d.u8(8);
  return ChannelData(
    snr: d.i8(1) / 4.0,
    channelIndex: d.u8(4),
    pathLength: d.u8(5),
    dataType: d.u16(6),
    data: d.bytes(9, length),
  );
}

/// The 6-byte prefix carried by a bridge/ack push referencing a contact.
Uint8List parsePubkeyPush(Frame frame) {
  final d = DocBytes(frame);
  if (d.length < 33) {
    throw FormatException('pubkey push is ${d.length} bytes; needs 33');
  }
  return d.bytes(1, 32);
}
