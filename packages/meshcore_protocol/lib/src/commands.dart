import 'dart:convert';
import 'dart:typed_data';

import 'discovery.dart';
import 'frame.dart';
import 'responses.dart';

/// Commands the host can send. Every payload layout is transcribed from the
/// firmware capability catalogue (`_research/meshcore-capabilities.md`, built
/// from `examples/companion_radio/MyMesh.cpp` at `companion-v1.19.0`).
///
/// Every builder validates the limits the firmware checks and the lengths the
/// firmware reads without checking, so a short frame can never be sent.
abstract final class Commands {
  /// `CMD_APP_START` (0x01). Byte 0 `0x01`, bytes 1–7 reserved (zero),
  /// bytes 8+ app name UTF-8. Must be the first command after connecting.
  static Frame appStart({String appName = 'meshbase'}) {
    final name = utf8.encode(appName);
    final bytes = <int>[...List<int>.filled(7, 0), ...name];
    return Frame(Command.appStart, bytes);
  }

  /// `CMD_DEVICE_QUERY` (0x16). Second byte is the app's target protocol
  /// version; 3 opts into V3 message frames with SNR.
  static Frame deviceQuery({int protocolVersion = 3}) {
    _byte(protocolVersion, 'protocolVersion');
    return Frame(Command.deviceQuery, <int>[protocolVersion]);
  }

  /// `CMD_GET_DEVICE_TIME` (0x05).
  static Frame getDeviceTime() => Frame(Command.getDeviceTime);

  /// `CMD_SET_DEVICE_TIME` (0x06). The firmware never moves the clock
  /// backwards; it answers `ERR_CODE_ILLEGAL_ARG` if the time is older.
  static Frame setDeviceTime(int unixSeconds) {
    _uint32(unixSeconds, 'unixSeconds');
    return Frame(Command.setDeviceTime, _u32(unixSeconds));
  }

  /// `CMD_GET_CONTACTS` (0x04). With [since] only contacts whose `lastmod`
  /// is newer are sent. The answer is a `CONTACTS_START` frame, then zero or
  /// more `CONTACT` frames, then `END_OF_CONTACTS`.
  static Frame getContacts({int? since}) {
    if (since == null) return Frame(Command.getContacts);
    _uint32(since, 'since');
    return Frame(Command.getContacts, _u32(since));
  }

  /// `CMD_GET_CONTACT_BY_KEY` (0x1E = 30).
  static Frame getContactByKey(List<int> pubkey) =>
      Frame(Command.getContactByKey, _pubkey(pubkey));

  /// `CMD_ADD_UPDATE_CONTACT` (0x09): pubkey, type, flags, path length,
  /// 64-byte path, 32-byte name, last advert, lat, lon and optionally
  /// lastmod. The firmware overwrites the last name byte with NUL, so only
  /// 31 UTF-8 bytes survive (`MyMesh.cpp` ADD_UPDATE_CONTACT handler).
  ///
  /// The firmware's `updateContactFromFrame` treats lat/lon/lastmod as
  /// optional. When lastmod is absent it assigns the radio's RTC, which is
  /// what the app wants for a contact write; passing an old lastmod back
  /// would deliberately roll the radio's contact timestamp backwards.
  static Frame addUpdateContact(Contact contact, {bool includeLastmod = true}) {
    final name = utf8.encode(contact.name);
    if (name.length > 31) {
      throw ArgumentError.value(contact.name, 'name', 'over 31 bytes');
    }
    final bytes = <int>[
      ...contact.pubkey,
      contact.type,
      contact.flags,
      contact.outPathLen,
      ..._padBytes(contact.outPath, 64),
      ...name,
      ...List<int>.filled(32 - name.length, 0),
      ..._u32(contact.lastAdvertTimestamp),
      ..._i32(contact.latE6),
      ..._i32(contact.lonE6),
      if (includeLastmod) ..._u32(contact.lastmod),
    ];
    if (bytes.length != (includeLastmod ? 147 : 143)) {
      throw StateError('ADD_UPDATE_CONTACT payload is ${bytes.length}');
    }
    return Frame(Command.addUpdateContact, bytes);
  }

