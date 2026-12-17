import 'dart:typed_data';

/// Host-protocol framing for a MeshCore companion radio.
///
/// Every constant here is transcribed from the companion firmware, pinned at
/// `meshcore-dev/MeshCore` firmware v1.19.0 (protocol code 14). See AGENTS.md,
/// "Evidence, not assumption": nothing in this package may be guessed.
///
/// A host frame is one type byte followed by a payload. Integers inside
/// payloads are little-endian; strings are UTF-8.
const int maxFrameSize = 176;

/// Largest message text in bytes.
///
/// Source: `src/helpers/BaseChatMesh.h` — `#define MAX_TEXT_LEN
/// (10*CIPHER_BLOCK_SIZE)` with `CIPHER_BLOCK_SIZE 16`, so 160 bytes. The
/// protocol document's "133 characters" guidance has no matching `#define` and
/// counts the `<sender name>: ` prefix; the firmware limit is the 160 below.
const int maxTextLength = 160;

/// Largest plain direct-message text that survives companion BLE delivery.
///
/// The radio's air limit is [maxTextLength], but the receiver's V3 contact
/// message push is a host frame with a 16-byte header before the text:
/// 4-byte V3 prefix + 6-byte sender pubkey prefix + path length + text type +
/// 4-byte timestamp (`examples/companion_radio/MyMesh.cpp:427-454` at
/// `companion-v1.19.0`). The ESP32 companion caps its BLE MTU at
/// `MAX_FRAME_SIZE` (176) in `src/helpers/esp32/SerialBLEInterface.cpp:29`;
/// one ATT notification carries at most MTU − 3 = 173 payload bytes, so
/// 173 − 16 = 157 text bytes. A longer direct message is accepted by the
/// sender's radio and sent over the air, but the recipient's BLE notification
/// is truncated by the stack (observed as exactly the last 3 bytes missing for
/// a 160-byte message). This is why the composer must not use [maxTextLength]
/// as its direct-message budget.
const int maxDirectTextBytes = 157;

/// Command opcodes the host can send.
///
/// Source: `examples/companion_radio/MyMesh.cpp` (`CMD_APP_START` onwards).
/// Only the opcodes implemented so far are listed; add one together with the
/// frame that uses it and a golden-byte test.
abstract final class Command {
  /// Opens the session. The second byte is the app's target protocol version.
  static const int appStart = 1;

  /// Sends a text message to a contact, keyed by a public-key prefix.
  static const int sendTextMessage = 2;

  /// Sends a text message to a channel.
  static const int sendChannelTextMessage = 3;

  /// Lists stored contacts.
  static const int getContacts = 4;

  /// Returns device information, including firmware version and limits.
  static const int deviceQuery = 22;

  /// Returns the radio's clock.
  static const int getDeviceTime = 5;

  /// Sets the radio's clock.
  static const int setDeviceTime = 6;

  /// Sends an advert for this node; optional second byte 1 means flood.
  static const int sendSelfAdvert = 7;

  /// Sets the advertised node name (up to 31 bytes).
  static const int setAdvertName = 8;

  /// Adds or updates a contact in the radio's contact table.
  static const int addUpdateContact = 9;

  /// Requests the next queued inbound message.
  static const int syncNextMessage = 10;

  /// Sets frequency, bandwidth, spreading factor, coding rate and repeat.
  static const int setRadioParams = 11;

  /// Sets TX power in dBm.
  static const int setTxPower = 12;

  /// Resets a contact's path to unknown (flood).
  static const int resetPath = 13;

  /// Sets the node's advertised latitude and longitude.
  static const int setAdvertLatLon = 14;

  /// Removes a contact.
  static const int removeContact = 15;

  /// Re-sends a contact's stored advert zero-hop.
  static const int shareContact = 16;

  /// Exports the node's own or a contact's advert packet.
  static const int exportContact = 17;

  /// Imports an advert packet as a contact.
  static const int importContact = 18;

  /// Reboots the radio.
  static const int reboot = 19;

  /// Returns battery voltage and storage use.
  static const int getBattery = 20;

  /// Sets the tuning parameters (rx delay, airtime factor).
  static const int setTuningParams = 21;

  /// Exports the private key.
  static const int exportPrivateKey = 23;

  /// Imports a private key.
  static const int importPrivateKey = 24;

  /// Logs in to a room server.
  static const int sendLogin = 26;

  /// Requests status from a contact.
  static const int sendStatusReq = 27;

  /// Checks whether a keep-alive connection exists.
  static const int hasConnection = 28;

  /// Closes a room server login.
  static const int logout = 29;

  /// Looks a contact up by its full public key.
  static const int getContactByKey = 30;

  /// Reads one channel slot.
  static const int getChannel = 31;

  /// Creates or updates one channel slot.
  static const int setChannel = 32;

  /// Sets the BLE PIN stored in preferences.
  static const int setPin = 37;

