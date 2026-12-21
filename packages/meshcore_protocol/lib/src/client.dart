import 'dart:developer' as developer;
import 'dart:typed_data';

import 'commands.dart';
import 'discovery.dart';
import 'frame.dart';
import 'messages.dart';
import 'packets.dart';
import 'responses.dart';
import 'session.dart';

/// A protocol-level failure: the radio answered with `PACKET_ERROR` or with a
/// frame that is not the response the command requires.
class MeshcoreProtocolException implements Exception {
  const MeshcoreProtocolException(this.message, {this.errorCode});

  final String message;

  /// The `ERR_CODE_*` value from a `PACKET_ERROR` frame, when that was the
  /// cause.
  final int? errorCode;

  @override
  String toString() =>
      'MeshcoreProtocolException: $message'
      '${errorCode == null ? '' : ' (error $errorCode)'}';
}

/// Typed operations on top of a [MeshcoreSession].
///
/// One command at a time, each matched to its documented response; the
/// sequence in `docs/protocol.md` ("Connecting") lives in [handshake].
final class MeshcoreClient {
  MeshcoreClient(this.session);

  final MeshcoreSession session;

  /// App start, device query, clock, contacts, channels and any queued
  /// messages — in the order the upstream protocol document prescribes.
  Future<HandshakeResult> handshake({
    String appName = 'meshbase',
    int? Function(SelfInfo self)? contactsSince,
  }) async {
    final self = await appStart(appName: appName);
    final device = await deviceQuery();
    // The radio rejects SET_DEVICE_TIME with ILLEGAL_ARG when its own clock is
    // already ahead of the phone (MyMesh.cpp:1278). That is not a connection
    // failure: carry on with the radio's clock.
    try {
      await setDeviceTime(DateTime.now().millisecondsSinceEpoch ~/ 1000);
    } on MeshcoreProtocolException catch (error) {
      if (error.errorCode != ErrorCode.illegalArgument) rethrow;
    }
    final contacts = await getContacts(since: contactsSince?.call(self));
    final channels = <ChannelInfo>[];
    final slots = device.maxChannels ?? 0;
    for (var i = 0; i < slots; i++) {
      try {
        channels.add(await getChannel(i));
      } on MeshcoreProtocolException catch (error) {
        // An empty slot can be reported as NOT_FOUND on some builds; an
        // error we do not understand must not be swallowed.
        if (error.errorCode != ErrorCode.notFound) rethrow;
      }
    }
    final messages = await drainMessages();
    return HandshakeResult(
      self: self,
      device: device,
      contacts: contacts,
      channels: channels,
      messages: messages,
    );
  }

  Future<SelfInfo> appStart({String appName = 'meshbase'}) async {
    final frame = await session.request(Commands.appStart(appName: appName));
    _throwIfError(frame);
    if (frame.type != PacketCode.selfInfo) {
      throw MeshcoreProtocolException(
        'expected SELF_INFO (0x05), got 0x${frame.type.toRadixString(16)}',
      );
    }
    return parseSelfInfo(frame);
  }

  Future<DeviceInfo> deviceQuery({int protocolVersion = 3}) async {
    final frame = await session.request(
      Commands.deviceQuery(protocolVersion: protocolVersion),
    );
    _throwIfError(frame);
    if (frame.type != PacketCode.deviceInfo) {
      throw MeshcoreProtocolException(
        'expected DEVICE_INFO (0x0D), got 0x${frame.type.toRadixString(16)}',
      );
    }
    return parseDeviceInfo(frame);
  }

  Future<int> getDeviceTime() async {
    final frame = await session.request(Commands.getDeviceTime());
    _throwIfError(frame);
    if (frame.type != PacketCode.currentTime) {
      throw MeshcoreProtocolException(
        'expected CURRENT_TIME (0x09), got 0x${frame.type.toRadixString(16)}',
      );
    }
    return parseCurrentTime(frame);
  }

  Future<void> setDeviceTime(int unixSeconds) async {
    _expectOk(await session.request(Commands.setDeviceTime(unixSeconds)));
  }

