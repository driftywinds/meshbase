import 'dart:async';

/// Companion v1.19.0 CMD_SEND_TXT_MSG and CMD_SEND_CHANNEL_TXT_MSG
/// (MyMesh.cpp) carry whole Unix seconds. Equal texts for one recipient
/// would otherwise be indistinguishable. Called only by the outbox drain.
class SendClock {
  SendClock({DateTime Function()? now, Future<void> Function(Duration)? wait})
    : _now = now ?? DateTime.now,
      _wait = wait ?? Future<void>.delayed;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _wait;
  int? _second;
  final _sent = <(String, String)>{};

  Future<int> reserve(String threadKey, String text) async {
    while (true) {
      final millis = _now().millisecondsSinceEpoch;
      final second = millis ~/ Duration.millisecondsPerSecond;
      if (_second != second) {
        _second = second;
        _sent.clear();
      }
      if (_sent.add((threadKey, text))) return second;
      await _wait(
        Duration(
          milliseconds:
              Duration.millisecondsPerSecond -
              millis % Duration.millisecondsPerSecond,
        ),
      );
    }
  }
}