  /// `CMD_REMOVE_CONTACT` (0x0F = 15).
  static Frame removeContact(List<int> pubkey) =>
      Frame(Command.removeContact, _pubkey(pubkey));

  /// `CMD_SHARE_CONTACT` (0x10 = 16) — re-sends the stored advert zero-hop.
  static Frame shareContact(List<int> pubkey) =>
      Frame(Command.shareContact, _pubkey(pubkey));

  /// `CMD_EXPORT_CONTACT` (0x11 = 17) — with no key, exports self.
  static Frame exportContact({List<int>? pubkey}) => Frame(
    Command.exportContact,
    pubkey == null ? const <int>[] : _pubkey(pubkey),
  );

  /// `CMD_IMPORT_CONTACT` (0x12 = 18) — raw MESH packet bytes (an advert).
  /// Source requires at least 98 packet bytes (frame length > 98).
  static Frame importContact(List<int> packet) {
    if (packet.length < 98) {
      throw ArgumentError.value(
        packet.length,
        'packet',
        'must be at least 98 bytes',
      );
    }
    return Frame(Command.importContact, packet);
  }

  /// `CMD_RESET_PATH` (0x0D = 13) — sets the contact's path to unknown.
  static Frame resetPath(List<int> pubkey) =>
      Frame(Command.resetPath, _pubkey(pubkey));

  /// `CMD_SEND_SELF_ADVERT` (0x07). The optional second byte 1 means flood;
  /// omitted (zero-hop) is sent as a one-byte frame.
  static Frame sendSelfAdvert({bool flood = false}) =>
      Frame(Command.sendSelfAdvert, flood ? const <int>[1] : const <int>[]);

  /// `CMD_SET_ADVERT_NAME` (0x08). Copied up to 31 bytes.
  static Frame setAdvertName(String name) {
    final bytes = utf8.encode(name);
    if (bytes.isEmpty || bytes.length > 31) {
      throw ArgumentError.value(name, 'name', 'must be 1..31 UTF-8 bytes');
    }
    return Frame(Command.setAdvertName, bytes);
  }

  /// `CMD_SET_ADVERT_LATLON` (0x0E = 14). Millionths of a degree; altitude
  /// is ignored by the firmware.
  static Frame setAdvertLatLon({required int latE6, required int lonE6}) {
    if (latE6 < -90000000 || latE6 > 90000000) {
      throw ArgumentError.value(latE6, 'latE6', 'out of range');
    }
    if (lonE6 < -180000000 || lonE6 > 180000000) {
      throw ArgumentError.value(lonE6, 'lonE6', 'out of range');
    }
    return Frame(Command.setAdvertLatLon, <int>[
      ..._i32(latE6),
      ..._i32(lonE6),
    ]);
  }

  /// `CMD_GET_CHANNEL` (0x1F = 31).
  static Frame getChannel(int index) {
    _byte(index, 'index');
    return Frame(Command.getChannel, <int>[index]);
  }

  /// `CMD_SET_CHANNEL` (0x20 = 32). Exactly 50 bytes: index, 32-byte
  /// null-padded UTF-8 name, 16-byte secret. An all-zero secret is rejected:
  /// the firmware hashes it to a globally known channel, not a private one.
  static Frame setChannel({
    required int index,
    required String name,
    required List<int> secret,
  }) {
    _byte(index, 'index');
    final nameBytes = utf8.encode(name);
    if (nameBytes.length > 32) {
      throw ArgumentError.value(
        name,
        'name',
        'is ${nameBytes.length} bytes; the wire field is 32',
      );
    }
    if (secret.length != 16) {
      throw ArgumentError.value(secret.length, 'secret', 'must be 16 bytes');
    }
    // Deleting a channel is SET_CHANNEL with an empty name and a zero
    // secret (`docs/companion_protocol.md` "Channel Lifecycle"). A named
    // channel with a zero key is still refused: that key is public.
    if (secret.every((int b) => b == 0) && nameBytes.isNotEmpty) {
      throw ArgumentError.value(
        secret,
        'secret',
        'an all-zero secret is only valid to clear a channel slot',
      );
    }
    return Frame(Command.setChannel, <int>[
      index,
      ...nameBytes,
      ...List<int>.filled(32 - nameBytes.length, 0),
      ...secret,
    ]);
  }

