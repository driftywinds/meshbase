import 'commands.dart';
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
  Future<HandshakeResult> handshake({String appName = 'meshbase'}) async {
    final self = await appStart(appName: appName);
    final device = await deviceQuery();
    // The radio's clock never moves backwards; setting it to "now" is safe
    // and keeps message timestamps honest.
    await setDeviceTime(DateTime.now().millisecondsSinceEpoch ~/ 1000);
    final contacts = await getContacts();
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
  Future<List<Contact>> getContacts({int? since}) async {
    final start = await session.request(Commands.getContacts(since: since));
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
  }

  /// Sends a direct message. The radio answers `SENT` with the expected ACK
  /// and the timeout it suggests; the confirmation arrives later as a push.
  Future<SentInfo> sendText({
    required List<int> pubkeyPrefix,
    required String text,
    required int timestamp,
    int attempt = 0,
  }) async {
    final frame = await session.request(
      Commands.sendTextMessage(
        pubkeyPrefix: pubkeyPrefix,
        text: text,
        timestamp: timestamp,
        attempt: attempt,
      ),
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
  }) async {
    _expectOk(
      await session.request(
        Commands.sendChannelTextMessage(
          channelIndex: channelIndex,
          text: text,
          timestamp: timestamp,
        ),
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
    while (true) {
      final frame = await session.request(Commands.syncNextMessage());
      _throwIfError(frame);
      if (frame.type == PacketCode.noMoreMsgs) break;
      final message = parseReceivedMessage(frame);
      if (message == null) {
        throw MeshcoreProtocolException(
          'unexpected frame 0x${frame.type.toRadixString(16)} while draining',
        );
      }
      messages.add(message);
    }
    return messages;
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
    return String.fromCharCodes(frame.payload);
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
