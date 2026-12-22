import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../core/location/device_location.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import 'coverage_heatmap.dart';

class CoverageLog {
  final rows = <Map<String, Object>>[];
  bool record(Position fix, DateTime heard, LogRxReceived rx) {
    // Freshness guard for phone location only, never a radio timeout.
    final age = heard.difference(fix.timestamp);
    if (age.isNegative ||
        age > const Duration(seconds: 30) ||
        fix.latitude.abs() > 85.05112878 ||
        fix.longitude.abs() > 180 ||
        !fix.accuracy.isFinite ||
        fix.accuracy < 0 ||
        !fix.latitude.isFinite ||
        !fix.longitude.isFinite ||
        rows.length >= 500)
      return false;
    rows.add({
      'lat': fix.latitude,
      'lon': fix.longitude,
      'accuracy': fix.accuracy,
      'fix': fix.timestamp.millisecondsSinceEpoch,
      'heard': heard.millisecondsSinceEpoch,
      'snr': rx.push.snr,
      'rssi': rx.push.rssi,
    });
    return true;
  }

  Future<void> save(Database db) async {
    final batch = db.batch();
    for (final row in rows) {
      batch.insert('coverage', {'session': rows.first['heard'], ...row});
    }
    await batch.commit(noResult: true);
  }

  static Future<void> prepare(Database db) => db.execute(
    'CREATE TABLE IF NOT EXISTS coverage(session INTEGER,lat REAL,lon REAL,accuracy REAL,fix INTEGER,heard INTEGER,snr REAL,rssi INTEGER)',
  );
  static Future<List<Map<String, Object?>>> sessions(Database db) =>
      db.rawQuery(
        'SELECT session,count(*) AS samples FROM coverage GROUP BY session ORDER BY session DESC',
      );
  static Future<List<Map<String, Object?>>> samples(Database db, int id) => db
      .query('coverage', where: 'session=?', whereArgs: [id], orderBy: 'heard');
  static Future<void> delete(Database db, int id) =>
      db.delete('coverage', where: 'session=?', whereArgs: [id]);
}

class CoveragePage extends StatefulWidget {
  const CoveragePage({
    required this.db,
    required this.events,
    this.backdrop,
    super.key,
  });
  final CoverageBackdrop? backdrop;
  final Database db;
  final Stream<RadioEvent>? events;
  @override
  State<CoveragePage> createState() => _CoveragePageState();
}