  /// `CMD_GET_BATT_AND_STORAGE` (0x14 = 20).
  static Frame getBattery() => Frame(Command.getBattery);

  /// `CMD_SYNC_NEXT_MESSAGE` (0x0A = 10). Keep calling until
  /// `PACKET_NO_MORE_MSGS` (0x0A response).
  static Frame syncNextMessage() => Frame(Command.syncNextMessage);

  /// `CMD_SEND_TXT_MSG` (0x02) — a direct message to a contact, addressed
  /// by the six-byte prefix of its public key.
  ///
  /// Catalogue row 2: `txt_type`, `attempt`, timestamp u32, prefix b[6],
  /// text. `txt_type` 0 plain, 1 CLI data, 3 CLI command. Text is 160 bytes
  /// maximum, 158 when `attempt > 3` (the hidden attempt byte costs two).
  static Frame sendTextMessage({
    required List<int> pubkeyPrefix,
    required String text,
    required int timestamp,
    int txtType = 0,
    int attempt = 0,
  }) {
    if (pubkeyPrefix.length != 6) {
      throw ArgumentError.value(
        pubkeyPrefix.length,
        'pubkeyPrefix',
        'must be exactly 6 bytes',
      );
    }
    if (txtType != 0 && txtType != 1 && txtType != 3) {
      throw ArgumentError.value(txtType, 'txtType', 'must be 0, 1 or 3');
    }
    _byte(attempt, 'attempt');
    _uint32(timestamp, 'timestamp');
    final textBytes = utf8.encode(text);
    final limit = attempt > 3 ? maxTextLength - 2 : maxTextLength;
    if (textBytes.length > limit) {
      throw ArgumentError.value(
        textBytes.length,
        'text',
        'is over the $limit byte limit for attempt $attempt',
      );
    }
    return Frame(Command.sendTextMessage, <int>[
      txtType,
      attempt,
      ..._u32(timestamp),
      ...pubkeyPrefix,
      ...textBytes,
    ]);
  }

  /// `CMD_SEND_CHANNEL_TXT_MSG` (0x03). Payload: txt_type 0, channel index,
  /// timestamp u32, text. The firmware prefixes the sender's node name inside
  /// the 160-byte text and truncates the body to fit.
  static Frame sendChannelTextMessage({
    required int channelIndex,
    required int timestamp,
    required String text,
  }) {
    _byte(channelIndex, 'channelIndex');
    _uint32(timestamp, 'timestamp');
    final textBytes = utf8.encode(text);
    if (textBytes.length > maxTextLength) {
      throw ArgumentError.value(
        textBytes.length,
        'text',
        'is over the $maxTextLength byte firmware limit',
      );
    }
    return Frame(Command.sendChannelTextMessage, <int>[
      0x00,
      channelIndex,
      ..._u32(timestamp),
      ...textBytes,
    ]);
  }