  Future<BatteryInfo> getBattery() async {
    final frame = await session.request(Commands.getBattery());
    _throwIfError(frame);
    if (frame.type != PacketCode.battery) {
      throw MeshcoreProtocolException(
        'expected BATT_AND_STORAGE (0x0C), got 0x${frame.type.toRadixString(16)}',
      );
    }
    return parseBattery(frame);
  }

  Future<ChannelInfo> getChannel(int index) async {
    final frame = await session.request(Commands.getChannel(index));
    _throwIfError(frame);
    if (frame.type != PacketCode.channelInfo) {
      throw MeshcoreProtocolException(
        'expected CHANNEL_INFO (0x12), got 0x${frame.type.toRadixString(16)}',
      );
    }
    return parseChannelInfo(frame);
  }

  /// Fetches the contact list. The answer is a sequence: `CONTACTS_START`,
  /// zero or more `CONTACT` frames, then `END_OF_CONTACTS`.
  ///
  /// The whole sequence holds the link exclusively: the firmware streams the
  /// iterator frames only while no command is in flight, and a second
  /// `GET_CONTACTS` while iterating answers `ERR_CODE_BAD_STATE`
  /// (`MyMesh.cpp:1229-1249,2567-2592`).
  Future<List<Contact>> getContacts({int? since}) {
    return session.runExclusive(() async {
      final start = await session.requestWithinExclusive(
        Commands.getContacts(since: since),
      );
      _throwIfError(start);
      if (start.type != PacketCode.contactStart) {
        throw MeshcoreProtocolException(
          'expected CONTACTS_START (0x02), got 0x${start.type.toRadixString(16)}',
        );
      }
      final contacts = <Contact>[];
      while (true) {
        final frame = await session.nextResponse();
        _throwIfError(frame);
        if (frame.type == PacketCode.contact) {
          contacts.add(parseContact(frame));
        } else if (frame.type == PacketCode.contactEnd) {
          break;
        } else {
          throw MeshcoreProtocolException(
            'unexpected frame 0x${frame.type.toRadixString(16)} during contact list',
          );
        }
      }
      return contacts;
    });
  }

  /// Sends a direct message. The radio answers `SENT` with the expected ACK
  /// and the timeout it suggests; the confirmation arrives later as a push.
  Future<SentInfo> sendText({
    required List<int> pubkeyPrefix,
    required String text,
    required int timestamp,
    int txtType = 0,
    int attempt = 0,
    void Function()? beforeSend,
  }) async {
    final frame = await session.request(
      Commands.sendTextMessage(
        pubkeyPrefix: pubkeyPrefix,
        text: text,
        timestamp: timestamp,
        txtType: txtType,
        attempt: attempt,
      ),
      beforeSend: beforeSend,
    );
    _throwIfError(frame);
    if (frame.type != PacketCode.msgSent) {
      throw MeshcoreProtocolException(
        'expected SENT (0x06), got 0x${frame.type.toRadixString(16)}',
      );
    }
    return parseSentInfo(frame);
  }

  /// Sends a channel message. The firmware answers `OK` or `ERR`; a channel
  /// message has no acknowledgement.
  Future<void> sendChannelText({
    required int channelIndex,
    required String text,
    required int timestamp,
    void Function()? beforeSend,
  }) async {
    _expectOk(
      await session.request(
        Commands.sendChannelTextMessage(
          channelIndex: channelIndex,
          text: text,
          timestamp: timestamp,
        ),
        beforeSend: beforeSend,
      ),
    );
  }

  Future<void> sendSelfAdvert({bool flood = false}) async {
    _expectOk(await session.request(Commands.sendSelfAdvert(flood: flood)));
  }

  Future<void> setAdvertName(String name) async {
    _expectOk(await session.request(Commands.setAdvertName(name)));
  }

  Future<void> resetPath(List<int> pubkey) async {
    _expectOk(await session.request(Commands.resetPath(pubkey)));
  }