class _CoveragePageState extends State<CoveragePage>
    with WidgetsBindingObserver {
  late Future<List<Map<String, Object?>>> sessions = _load();
  Future<List<Map<String, Object?>>> _load() async {
    await CoverageLog.prepare(widget.db);
    return CoverageLog.sessions(widget.db);
  }

  final log = CoverageLog();
  StreamSubscription<Position>? gps;
  StreamSubscription<RadioEvent>? radio;
  Position? fix;
  String? issue;
  bool busy = false;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && radio != null) _finish();
  }

  void _stop() {
    generation++;
    unawaited(gps?.cancel());
    gps = null;
    unawaited(radio?.cancel());
    radio = null;
    fix = null;
  }

  void _finish([String? reason]) {
    _stop();
    if (mounted) setState(() => issue = reason);
  }

  Future<void> _start() async {
    setState(() {
      busy = true;
      issue = null;
    });
    final result = await const GeolocatorDeviceLocationService().current();
    if (!mounted) return;
    setState(() => busy = false);
    if (result is! DeviceLocationFix ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      _finish(strings.coverageNoForegroundPhoneLocationCheckPermissions);
      return;
    }
    final current = ++generation;
    try {
      gps = Geolocator.getPositionStream().listen(
        (p) {
          if (generation == current) setState(() => fix = p);
        },
        onError: (Object e) {
          if (generation == current)
            _finish(strings.coverageLocationUpdatesStopped);
        },
        onDone: () {
          if (generation == current)
            _finish(strings.coverageLocationUpdatesStopped);
        },
      );
      radio = widget.events!.listen(
        (event) {
          if (generation != current || event is! LogRxReceived || fix == null)
            return;
          if (log.record(fix!, DateTime.now(), event)) setState(() {});
          if (log.rows.length >= 500)
            _finish(strings.coverageSessionFullSaveToBeginAnother);
        },
        onDone: () {
          if (generation == current) _finish(strings.coverageRadioStreamClosed);
        },
      );
    } on Object {
      _finish(strings.coverageUnableToStartLocationUpdates);
    }
  }

  Future<void> _write(Future<void> Function() task) async {
    setState(() => busy = true);
    try {
      await task();
      if (mounted) setState(() => sessions = _load());
    } on Object {
      if (mounted)
        setState(() => issue = strings.coverageCouldNotUpdateSavedCoverage);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Scaffold(
      appBar: AppBar(
        title: AdaptiveTitle(strings.coverageCoverageSessions),
        actions: const [ManualHelpButton(ManualTopic.coverage)],
      ),
      body: SafeArea(
        child: FutureBuilder(
          future: sessions,
          builder: (context, snapshot) {
            if (snapshot.hasError)
              return Center(
                child: Text(strings.coverageSessionStorageUnavailable),
              );
            if (!snapshot.hasData)
              return const Center(child: CircularProgressIndicator());
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(strings.coverageKeepThisPageOpenToMatch),
                const SizedBox(height: 16),
                if (issue != null) ...[
                  Text(issue!),
                  const SizedBox(height: MeshbaseSpace.lg),
                ],
                if (busy) ...[
                  const LinearProgressIndicator(),
                  const SizedBox(height: MeshbaseSpace.lg),
                ],
                if (radio != null) ...[
                  Text(
                    strings.coverageRecordingSamples(log.rows.length),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    fix == null
                        ? strings.coverageWaitingForGPSUpdates
                        : strings.coverageWaitingForPacketLogsWithA,
                  ),
                  const SizedBox(height: MeshbaseSpace.lg),
                  FilledButton.icon(
                    onPressed: () => _finish(),
                    icon: const Icon(Icons.stop),
                    label: Text(strings.coverageStopRecording),
                  ),
                ] else if (log.rows.isNotEmpty) ...[
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () => _write(() async {
                            await log.save(widget.db);
                            log.rows.clear();
                          }),
                    child: Text(
                      strings.coverageSaveSamplesOnPhone(log.rows.length),
                    ),
                  ),
                  const SizedBox(height: MeshbaseSpace.md),
                  TextButton(
                    onPressed: busy ? null : () => setState(log.rows.clear),
                    child: Text(strings.coverageDiscard),
                  ),
                ] else if (widget.events == null)
                  Text(strings.coverageConnectARadioToRecord)
                else
                  FilledButton(
                    onPressed: busy ? null : _start,
                    child: Text(strings.coverageStartRecording),
                  ),
                const Divider(height: 36),
                if (snapshot.requireData.isEmpty)
                  Text(strings.coverageNoSavedSessions),
                if (snapshot.requireData.isNotEmpty) ...[
                  OutlinedButton.icon(
                    icon: const Icon(Icons.grid_on),
                    label: Text(strings.coverageHeatmapCoverageHeatmap),
                    onPressed: busy || radio != null
                        ? null
                        : () => Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => CoverageHeatmap(
                                sessions: [
                                  for (final row in snapshot.requireData)
                                    row['session'] as int,
                                ],
                                load: (id) async => coverageGrid(
                                  await CoverageLog.samples(widget.db, id),
                                ),
                                backdrop: widget.backdrop,
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(height: MeshbaseSpace.md),
                ],
                for (final row in snapshot.requireData)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      DateTime.fromMillisecondsSinceEpoch(row['session'] as int)
                          .toString(),
                    ),
                    subtitle: Text(
                      strings.coverageObservationsShowOnMap(
                        row['samples'].toString(),
                      ),
                    ),
                    onTap: busy || radio != null || log.rows.isNotEmpty
                        ? null
                        : () => Navigator.pop(context, row['session']),
                    trailing: IconButton(
                      tooltip: strings.coverageDeleteSession,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: busy || radio != null
                          ? null
                          : () async {
                              final yes = await showDialog<bool>(
                                context: context,
                                builder: (c) => AlertDialog(
                                  title: Text(strings.coverageDeleteSession2),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(c),
                                      child: Text(strings.cancelAction),
                                    ),
                                    TextButton(
                                      onPressed: () => Navigator.pop(c, true),
                                      child: Text(strings.coverageDelete),
                                    ),
                                  ],
                                ),
                              );
                              if (yes == true && mounted)
                                await _write(
                                  () => CoverageLog.delete(
                                    widget.db,
                                    row['session'] as int,
                                  ),
                                );
                            },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
