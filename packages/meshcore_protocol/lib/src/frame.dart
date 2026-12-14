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

  /// Requests the next queued inbound message.
  static const int syncNextMessage = 10;

  /// Returns battery voltage and storage use.
  static const int getBattery = 20;

  /// Reads one channel slot.
  static const int getChannel = 31;

  /// Creates or updates one channel slot.
  static const int setChannel = 32;
}

/// Splits the host type space by firmware range.
///
/// Source: `examples/companion_radio/MyMesh.cpp` — responses `RESP_CODE_*` are
/// `0x00–0x1D`, and pushes `PUSH_CODE_*` are `0x80–0x90`. A type outside both
/// ranges is not something the firmware is known to send.
abstract final class FrameKind {
  static bool isResponse(int type) => type >= 0x00 && type <= 0x1D;
  static bool isPush(int type) => type >= 0x80 && type <= 0x90;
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