  Future<void> removeContact(List<int> pubkey) async {
    _expectOk(await session.request(Commands.removeContact(pubkey)));
  }

  /// Drains the 16-entry queue: one `SYNC_NEXT_MESSAGE` per message until the
  /// radio answers `NO_MORE_MESSAGES` (0x0A). Frames are already removed from
  /// the radio's queue by the time they reach us, so the caller must persist
  /// them.
  Future<List<ReceivedMessage>> drainMessages() async {
    final messages = <ReceivedMessage>[];
    await drainInto(messages);
    return messages;
  }

  /// A caller that owns this list retains already dequeued frames if a
  /// later request fails. The failure still propagates to the caller.
  Future<void> drainInto(List<ReceivedMessage> messages) async {
    while (true) {
      final frame = await session.request(Commands.syncNextMessage());
      _throwIfError(frame);
      if (frame.type == PacketCode.noMoreMsgs) break;
      try {
        final message = parseReceivedMessage(frame);
        if (message == null) {
          developer.log(
            'dropping unexpected frame 0x${frame.type.toRadixString(16)} '
            'while draining',
            name: 'meshcore_protocol',
          );
          continue;
        }
        messages.add(message);
      } on FormatException catch (error) {
        // A malformed frame must not throw away the frames already taken
        // from the radio's queue. Keep draining and log the bad one.
        developer.log(
          'dropping malformed message frame: $error',
          name: 'meshcore_protocol',
        );
      }
    }
  }

  Future<String> runCliCommand(String command) async {
    final frame = await session.request(Commands.runCliCommand(command));
    _throwIfError(frame);
    if (frame.type != PacketCode.cliReply) {
      throw MeshcoreProtocolException(
        'expected CLI_REPLY (0x1D), got 0x${frame.type.toRadixString(16)}',
      );
    }
    // Payload after the type byte is reply text; reply bytes are raw UTF-8.
    return parseCliReply(frame);
  }

  /// `CMD_SET_RADIO_PARAMS` (0x0B). Values in wire units: kHz and Hz.
  Future<void> setRadioParams({
    required int freqKhz,
    required int bandwidthHz,
    required int spreadingFactor,
    required int codingRate,
    bool repeat = false,
  }) async {
    _expectOk(
      await session.request(
        Commands.setRadioParams(
          freqKhz: freqKhz,
          bandwidthHz: bandwidthHz,
          spreadingFactor: spreadingFactor,
          codingRate: codingRate,
          repeat: repeat,
        ),
      ),
    );
  }

  Future<void> setTxPower(int dbm) async {
    _expectOk(await session.request(Commands.setTxPower(dbm)));
  }

  Future<void> setAdvertLatLon({required int latE6, required int lonE6}) async {
    _expectOk(
      await session.request(
        Commands.setAdvertLatLon(latE6: latE6, lonE6: lonE6),
      ),
    );
  }

  Future<void> setPin(int pin) async {
    _expectOk(await session.request(Commands.setPin(pin)));
  }

  Future<void> setOtherParams({
    required bool manualAddContacts,
    int? telemetryMode,
    int? advertLocationPolicy,
    int? multiAcks,
  }) async {
    _expectOk(
      await session.request(
        Commands.setOtherParams(
          manualAddContacts: manualAddContacts,
          telemetryMode: telemetryMode,
          advertLocationPolicy: advertLocationPolicy,
          multiAcks: multiAcks,
        ),
      ),
    );
  }

  Future<void> setTuningParams({
    required int rxDelayMilli,
    required int airtimeFactorMilli,
  }) async {
    _expectOk(
      await session.request(
        Commands.setTuningParams(
          rxDelayMilli: rxDelayMilli,
          airtimeFactorMilli: airtimeFactorMilli,
        ),
      ),
    );
  }

  Future<TuningParams> getTuningParams() async {
    final frame = _require(
      await session.request(Commands.getTuningParams()),
      PacketCode.tuningParams,
      'TUNING_PARAMS',
    );
    return parseTuningParams(frame);
  }