  /// `CMD_SET_RADIO_PARAMS` (0x0B = 11). Wire values: frequency in kHz
  /// (prefs MHz × 1000), bandwidth in Hz (prefs kHz × 1000). Validation
  /// matches the firmware: 150000..2500000 kHz, 7000..500000 Hz, sf 5..12,
  /// cr 5..8. Repeat is always sent (omitting it forces repeat off).
  static Frame setRadioParams({
    required int freqKhz,
    required int bandwidthHz,
    required int spreadingFactor,
    required int codingRate,
    bool repeat = false,
  }) {
    if (freqKhz < 150000 || freqKhz > 2500000) {
      throw ArgumentError.value(freqKhz, 'freqKhz', 'outside 150000..2500000');
    }
    if (bandwidthHz < 7000 || bandwidthHz > 500000) {
      throw ArgumentError.value(
        bandwidthHz,
        'bandwidthHz',
        'outside 7000..500000',
      );
    }
    if (spreadingFactor < 5 || spreadingFactor > 12) {
      throw ArgumentError.value(spreadingFactor, 'spreadingFactor', '5..12');
    }
    if (codingRate < 5 || codingRate > 8) {
      throw ArgumentError.value(codingRate, 'codingRate', '5..8');
    }
    return Frame(Command.setRadioParams, <int>[
      ..._u32(freqKhz),
      ..._u32(bandwidthHz),
      spreadingFactor,
      codingRate,
      repeat ? 1 : 0,
    ]);
  }

  /// `CMD_SET_RADIO_TX_POWER` (0x0C = 12). Signed dBm; firmware accepts
  /// −9..MAX_LORA_TX_POWER (reported in SELF_INFO byte 3) — the upper bound
  /// is checked against the radio, so only the i8 range and the −9 floor are
  /// enforced here.
  static Frame setTxPower(int dbm) {
    if (dbm < -9 || dbm > 127) {
      throw ArgumentError.value(dbm, 'dbm', 'outside -9..127 dBm');
    }
    return Frame(Command.setTxPower, <int>[dbm & 0xFF]);
  }

  /// `CMD_SET_TUNING_PARAMS` (0x15 = 21). Stored as value/1000.0: pass
  /// milli-units.
  static Frame setTuningParams({
    required int rxDelayMilli,
    required int airtimeFactorMilli,
  }) => Frame(Command.setTuningParams, <int>[
    ..._u32(rxDelayMilli),
    ..._u32(airtimeFactorMilli),
  ]);

  /// `CMD_GET_TUNING_PARAMS` (0x2B = 43).
  static Frame getTuningParams() => Frame(Command.getTuningParams);

  /// `CMD_SET_DEVICE_PIN` (0x25 = 37). 0 or 100000..999999.
  static Frame setPin(int pin) {
    if (pin != 0 && (pin < 100000 || pin > 999999)) {
      throw ArgumentError.value(pin, 'pin', 'must be 0 or 100000..999999');
    }
    return Frame(Command.setPin, _u32(pin));
  }

  /// `CMD_SET_OTHER_PARAMS` (0x26 = 38). Optional fields are only appended
  /// when given; the firmware reads byte 1 always and the rest when long
  /// enough.
  static Frame setOtherParams({
    required bool manualAddContacts,
    int? telemetryMode,
    int? advertLocationPolicy,
    int? multiAcks,
  }) {
    final bytes = <int>[manualAddContacts ? 1 : 0];
    if (telemetryMode != null) {
      _byte(telemetryMode, 'telemetryMode');
      bytes.add(telemetryMode);
      if (advertLocationPolicy != null) {
        _byte(advertLocationPolicy, 'advertLocationPolicy');
        bytes.add(advertLocationPolicy);
        if (multiAcks != null) {
          _byte(multiAcks, 'multiAcks');
          bytes.add(multiAcks);
        }
      }
    }
    return Frame(Command.setOtherParams, bytes);
  }

  /// `CMD_GET_CUSTOM_VARS` (0x28 = 40).
  static Frame getCustomVars() => Frame(Command.getCustomVars);

  /// `CMD_SET_CUSTOM_VAR` (0x29 = 41) — `name:value`.
  static Frame setCustomVar(String nameValue) {
    final bytes = utf8.encode(nameValue);
    if (!nameValue.contains(':') || bytes.length < 3) {
      throw ArgumentError.value(nameValue, 'nameValue', 'must be name:value');
    }
    return Frame(Command.setCustomVar, bytes);
  }

