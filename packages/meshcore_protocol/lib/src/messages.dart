import 'dart:convert';
import 'dart:typed_data';

import 'bytes.dart';
import 'frame.dart';
import 'packets.dart';

/// A message the radio reported, either drained from its queue or pushed.
///
/// Layouts are transcribed from `docs/companion_protocol.md` "Message Handling"
/// in `meshcore-dev/MeshCore` at tag `companion-v1.19.0`. Numbers are doc byte
/// indexes, where byte 0 is the packet type.
sealed class ReceivedMessage {
  const ReceivedMessage({this.snr});

  /// Signal-to-noise ratio reported by the V3 packet forms; null otherwise.
  final double? snr;
}

/// A direct message from a contact (`PACKET_CONTACT_MSG_RECV`, 0x07, or
/// `…_V3`, 0x10).
final class ContactMessage extends ReceivedMessage {
  const ContactMessage({
    required this.pubkeyPrefix,
    required this.pathLength,
    required this.textType,
    required this.timestamp,
    required this.text,
    this.senderPrefix,
    super.snr,
  });

  /// The sender's public-key prefix, six bytes, from doc bytes 1–6 (V3: 4–9).
  final Uint8List pubkeyPrefix;

  /// Encoded path length byte as the radio reported it.
  final int pathLength;

  /// Text type byte; 2 (`TXT_TYPE_SIGNED_PLAIN`) carries the sender's 4-byte
  /// public-key prefix after the timestamp, not a signature.
  /// Source: `src/helpers/BaseChatMesh.cpp:249` (`text_ofs = 9` for signed).
  final int textType;

  /// Unix seconds, 32-bit little-endian.
  final int timestamp;

  /// The message text, UTF-8.
  final String text;

  /// The sender's claimed 4-byte public-key prefix; present only when
  /// [textType] is 2 (doc bytes 13–16, V3: 16–19). The host frame does not
  /// carry a verifiable signature.
  final Uint8List? senderPrefix;
}

/// A channel message (`PACKET_CHANNEL_MSG_RECV`, 0x08, or `…_V3`, 0x11).
///
/// The host link carries a channel index but no sender identity: channel
/// senders are unauthenticated.
final class ChannelMessage extends ReceivedMessage {
  const ChannelMessage({
    required this.channelIndex,
    required this.pathLength,
    required this.textType,
    required this.timestamp,
    required this.text,
    super.snr,
  });

  /// Index into the radio's channel slots, 0-based (doc byte 1, V3: byte 4).
  final int channelIndex;
  final int pathLength;
  final int textType;

  /// Unix seconds, 32-bit little-endian.
  final int timestamp;
  final String text;
}

/// A channel data datagram (`PACKET_CHANNEL_DATA_RECV`, 0x1B), drained from
/// the radio's queue. It carries a channel index and a data type, not a chat
/// text or sender.
final class ChannelDataMessage extends ReceivedMessage {
  const ChannelDataMessage({
    required this.channelIndex,
    required this.pathLength,
    required this.dataType,
    required this.data,
    super.snr,
  });

  final int channelIndex;
  final int pathLength;
  final int dataType;
  final Uint8List data;
}

/// What the radio says about itself, from `PACKET_DEVICE_INFO` (0x0D).
///
/// Source: `docs/companion_protocol.md` "PACKET_DEVICE_INFO" — firmware
/// version >= 3 layout. Limits are build-time firmware flags: never hardcode
/// channel slots or the contact cap.
final class DeviceInfo {
  const DeviceInfo({
    required this.firmwareVersion,
    this.maxContacts,
    this.maxChannels,
    this.blePin,
    this.firmwareBuild,
    this.model,
    this.version,
    this.clientRepeat,
    this.pathHashMode,
  });

  final int firmwareVersion;

  /// Actual contact cap: the wire carries it divided by two (doc byte 2).
  final int? maxContacts;

  /// Number of channel slots on this build (doc byte 3).
  final int? maxChannels;

  /// 32-bit little-endian BLE PIN (doc bytes 4–7).
  final int? blePin;

  final String? firmwareBuild;
  final String? model;
  final String? version;

  /// Byte 80, firmware v9+.
  final bool? clientRepeat;

  /// Byte 81, firmware v10+.
  final int? pathHashMode;
}

/// Battery voltage and storage, from `PACKET_BATTERY` (0x0C).
final class BatteryInfo {
  const BatteryInfo({
    required this.millivolts,
    required this.usedStorageKb,
    required this.totalStorageKb,
  });

  final int millivolts;
  final int usedStorageKb;
  final int totalStorageKb;
}

/// Decodes a message packet, or returns null when [frame] is not one.
///
/// Throws [FormatException] when the packet is a message type but its payload
/// is shorter than the layout requires.
ReceivedMessage? parseReceivedMessage(Frame frame) {
  return switch (frame.type) {
    PacketCode.contactMsgRecv => _parseContact(frame, v3: false),
    PacketCode.contactMsgRecvV3 => _parseContact(frame, v3: true),
    PacketCode.channelMsgRecv => _parseChannel(frame, v3: false),
    PacketCode.channelMsgRecvV3 => _parseChannel(frame, v3: true),
    PacketCode.channelDataRecv => _parseChannelData(frame),
    _ => null,
  };
}

