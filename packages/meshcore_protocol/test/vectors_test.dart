import 'dart:convert';
import 'dart:io';

import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:test/test.dart';

/// Golden vectors are the contract between this package and the firmware.
///
/// Each file is a small JSON object: `name`, `source` (where the bytes came
/// from — firmware file and line, or a capture from hardware) and `frame_hex`.
/// A vector is never edited to make a test pass; if the firmware changes, the
/// vector and the `source` change together.
void main() {
  test('the device query vector matches the firmware encoding', () {
    final file = File('test/vectors/device_query.json');
    final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;

    expect(json['name'], isA<String>());
    expect(json['source'], contains('MyMesh.cpp'));

    final expected = (json['frame_hex'] as String)
        .split(' ')
        .map((hex) => int.parse(hex, radix: 16))
        .toList();

    expect(Frame(Command.deviceQuery, <int>[3]).encode(), expected);
  });
}