  Future<Map<String, String>> getCustomVars() async {
    final frame = _require(
      await session.request(Commands.getCustomVars()),
      PacketCode.customVars,
      'CUSTOM_VARS',
    );
    return parseCustomVars(frame);
  }

  Future<void> setCustomVar(String nameValue) async {
    _expectOk(await session.request(Commands.setCustomVar(nameValue)));
  }

  Future<AdvertPath> getAdvertPath(List<int> pubkey) async {
    final frame = _require(
      await session.request(Commands.getAdvertPath(pubkey)),
      PacketCode.advertPath,
      'ADVERT_PATH',
    );
    return parseAdvertPath(frame);
  }

  Future<RadioStats> getStats(int statsType) async {
    final frame = _require(
      await session.request(Commands.getStats(statsType)),
      PacketCode.stats,
      'STATS',
    );
    return parseStats(frame);
  }

  Future<AutoAddConfig> getAutoAddConfig() async {
    final frame = _require(
      await session.request(Commands.getAutoAddConfig()),
      PacketCode.autoAddConfig,
      'AUTOADD_CONFIG',
    );
    return parseAutoAddConfig(frame);
  }

  Future<void> setAutoAddConfig(int configMask, int maxHops) async {
    _expectOk(
      await session.request(Commands.setAutoAddConfig(configMask, maxHops)),
    );
  }

  Future<List<RepeatFrequencyRange>> getAllowedRepeatFreq() async {
    final frame = _require(
      await session.request(Commands.getAllowedRepeatFreq()),
      PacketCode.allowedRepeatFreq,
      'ALLOWED_REPEAT_FREQ',
    );
    return parseAllowedRepeatFreq(frame);
  }

  Future<void> setPathHashMode(int mode) async {
    _expectOk(await session.request(Commands.setPathHashMode(mode)));
  }

  Future<FloodScope> getDefaultFloodScope() async {
    final frame = _require(
      await session.request(Commands.getDefaultFloodScope()),
      PacketCode.defaultFloodScope,
      'DEFAULT_FLOOD_SCOPE',
    );
    return parseDefaultFloodScope(frame);
  }

  Future<void> setDefaultFloodScope({String? name, List<int>? key}) async {
    _expectOk(
      await session.request(
        Commands.setDefaultFloodScope(name: name, key: key),
      ),
    );
  }

  Future<void> setFloodScopeKey({List<int>? key, bool unscoped = false}) async {
    _expectOk(
      await session.request(
        Commands.setFloodScopeKey(key: key, unscoped: unscoped),
      ),
    );
  }

  Future<Contact> getContactByKey(List<int> pubkey) async {
    final frame = await session.request(Commands.getContactByKey(pubkey));
    _throwIfError(frame);
    if (frame.type != PacketCode.contact) {
      throw MeshcoreProtocolException(
        'expected CONTACT (0x03), got 0x${frame.type.toRadixString(16)}',
      );
    }
    return parseContact(frame);
  }

  Future<void> addUpdateContact(
    Contact contact, {
    bool includeLastmod = true,
  }) async {
    _expectOk(
      await session.request(
        Commands.addUpdateContact(contact, includeLastmod: includeLastmod),
      ),
    );
  }

  Future<void> shareContact(List<int> pubkey) async {
    _expectOk(await session.request(Commands.shareContact(pubkey)));
  }

  Future<Uint8List> exportContact({List<int>? pubkey}) async {
    final frame = _require(
      await session.request(Commands.exportContact(pubkey: pubkey)),
      PacketCode.exportContact,
      'EXPORT_CONTACT',
    );
    return parseExportContact(frame);
  }

  Future<void> importContact(List<int> packet) async {
    _expectOk(await session.request(Commands.importContact(packet)));
  }

  Future<void> setChannel({
    required int index,
    required String name,
    required List<int> secret,
  }) async {
    _expectOk(
      await session.request(
        Commands.setChannel(index: index, name: name, secret: secret),
      ),
    );
  }

