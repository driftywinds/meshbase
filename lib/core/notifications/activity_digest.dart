import '../app_store.dart';
import '../notifications.dart';
import '../strings.dart';
import 'alert_rules.dart';

/// Phone-local calendar days. Calendar arithmetic handles DST boundaries.
class DigestPeriod {
  DigestPeriod(this.start, this.end, this.weekly);
  final DateTime start, end;
  final bool weekly;
  String get id => weekly ? 'week' : 'day';
  factory DigestPeriod.previous(DateTime now, {required bool weekly}) {
    final end = DateTime(
      now.year,
      now.month,
      now.day - (weekly ? now.weekday - DateTime.monday : 0),
    );
    return DigestPeriod(
      DateTime(end.year, end.month, end.day - (weekly ? 7 : 1)),
      end,
      weekly,
    );
  }
}

/// No alarm service. Check at boot, foreground return and the next local
/// reporting hour while the engine runs. Only the latest period can post.
class ActivityDigest {
  bool _busy = false;
  DateTime next(DateTime now, AlertRules rules) {
    final hour = rules.quiet(now) ? rules.end : 9;
    final today = DateTime(now.year, now.month, now.day, hour);
    return today.isAfter(now)
        ? today
        : DateTime(now.year, now.month, now.day + 1, hour);
  }

  Future<void> check({
    required AppStore store,
    required AlertRules rules,
    required DateTime now,
    required bool Function(String) muted,
    required bool Function() active,
  }) async {
    if (_busy || now.hour < 9 || rules.quiet(now) || rules.digest == 'off')
      return;
    _busy = true;
    try {
      final period = DigestPeriod.previous(now, weekly: rules.digest == 'week');
      final counts = await store.claimDigest(
        period.id,
        period.start,
        period.end,
        muted,
      );
      if (counts == null || !active()) return;
      final (incoming, acknowledged) = counts;
      if (incoming == 0 && acknowledged == 0) return;
      await ChatNotifications.show(
        threadKey: 'alert:digest',
        title: period.weekly
            ? strings.activityDigestLastWeekSMeshActivity
            : strings.activityDigestYesterdaySMeshActivity,
        body: strings.activityDigestReceivedDirectMessagesAcknowledged(
          incoming,
          acknowledged,
        ),
      );
    } finally {
      _busy = false;
    }
  }
}