  /// `CMD_GET_ADVERT_PATH` (0x2A = 42) — reserved byte 1, pubkey.
  static Frame getAdvertPath(List<int> pubkey) {
    final key = _pubkey(pubkey);
    return Frame(Command.getAdvertPath, <int>[0, ...key]);
  }

  /// `CMD_GET_STATS` (0x38 = 56): 0 core, 1 radio, 2 packets.
  static Frame getStats(int statsType) {
    if (statsType < 0 || statsType > 2) {
      throw ArgumentError.value(statsType, 'statsType', '0, 1 or 2');
    }
    return Frame(Command.getStats, <int>[statsType]);
  }

  /// `CMD_SET_AUTOADD_CONFIG` (0x3A = 58): bitmask + max hops (clipped 64).
  static Frame setAutoAddConfig(int configMask, int maxHops) {
    _byte(configMask, 'configMask');
    if (maxHops < 0 || maxHops > 64) {
      throw ArgumentError.value(maxHops, 'maxHops', '0..64');
    }
    return Frame(Command.setAutoAddConfig, <int>[configMask, maxHops]);
  }

  /// `CMD_GET_AUTOADD_CONFIG` (0x3B = 59).
  static Frame getAutoAddConfig() => Frame(Command.getAutoAddConfig);

  /// `CMD_GET_ALLOWED_REPEAT_FREQ` (0x3C = 60).
  static Frame getAllowedRepeatFreq() => Frame(Command.getAllowedRepeatFreq);

  /// `CMD_SET_PATH_HASH_MODE` (0x3D = 61): reserved 0, mode 0..2.
  static Frame setPathHashMode(int mode) {
    if (mode < 0 || mode > 2) {
      throw ArgumentError.value(mode, 'mode', '0..2');
    }
    return Frame(Command.setPathHashMode, <int>[0, mode]);
  }

  /// `CMD_SET_DEFAULT_FLOOD_SCOPE` (0x3F = 63). With no arguments it clears
  /// the default scope; otherwise 31-byte NUL-terminated name + 16-byte key.
  static Frame setDefaultFloodScope({String? name, List<int>? key}) {
    if (name == null || key == null) {
      return Frame(Command.setDefaultFloodScope);
    }
    final nameBytes = utf8.encode(name);
    if (nameBytes.isEmpty || nameBytes.length > 30) {
      throw ArgumentError.value(name, 'name', 'must be 1..30 bytes');
    }
    if (key.length != 16) {
      throw ArgumentError.value(key.length, 'key', 'must be 16 bytes');
    }
    return Frame(Command.setDefaultFloodScope, <int>[
      ...nameBytes,
      ...List<int>.filled(31 - nameBytes.length, 0),
      ...key,
    ]);
  }

  /// `CMD_GET_DEFAULT_FLOOD_SCOPE` (0x40 = 64).
  static Frame getDefaultFloodScope() => Frame(Command.getDefaultFloodScope);

  /// `CMD_RUN_CLI_COMMAND` (0x42 = 66). The firmware answers
  /// `RESP_CODE_CLI_REPLY` (0x1D) with reply text. At least two command bytes.
  static Frame runCliCommand(String command) {
    final bytes = utf8.encode(command);
    if (bytes.length < 2) {
      throw ArgumentError.value(command, 'command', 'needs at least 2 bytes');
    }
    return Frame(Command.runCliCommand, bytes);
  }

  /// `CMD_REBOOT` (0x13 = 19). Literal `reboot`; no response on success.
  static Frame reboot() => Frame(Command.reboot, utf8.encode('reboot'));

  /// `CMD_FACTORY_RESET` (0x33 = 51). Literal `reset`; the OK frame may never
  /// arrive because the radio disables serial before erasing.
  static Frame factoryReset() =>
      Frame(Command.factoryReset, utf8.encode('reset'));