  /// `CMD_SEND_LOGIN` (0x1A). The reply is `SENT`; success or failure arrives
  /// later as a push.
  Future<SentInfo> sendLogin({
    required List<int> pubkey,
    required String password,
  }) async {
    final frame = _require(
      await session.request(
        Commands.sendLogin(pubkey: pubkey, password: password),
      ),
      PacketCode.msgSent,
      'SENT',
    );
    return parseSentInfo(frame);
  }

  Future<SentInfo> sendStatusReq(List<int> pubkey) async {
    final frame = _require(
      await session.request(Commands.sendStatusReq(pubkey)),
      PacketCode.msgSent,
      'SENT',
    );
    return parseSentInfo(frame);
  }

  /// True when the radio has a keep-alive connection to [pubkey].
  Future<bool> hasConnection(List<int> pubkey) async {
    final frame = await session.request(Commands.hasConnection(pubkey));
    if (frame.type == PacketCode.ok) return true;
    if (frame.type == PacketCode.error &&
        parseErrorCode(frame) == ErrorCode.notFound) {
      return false;
    }
    _throwIfError(frame);
    throw MeshcoreProtocolException(
      'expected OK or NOT_FOUND, got 0x${frame.type.toRadixString(16)}',
    );
  }

  Future<void> logout(List<int> pubkey) async {
    _expectOk(await session.request(Commands.logout(pubkey)));
  }

  /// `CMD_SEND_TRACE_PATH`: the reply is `SENT`, the result is `TRACE_DATA`.
  Future<SentInfo> sendTracePath({
    required int tag,
    required int authCode,
    required int flags,
    required List<int> path,
  }) async {
    final frame = _require(
      await session.request(
        Commands.sendTracePath(
          tag: tag,
          authCode: authCode,
          flags: flags,
          path: path,
        ),
      ),
      PacketCode.msgSent,
      'SENT',
    );
    return parseSentInfo(frame);
  }

  Future<SentInfo> sendBinaryReq({
    required List<int> pubkey,
    List<int> data = const <int>[],
  }) async {
    final frame = _require(
      await session.request(Commands.sendBinaryReq(pubkey: pubkey, data: data)),
      PacketCode.msgSent,
      'SENT',
    );
    return parseSentInfo(frame);
  }

  Future<SentInfo> sendAnonReq({
    required List<int> pubkey,
    required List<int> data,
  }) async {
    final frame = _require(
      await session.request(Commands.sendAnonReq(pubkey: pubkey, data: data)),
      PacketCode.msgSent,
      'SENT',
    );
    return parseSentInfo(frame);
  }

  Future<SentInfo> sendPathDiscoveryReq(List<int> pubkey) async {
    final frame = _require(
      await session.request(Commands.sendPathDiscoveryReq(pubkey)),
      PacketCode.msgSent,
      'SENT',
    );
    return parseSentInfo(frame);
  }

  Future<void> sendControlData(List<int> payload) async {
    _expectOk(await session.request(Commands.sendControlData(payload)));
  }

  /// Sends one zero-hop `DISCOVER_REQ` control payload
  /// (`buildDiscoveryRequest`) and resolves when the radio answers OK.
  ///
  /// The radio's OK only means the request was transmitted; replies arrive
  /// later as `PUSH_CODE_CONTROL_DATA` pushes and are matched by [tag].
  Future<void> sendDiscoveryRequest({
    required int tag,
    int typeFilter = discoveryTypeFilter,
    int since = 0,
  }) async {
    _expectOk(
      await session.request(
        Commands.sendDiscoveryRequest(
          tag: tag,
          typeFilter: typeFilter,
          since: since,
        ),
      ),
    );
  }

  Future<void> sendChannelData({
    required int channelIndex,
    required int pathLenEncoded,
    List<int> path = const <int>[],
    required int dataType,
    required List<int> payload,
  }) async {
    _expectOk(
      await session.request(
        Commands.sendChannelData(
          channelIndex: channelIndex,
          pathLenEncoded: pathLenEncoded,
          path: path,
          dataType: dataType,
          payload: payload,
        ),
      ),
    );
  }

