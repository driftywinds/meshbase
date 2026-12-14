import 'dart:convert';

import 'frame.dart';

/// Commands the host can send, with payload layouts transcribed from
/// `docs/companion_protocol.md` ("Commands") in `meshcore-dev/MeshCore` at tag
/// `companion-v1.19.0`.
///
/// Every builder validates the limit before a byte reaches the air, and every
/// one is covered by a golden-byte test.
abstract final class Commands {
  /// `CMD_APP_START` (0x01). Must be sent first after connecting.
  ///
  /// Doc layout: byte 0 template `0x01`, bytes 1–7 reserved (ignored by the
  /// firmware, sent as zero), bytes 8+ application name UTF-8.
  static Frame appStart({String appName = 'meshbase'}) {
    final name = utf8.encode(appName);
    return Frame(Command.appStart, <int>[...List<int>.filled(7, 0), ...name]);
  }

  /// `CMD_DEVICE_QUERY` (0x16). The second byte is the app's target protocol
  /// version — 3 uses the V3 message formats with SNR.
  static Frame deviceQuery({int protocolVersion = 3}) {
    if (protocolVersion < 0 || protocolVersion > 0xFF) {
      throw ArgumentError.value(protocolVersion, 'protocolVersion');
    }
    return Frame(Command.deviceQuery, <int>[protocolVersion]);
  }

  /// `CMD_GET_CHANNEL` (0x1F). The index must be below the slot count reported
  /// by `PACKET_DEVICE_INFO`; this builder only checks the byte range.
  static Frame getChannel(int index) {
    if (index < 0 || index > 0xFF) {
      throw ArgumentError.value(index, 'index', 'does not fit in a byte');
    }
    return Frame(Command.getChannel, <int>[index]);
  }

  /// `CMD_SET_CHANNEL` (0x20). The frame is exactly 50 bytes: type, index, a
  /// 32-byte null-padded UTF-8 name, and the 16-byte secret.
  ///
  /// An all-zero secret is rejected: the upstream doc notes it is a globally
  /// identical key, not a private channel.
  static Frame setChannel({
    required int index,
    required String name,
    required List<int> secret,
  }) {
    if (index < 0 || index > 0xFF) {
      throw ArgumentError.value(index, 'index', 'does not fit in a byte');
    }
    final nameBytes = utf8.encode(name);
    if (nameBytes.length > 32) {
      throw ArgumentError.value(
        name,
        'name',
        'is ${nameBytes.length} bytes; the wire field is 32',
      );
    }
    if (secret.length != 16) {
      throw ArgumentError.value(
        secret.length,
        'secret',
        'must be exactly 16 bytes',
      );
    }
    if (secret.every((int byte) => byte == 0)) {
      throw ArgumentError.value(
        secret,
        'secret',
        'an all-zero secret is a known public key, not a private channel',
      );
    }
    return Frame(Command.setChannel, <int>[
      index,
      ...nameBytes,
      ...List<int>.filled(32 - nameBytes.length, 0),
      ...secret,
    ]);
  }

  /// `CMD_SEND_CHANNEL_TXT_MSG` (0x03).
  ///
  /// Doc layout: byte 0 `0x03`, byte 1 `0x00`, byte 2 channel index, bytes 3–6
  /// timestamp (uint32 LE, unix seconds), bytes 7+ UTF-8 text. The text is
  /// capped at [maxTextLength] bytes (160).
  static Frame sendChannelTextMessage({
    required int channelIndex,
    required int timestamp,
    required String text,
  }) {
    if (channelIndex < 0 || channelIndex > 0xFF) {
      throw ArgumentError.value(channelIndex, 'channelIndex');
    }
    if (timestamp < 0 || timestamp > 0xFFFFFFFF) {
      throw ArgumentError.value(timestamp, 'timestamp', 'must fit a uint32');
    }
    final textBytes = utf8.encode(text);
    if (textBytes.length > maxTextLength) {
      throw ArgumentError.value(
        textBytes.length,
        'text',
        'is over the $maxTextLength byte firmware limit',
      );
    }
    final bytes = <int>[
      0x00,
      channelIndex,
      ..._uint32Le(timestamp),
      ...textBytes,
    ];
    return Frame(Command.sendChannelTextMessage, bytes);
  }

  /// `CMD_SYNC_NEXT_MESSAGE` (0x0A) — request the next queued message.
  static Frame syncNextMessage() => Frame(Command.syncNextMessage);

  /// `CMD_GET_BATT_AND_STORAGE` (0x14).
  static Frame getBattery() => Frame(Command.getBattery);

  /// `CMD_GET_DEVICE_TIME` (0x05).
  static Frame getDeviceTime() => Frame(Command.getDeviceTime);
}

List<int> _uint32Le(int value) => <int>[
  value & 0xFF,
  (value >> 8) & 0xFF,
  (value >> 16) & 0xFF,
  (value >> 24) & 0xFF,
];
