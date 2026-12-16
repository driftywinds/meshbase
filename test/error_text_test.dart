import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/error_text.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

void main() {
  test('raw exceptions become plain sentences with a next step', () {
    expect(
      describeError(TimeoutException('slow')),
      'The radio did not answer. Move closer and try again.',
    );
    expect(
      describeError(StateError('No radio connected')),
      'Connect a radio first.',
    );
    expect(
      describeError(StateError('Unknown contact abc')),
      'That node or channel is no longer on the radio.',
    );
    expect(describeError(StateError('anything else')), contains('Try again'));
    expect(
      describeError(
        const MeshcoreProtocolException(
          'radio answered with an error',
          errorCode: ErrorCode.unsupportedCommand,
        ),
      ),
      "This radio's firmware does not support this.",
    );
  });
}
