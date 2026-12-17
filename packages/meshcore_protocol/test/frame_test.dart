import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:test/test.dart';

void main() {
  group('firmware constants', () {
    // Pinned from source; if the firmware pin moves, these move with it.
    test('a host frame is at most 176 bytes including its type byte', () {
      expect(maxFrameSize, 176);
    });

    test('message text is at most 160 bytes', () {
      expect(maxTextLength, 160);
    });

    test('direct text fits one BLE notification after the V3 header', () {
      // MAX_FRAME_SIZE (176) - ATT header (3) - V3 contact header (16).
      expect(maxDirectTextBytes, maxFrameSize - 3 - 16);
      expect(maxDirectTextBytes, 157);
    });

    test('device query keeps the firmware opcode', () {
      expect(Command.deviceQuery, 22);
    });
  });

  group('Frame', () {
    test('encodes type byte then payload', () {
      final frame = Frame(Command.deviceQuery, <int>[3]);
      expect(frame.encode(), <int>[0x16, 0x03]);
    });

    test('round-trips through decode', () {
      final frame = Frame(Command.getContacts, <int>[0xAA, 0xBB, 0xCC]);
      expect(Frame.decode(frame.encode()), frame);
    });

    test('accepts a frame of exactly the maximum size', () {
      final frame = Frame(
        Command.appStart,
        List<int>.filled(maxFrameSize - 1, 0),
      );
      expect(frame.encode().length, maxFrameSize);
    });

    test('rejects a payload that would overflow the frame', () {
      expect(
        () => Frame(Command.appStart, List<int>.filled(maxFrameSize, 0)),
        throwsArgumentError,
      );
    });

    test('rejects a type byte that does not fit', () {
      expect(() => Frame(0x100), throwsArgumentError);
    });

    test('rejects decoding an empty buffer', () {
      expect(() => Frame.decode(const <int>[]), throwsFormatException);
    });

    test('rejects decoding an oversized buffer', () {
      expect(
        () => Frame.decode(List<int>.filled(maxFrameSize + 1, 0)),
        throwsFormatException,
      );
    });

    test('copies the payload so callers cannot mutate a frame', () {
      final source = <int>[1, 2, 3];
      final frame = Frame(Command.appStart, source);
      source[0] = 99;
      expect(frame.payload, <int>[1, 2, 3]);
    });

    test('compares by value, not identity', () {
      expect(
        Frame(Command.appStart, <int>[1]),
        Frame(Command.appStart, <int>[1]),
      );
      expect(
        Frame(Command.appStart, <int>[1]),
        isNot(Frame(Command.appStart, <int>[2])),
      );
    });
  });
}