  /// `CMD_EXPORT_PRIVATE_KEY` (0x17 = 23) — 64-byte key in the reply, no
  /// public key. Build-gated; a `DISABLED` response means the feature is off.
  static Frame exportPrivateKey() => Frame(Command.exportPrivateKey);

  /// `CMD_IMPORT_PRIVATE_KEY` (0x18 = 24) — exactly 64 key bytes.
  static Frame importPrivateKey(List<int> key) {
    if (key.length != 64) {
      throw ArgumentError.value(key.length, 'key', 'must be 64 bytes');
    }
    return Frame(Command.importPrivateKey, key);
  }

  /// `CMD_SEND_LOGIN` (0x1A = 26) — pubkey + password (max 15 chars used).
  static Frame sendLogin({
    required List<int> pubkey,
    required String password,
  }) {
    final passwordBytes = utf8.encode(password);
    if (passwordBytes.length > 15) {
      throw ArgumentError.value(password, 'password', 'at most 15 characters');
    }
    return Frame(Command.sendLogin, <int>[
      ..._pubkey(pubkey),
      ...passwordBytes,
    ]);
  }

  /// `CMD_SEND_STATUS_REQ` (0x1B = 27).
  static Frame sendStatusReq(List<int> pubkey) =>
      Frame(Command.sendStatusReq, _pubkey(pubkey));

  /// `CMD_HAS_CONNECTION` (0x1C = 28).
  static Frame hasConnection(List<int> pubkey) =>
      Frame(Command.hasConnection, _pubkey(pubkey));

  /// `CMD_LOGOUT` (0x1D = 29).
  static Frame logout(List<int> pubkey) =>
      Frame(Command.logout, _pubkey(pubkey));

  /// `CMD_SEND_TELEMETRY_REQ` (0x27 = 39). Without a pubkey it is the self
  /// form (frame length 4 — the three payload bytes are ignored); with a
  /// pubkey it is the peer form (length 36).
  static Frame sendTelemetryRequest({List<int>? pubkey}) {
    if (pubkey == null) {
      return Frame(Command.sendTelemetryRequest, const <int>[0, 0, 0]);
    }
    return Frame(Command.sendTelemetryRequest, <int>[
      0,
      0,
      0,
      ..._pubkey(pubkey),
    ]);
  }

  /// `CMD_SEND_RAW_DATA` (0x19 = 25). [pathLenEncoded] is the packet path
  /// encoding (low 6 bits count, high 2 bits hash size − 1); flood (0xFF) and
  /// the reserved hash size 3 are rejected by the firmware.
  static Frame sendRawData({
    required int pathLenEncoded,
    required List<int> path,
    required List<int> payload,
  }) {
    if (pathLenEncoded == 0xFF) {
      throw ArgumentError.value(
        pathLenEncoded,
        'pathLenEncoded',
        'must not be flood',
      );
    }
    final expected = _encodedPathByteLength(pathLenEncoded);
    if (path.length != expected) {
      throw ArgumentError.value(
        path.length,
        'path',
        'must be $expected bytes for pathLenEncoded',
      );
    }
    if (payload.length < 4) {
      throw ArgumentError.value(payload.length, 'payload', 'at least 4 bytes');
    }
    return Frame(Command.sendRawData, <int>[
      pathLenEncoded,
      ...path,
      ...payload,
    ]);
  }

  /// `CMD_SIGN_START` (0x21 = 33).
  static Frame signStart() => Frame(Command.signStart);

  /// `CMD_SIGN_DATA` (0x22 = 34). One chunk; at least one byte.
  static Frame signData(List<int> data) {
    if (data.isEmpty) {
      throw ArgumentError.value(0, 'data', 'must not be empty');
    }
    return Frame(Command.signData, data);
  }