ContactMessage _parseContact(Frame frame, {required bool v3}) {
  final data = _DocBytes(frame);
  var offset = 1;
  double? snr;
  if (v3) {
    snr = data.readInt8(offset) / 4.0;
    offset += 3; // SNR + two reserved bytes
  }
  final prefix = data.readBytes(offset, 6);
  offset += 6;
  final pathLength = data.readUint8(offset);
  final textType = data.readUint8(offset + 1);
  offset += 2;
  final timestamp = data.readUint32(offset);
  offset += 4;
  Uint8List? senderPrefix;
  if (textType == 2) {
    senderPrefix = data.readBytes(offset, 4);
    offset += 4;
  }
  final text = data.readUtf8(offset);
  return ContactMessage(
    pubkeyPrefix: prefix,
    pathLength: pathLength,
    textType: textType,
    timestamp: timestamp,
    text: text,
    senderPrefix: senderPrefix,
    snr: snr,
  );
}

ChannelMessage _parseChannel(Frame frame, {required bool v3}) {
  final data = _DocBytes(frame);
  var offset = 1;
  double? snr;
  if (v3) {
    snr = data.readInt8(offset) / 4.0;
    offset += 3; // SNR + two reserved bytes
  }
  final channelIndex = data.readUint8(offset);
  final pathLength = data.readUint8(offset + 1);
  final textType = data.readUint8(offset + 2);
  offset += 3;
  final timestamp = data.readUint32(offset);
  offset += 4;
  final text = data.readUtf8(offset);
  return ChannelMessage(
    channelIndex: channelIndex,
    pathLength: pathLength,
    textType: textType,
    timestamp: timestamp,
    text: text,
    snr: snr,
  );
}

ChannelDataMessage _parseChannelData(Frame frame) {
  final data = _DocBytes(frame);
  final snr = data.readInt8(1) / 4.0;
  final channelIndex = data.readUint8(4);
  final pathLength = data.readUint8(5);
  final dataType = data.readUint16(6);
  final length = data.readUint8(8);
  return ChannelDataMessage(
    channelIndex: channelIndex,
    pathLength: pathLength,
    dataType: dataType,
    data: data.readBytes(9, length),
    snr: snr,
  );
}

/// Parses `PACKET_DEVICE_INFO` (0x0D).
DeviceInfo parseDeviceInfo(Frame frame) {
  final data = _DocBytes(frame);
  final firmwareVersion = data.readUint8(1);
  if (firmwareVersion < 3) {
    return DeviceInfo(firmwareVersion: firmwareVersion);
  }
  if (data.length < 80) {
    throw FormatException(
      'DEVICE_INFO for firmware v$firmwareVersion is ${data.length} bytes; '
      'the v3 layout needs at least 80',
    );
  }
  return DeviceInfo(
    firmwareVersion: firmwareVersion,
    maxContacts: data.readUint8(2) * 2,
    maxChannels: data.readUint8(3),
    blePin: data.readUint32(4),
    firmwareBuild: data.readPaddedUtf8(8, 12),
    model: data.readPaddedUtf8(20, 40),
    version: data.readPaddedUtf8(60, 20),
    clientRepeat: data.length > 80 ? data.readUint8(80) != 0 : null,
    pathHashMode: data.length > 81 ? data.readUint8(81) : null,
  );
}

/// Parses `PACKET_BATTERY` (0x0C).
BatteryInfo parseBattery(Frame frame) {
  final data = _DocBytes(frame);
  return BatteryInfo(
    millivolts: data.readUint16(1),
    usedStorageKb: data.readUint32(3),
    totalStorageKb: data.readUint32(7),
  );
}

/// Views a frame as the doc's byte indexes, with the type byte at index 0.
class _DocBytes {
  _DocBytes(Frame frame) : _bytes = frame.encode();

  final Uint8List _bytes;

  int get length => _bytes.length;

  void _require(int offset, int count) {
    if (offset < 0 || offset + count > _bytes.length) {
      throw FormatException(
        'packet of ${_bytes.length} bytes is too short at offset $offset '
        '(needs $count bytes)',
      );
    }
  }

  int readUint8(int offset) {
    _require(offset, 1);
    return _bytes[offset];
  }

  int readInt8(int offset) {
    final value = readUint8(offset);
    return value >= 128 ? value - 256 : value;
  }

  int readUint16(int offset) {
    _require(offset, 2);
    return _bytes[offset] | (_bytes[offset + 1] << 8);
  }

  int readUint32(int offset) {
    _require(offset, 4);
    return _bytes[offset] |
        (_bytes[offset + 1] << 8) |
        (_bytes[offset + 2] << 16) |
        (_bytes[offset + 3] << 24);
  }

  Uint8List readBytes(int offset, int count) {
    _require(offset, count);
    return Uint8List.sublistView(_bytes, offset, offset + count);
  }

  String readUtf8(int offset) {
    _require(offset, 0);
    return utf8Decode(Uint8List.sublistView(_bytes, offset));
  }

  /// A fixed-size UTF-8 field, null-padded and null-terminated.
  String readPaddedUtf8(int offset, int count) {
    final raw = readBytes(offset, count);
    final end = raw.indexOf(0);
    final slice = end == -1 ? raw : Uint8List.sublistView(raw, 0, end);
    return utf8Decode(slice);
  }
}
