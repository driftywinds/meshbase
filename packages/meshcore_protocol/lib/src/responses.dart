import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'bytes.dart';
import 'frame.dart';
import 'packets.dart';

/// A contact as the firmware reports it (`RESP_CODE_CONTACT`, 148 bytes).
///
/// Layout: `MyMesh.cpp:171-192`, catalogue §2.1. Flags from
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
/// Layout: `MyMesh.cpp:1073-1106` (catalogue §2). Sent in answer to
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
/// Layout: `MyMesh.cpp:1743-1757`. The name field is a C string; bytes after
/// the first NUL are not guaranteed to be zero.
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
  /// (`BaseChatMesh.cpp:936-942`).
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