  /// `CMD_SIGN_FINISH` (0x23 = 35).
  static Frame signFinish() => Frame(Command.signFinish);

  /// `CMD_SEND_TRACE_PATH` (0x24 = 36). The low two bits of [flags] are the
  /// path hash size code; [path] carries path hashes only, with
  /// count = path.length >> code.
  static Frame sendTracePath({
    required int tag,
    required int authCode,
    required int flags,
    required List<int> path,
  }) {
    _uint32(tag, 'tag');
    _uint32(authCode, 'authCode');
    _byte(flags, 'flags');
    if (path.isEmpty) {
      throw ArgumentError.value(0, 'path', 'must not be empty');
    }
    final hashBits = flags & 0x03;
    final hashSize = 1 << hashBits;
    if (path.length % hashSize != 0) {
      throw ArgumentError.value(
        path.length,
        'path',
        'must be a multiple of $hashSize bytes',
      );
    }
    final count = path.length >> hashBits;
    if (count > 64) {
      throw ArgumentError.value(count, 'path', 'over 64 hashes');
    }
    return Frame(Command.sendTracePath, <int>[
      ..._u32(tag),
      ..._u32(authCode),
      flags,
      ...path,
    ]);
  }

  /// `CMD_SEND_BINARY_REQ` (0x32 = 50). The radio prepends its 4-byte tag.
  static Frame sendBinaryReq({
    required List<int> pubkey,
    List<int> data = const <int>[],
  }) => Frame(Command.sendBinaryReq, <int>[..._pubkey(pubkey), ...data]);

  /// `CMD_SEND_PATH_DISCOVERY_REQ` (0x34 = 52): reserved 0 + pubkey.
  static Frame sendPathDiscoveryReq(List<int> pubkey) =>
      Frame(Command.sendPathDiscoveryReq, <int>[0, ..._pubkey(pubkey)]);

  /// `CMD_SET_FLOOD_SCOPE_KEY` (0x36 = 54). Form A with a 16-byte key sets the
  /// session scope; with no key it clears it. Form B ([unscoped]) sends
  /// unscoped.
  static Frame setFloodScopeKey({List<int>? key, bool unscoped = false}) {
    if (unscoped) return Frame(Command.setFloodScopeKey, const <int>[1]);
    if (key == null) return Frame(Command.setFloodScopeKey, const <int>[0]);
    if (key.length != 16) {
      throw ArgumentError.value(key.length, 'key', 'must be 16 bytes');
    }
    return Frame(Command.setFloodScopeKey, <int>[0, ...key]);
  }

  /// `CMD_SEND_CONTROL_DATA` (0x37 = 55). The first payload byte must have bit
  /// 7 set; other payloads are rejected by the firmware.
  static Frame sendControlData(List<int> payload) {
    if (payload.isEmpty) {
      throw ArgumentError.value(0, 'payload', 'must not be empty');
    }
    if (payload.first & 0x80 == 0) {
      throw ArgumentError.value(
        payload.first,
        'payload[0]',
        'must have bit 7 set',
      );
    }
    return Frame(Command.sendControlData, payload);
  }

  /// `CMD_SEND_CONTROL_DATA` (0x37 = 55) carrying a zero-hop node-discovery
  /// request (`DISCOVER_REQ`, subtype 8). See [buildDiscoveryRequest] for the
  /// 10-byte payload layout and its firmware citations. The tag is chosen by
  /// the caller (random per scan session) and echoed in every matching reply.
  static Frame sendDiscoveryRequest({
    required int tag,
    int typeFilter = discoveryTypeFilter,
    int since = 0,
  }) => sendControlData(
    buildDiscoveryRequest(tag: tag, typeFilter: typeFilter, since: since),
  );

