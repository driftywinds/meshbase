import 'chat_message.dart';

/// Phone-local evidence for a single conversation. The thresholds are UI
/// safeguards against small, stale or burst-only samples, not radio limits.
class AckEstimate {
  const AckEstimate({
    required this.parts,
    required this.acks,
    required this.span,
    required this.age,
  });

  static const window = Duration(days: 7);
  static const minimumParts = 10;
  static const minimumSpan = Duration(hours: 24);
  static const maximumAge = Duration(hours: 72);

  final int parts, acks;
  final Duration span;
  final Duration? age;

  /// Add-one smoothing avoids certainty at either extreme.
  double? get probability {
    final latest = age;
    if (parts < minimumParts ||
        span < minimumSpan ||
        latest == null ||
        latest.isNegative ||
        latest > maximumAge)
      return null;
    return (acks + 1) / (parts + 2);
  }
}

/// A snapshot of the phone's history, independent of thread pagination.
class MeshInsights {
  MeshInsights({this.estimate});
  final AckEstimate? estimate;

  int received = 0,
      previousReceived = 0,
      acknowledged = 0,
      submitted = 0,
      retried = 0,
      retryAcks = 0,
      pending = 0;
  DateTime? lastReceipt;
  int unconfirmed = 0;

  /// A shared observation window for incoming chat and advert activity.
  bool receivedInLastDay(DateTime now) {
    final latest = lastReceipt;
    if (latest == null) return false;
    final age = now.difference(latest);
    return !age.isNegative && age < const Duration(days: 1);
  }

  final _times = <int>[];
  final hourly = List<int>.filled(24, 0);
  int get timed => _times.length;
  double? get medianMs {
    if (_times.isEmpty) return null;
    final sorted = [..._times]..sort();
    return (sorted[(sorted.length - 1) ~/ 2] + sorted[sorted.length ~/ 2]) / 2;
  }

  void record({
    required DateTime at,
    required DateTime now,
    required bool outgoing,
    required bool direct,
    required MessageStatus? status,
    required int attempt,
    int? tripMs,
  }) {
    final age = now.difference(at);
    if (age.isNegative || age >= const Duration(days: 14)) return;
    if (age >= const Duration(days: 7)) {
      if (!outgoing) previousReceived++;
      return;
    }
    if (!outgoing) {
      received++;
      hourly[at.toLocal().hour]++;
      if (lastReceipt == null || at.isAfter(lastReceipt!)) lastReceipt = at;
      return;
    }
    if (!direct || status == null) return;
    if (status == MessageStatus.sending || status == MessageStatus.queued) {
      pending++;
      return;
    }
    // Include final outcomes per locally submitted part. The radio cannot
    // prove delivery for every message or attribute an ACK to a retry.
    if (!const {
      MessageStatus.acknowledged,
      MessageStatus.failed,
      MessageStatus.sent,
      MessageStatus.unconfirmed,
    }.contains(status))
      return;
    submitted++;
    if (status == MessageStatus.unconfirmed) unconfirmed++;
    if (attempt > 0) retried++;
    if (status != MessageStatus.acknowledged) return;
    acknowledged++;
    if (attempt > 0) retryAcks++;
    if (tripMs != null && tripMs >= 0) _times.add(tripMs);
  }
}