  /// Sets manual-add, telemetry mode, advert location policy and multi-acks.
  static const int setOtherParams = 38;

  /// Sends an application raw packet to a known path.
  static const int sendRawData = 25;

  /// Starts an Ed25519 signing session.
  static const int signStart = 33;

  /// Appends data to the signing session.
  static const int signData = 34;

  /// Finishes the signing session and returns the signature.
  static const int signFinish = 35;

  /// Sends a trace packet along a path.
  static const int sendTracePath = 36;

  /// Sends an opaque binary request to a contact.
  static const int sendBinaryReq = 50;

  /// Floods a path-discovery request for a contact.
  static const int sendPathDiscoveryReq = 52;

  /// Sets or clears the session flood-scope key, or sends unscoped.
  static const int setFloodScopeKey = 54;

  /// Sends a control payload (first byte has bit 7 set).
  static const int sendControlData = 55;

  /// Sends an anonymous request to a contact.
  static const int sendAnonReq = 57;

  /// Sends a channel data datagram.
  static const int sendChannelData = 62;

  /// Sends a raw MESH packet.
  static const int sendRawPacket = 65;

  /// Requests telemetry, from self or from a contact.
  static const int sendTelemetryRequest = 39;

  /// Lists custom sensor variables.
  static const int getCustomVars = 40;

  /// Sets a custom sensor variable as `name:value`.
  static const int setCustomVar = 41;

  /// Reads the cached advert path for a public key.
  static const int getAdvertPath = 42;

  /// Reads the tuning parameters.
  static const int getTuningParams = 43;

  /// Factory-resets the radio.
  static const int factoryReset = 51;

  /// Reads device statistics (0 core, 1 radio, 2 packets).
  static const int getStats = 56;

  /// Sets the auto-add config mask and max hops.
  static const int setAutoAddConfig = 58;

  /// Reads the auto-add config.
  static const int getAutoAddConfig = 59;

  /// Reads the allowed repeat frequency ranges.
  static const int getAllowedRepeatFreq = 60;

  /// Sets the path hash mode.
  static const int setPathHashMode = 61;

  /// Sets the default flood scope.
  static const int setDefaultFloodScope = 63;

  /// Reads the default flood scope.
  static const int getDefaultFloodScope = 64;

  /// Runs a CLI command on the radio.
  static const int runCliCommand = 66;
}

/// Splits the host type space by firmware range.
///
/// Source: `examples/companion_radio/MyMesh.cpp` — responses `RESP_CODE_*` are
/// `0x00–0x1D`, and pushes `PUSH_CODE_*` are `0x80–0x90`. A type outside both
/// ranges is not something the firmware is known to send.
abstract final class FrameKind {
  static bool isResponse(int type) => type >= 0x00 && type <= 0x1D;
  static bool isPush(int type) => type >= 0x80;
}

/// One host frame: a type byte and its payload.
///
/// Construction validates the two firmware limits that apply to every frame, so
/// an oversize frame fails at the call site rather than silently on the air.
final class Frame {
  /// Creates a frame, copying [payload].
  ///
  /// Throws [ArgumentError] when the type does not fit in a byte or when the
  /// encoded frame would exceed [maxFrameSize].
  Frame(this.type, [List<int> payload = const <int>[]])
    : payload = Uint8List.fromList(payload) {
    if (type < 0 || type > 0xFF) {
      throw ArgumentError.value(type, 'type', 'must fit in a single byte');
    }
    if (this.payload.length + 1 > maxFrameSize) {
      throw ArgumentError.value(
        this.payload.length,
        'payload',
        'a host frame is at most $maxFrameSize bytes including the type byte',
      );
    }
  }

  /// Decodes exactly one frame from [bytes].
  ///
  /// Throws [FormatException] when [bytes] is empty or longer than
  /// [maxFrameSize]. BLE delivers one frame per notification, so a caller that
  /// has more bytes than this is holding a framing bug, not a fragmented frame.
  factory Frame.decode(List<int> bytes) {
    if (bytes.isEmpty) {
      throw const FormatException('a host frame needs at least a type byte');
    }
    if (bytes.length > maxFrameSize) {
      throw FormatException(
        'frame of ${bytes.length} bytes exceeds the $maxFrameSize byte limit',
      );
    }
    return Frame(bytes.first, bytes.sublist(1));
  }

  /// The command or response code: the first byte of the frame.
  final int type;

  /// The bytes after the type byte. Never shares memory with caller input.
  final Uint8List payload;

  /// The exact bytes to write to the transport.
  Uint8List encode() => Uint8List.fromList(<int>[type, ...payload]);

  @override
  bool operator ==(Object other) =>
      other is Frame && other.type == type && _equal(other.payload, payload);

  @override
  int get hashCode => Object.hash(type, Object.hashAll(payload));

  @override
  String toString() =>
      'Frame(type: 0x${type.toRadixString(16)}, '
      'payload: ${payload.length} bytes)';
}

bool _equal(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