  Future<void> sendRawData({
    required int pathLenEncoded,
    required List<int> path,
    required List<int> payload,
  }) async {
    _expectOk(
      await session.request(
        Commands.sendRawData(
          pathLenEncoded: pathLenEncoded,
          path: path,
          payload: payload,
        ),
      ),
    );
  }

  Future<void> sendRawPacket({
    required int priority,
    required List<int> packet,
  }) async {
    _expectOk(
      await session.request(
        Commands.sendRawPacket(priority: priority, packet: packet),
      ),
    );
  }

  /// The self form of `CMD_SEND_TELEMETRY_REQ` has no response frame: the
  /// answer is a `TELEMETRY_RESPONSE` push, so this only sends.
  Future<void> requestSelfTelemetry() =>
      session.sendOnly(Commands.sendTelemetryRequest());

  Future<SentInfo> requestTelemetry(List<int> pubkey) async {
    final frame = _require(
      await session.request(Commands.sendTelemetryRequest(pubkey: pubkey)),
      PacketCode.msgSent,
      'SENT',
    );
    return parseSentInfo(frame);
  }

  Future<int> signStart() async {
    final frame = _require(
      await session.request(Commands.signStart()),
      PacketCode.signStart,
      'SIGN_START',
    );
    return parseSignStart(frame);
  }

  Future<void> signData(List<int> data) async {
    _expectOk(await session.request(Commands.signData(data)));
  }

  Future<Uint8List> signFinish() async {
    final frame = _require(
      await session.request(Commands.signFinish()),
      PacketCode.signature,
      'SIGNATURE',
    );
    return parseSignature(frame);
  }

  /// Returns null when the firmware was built without key export.
  Future<Uint8List?> exportPrivateKey() async {
    final frame = await session.request(Commands.exportPrivateKey());
    _throwIfError(frame);
    if (frame.type == PacketCode.disabled) return null;
    if (frame.type != PacketCode.privateKey) {
      throw MeshcoreProtocolException(
        'expected PRIVATE_KEY (0x0E), got 0x${frame.type.toRadixString(16)}',
      );
    }
    return parsePrivateKey(frame);
  }

  /// Returns false when the firmware was built without key import.
  Future<bool> importPrivateKey(List<int> key) async {
    final frame = await session.request(Commands.importPrivateKey(key));
    _throwIfError(frame);
    if (frame.type == PacketCode.disabled) return false;
    _expectOk(frame);
    return true;
  }

  /// Sends the reboot command; the radio does not reply before restarting.
  Future<void> reboot() => session.sendOnly(Commands.reboot());

  /// Erases the radio and reboots it; the OK frame may never arrive.
  Future<void> factoryReset() => session.sendOnly(Commands.factoryReset());

  Frame _require(Frame frame, int type, String expected) {
    _throwIfError(frame);
    if (frame.type != type) {
      throw MeshcoreProtocolException(
        'expected $expected (0x${type.toRadixString(16)}), '
        'got 0x${frame.type.toRadixString(16)}',
      );
    }
    return frame;
  }

  void _throwIfError(Frame frame) {
    if (frame.type == PacketCode.error) {
      throw MeshcoreProtocolException(
        'radio answered with an error',
        errorCode: parseErrorCode(frame),
      );
    }
  }

  void _expectOk(Frame frame) {
    _throwIfError(frame);
    if (frame.type != PacketCode.ok) {
      throw MeshcoreProtocolException(
        'expected OK (0x00), got 0x${frame.type.toRadixString(16)}',
      );
    }
  }
}

/// Everything the connect sequence yields.
class HandshakeResult {
  const HandshakeResult({
    required this.self,
    required this.device,
    required this.contacts,
    required this.channels,
    required this.messages,
  });

  final SelfInfo self;
  final DeviceInfo device;
  final List<Contact> contacts;
  final List<ChannelInfo> channels;
  final List<ReceivedMessage> messages;
}