  /// `CMD_SEND_ANON_REQ` (0x39 = 57). One to 132 user-data bytes; the radio
  /// prepends its 4-byte tag.
  static Frame sendAnonReq({
    required List<int> pubkey,
    required List<int> data,
  }) {
    if (data.isEmpty || data.length > 132) {
      throw ArgumentError.value(data.length, 'data', 'must be 1..132 bytes');
    }
    return Frame(Command.sendAnonReq, <int>[..._pubkey(pubkey), ...data]);
  }

  /// `CMD_SEND_CHANNEL_DATA` (0x3E = 62). [pathLenEncoded] 0xFF is flood,
  /// otherwise an encoded direct path with [path] bytes. Payload max 165.
  static Frame sendChannelData({
    required int channelIndex,
    required int pathLenEncoded,
    List<int> path = const <int>[],
    required int dataType,
    required List<int> payload,
  }) {
    _byte(channelIndex, 'channelIndex');
    _byte(pathLenEncoded, 'pathLenEncoded');
    if (dataType < 1 || dataType > 0xFFFF) {
      throw ArgumentError.value(dataType, 'dataType', 'must be 1..65535');
    }
    if (payload.length > 165) {
      throw ArgumentError.value(payload.length, 'payload', 'over 165 bytes');
    }
    if (pathLenEncoded != 0xFF) {
      final expected = _encodedPathByteLength(pathLenEncoded);
      if (path.length != expected) {
        throw ArgumentError.value(
          path.length,
          'path',
          'must be $expected bytes for pathLenEncoded',
        );
      }
    } else if (path.isNotEmpty) {
      throw ArgumentError.value(path.length, 'path', 'flood has no path bytes');
    }
    return Frame(Command.sendChannelData, <int>[
      channelIndex,
      pathLenEncoded,
      ...path,
      dataType & 0xFF,
      (dataType >> 8) & 0xFF,
      ...payload,
    ]);
  }

  /// `CMD_SEND_RAW_PACKET` (0x41 = 65): priority + raw MESH packet bytes.
  static Frame sendRawPacket({
    required int priority,
    required List<int> packet,
  }) {
    _byte(priority, 'priority');
    if (packet.length < 2) {
      throw ArgumentError.value(packet.length, 'packet', 'at least 2 bytes');
    }
    return Frame(Command.sendRawPacket, <int>[priority, ...packet]);
  }
}

int _byte(int value, String name) {
  if (value < 0 || value > 0xFF) {
    throw ArgumentError.value(value, name, 'does not fit in a byte');
  }
  return value;
}

void _uint32(int value, String name) {
  if (value < 0 || value > 0xFFFFFFFF) {
    throw ArgumentError.value(value, name, 'must fit a uint32');
  }
}

List<int> _u32(int value) => <int>[
  value & 0xFF,
  (value >> 8) & 0xFF,
  (value >> 16) & 0xFF,
  (value >> 24) & 0xFF,
];

List<int> _i32(int value) => _u32(value.toSigned(32) & 0xFFFFFFFF);

List<int> _pubkey(List<int> pubkey) {
  if (pubkey.length != 32) {
    throw ArgumentError.value(pubkey.length, 'pubkey', 'must be 32 bytes');
  }
  return Uint8List.fromList(pubkey);
}

/// Bytes occupied by a path whose encoded length byte is [encoded]:
/// low six bits count, high two bits hash size minus one.
/// Source: `src/Packet.cpp` `isValidPathLen`.
int _encodedPathByteLength(int encoded) {
  final count = encoded & 0x3F;
  final size = (encoded >> 6) + 1;
  if (size == 4) {
    throw ArgumentError.value(encoded, 'encoded', 'reserved path hash size');
  }
  final length = count * size;
  if (length > 64) {
    throw ArgumentError.value(encoded, 'encoded', 'path over 64 bytes');
  }
  return length;
}

List<int> _padBytes(List<int> bytes, int length) {
  if (bytes.length > length) {
    throw ArgumentError.value(bytes.length, 'bytes', 'over $length');
  }
  return <int>[...bytes, ...List<int>.filled(length - bytes.length, 0)];
}
