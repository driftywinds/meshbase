import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/location/device_location.dart';
import '../../core/radio/radio_controller.dart';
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
      _finish('No foreground phone location. Check permissions and try again.');
      return;
    }
    final current = ++generation;
    try {
      gps = Geolocator.getPositionStream().listen(
        (p) {
          if (generation == current) setState(() => fix = p);
        },
        onError: (Object e) {
          if (generation == current) _finish('Location updates stopped.');
        },
        onDone: () {
          if (generation == current) _finish('Location updates stopped.');
        },
      );
      radio = widget.events!.listen(
        (event) {
          if (generation != current || event is! LogRxReceived || fix == null)
            return;
          if (log.record(fix!, DateTime.now(), event)) setState(() {});
          if (log.rows.length >= 500)
            _finish('Session full. Save to begin another.');
        },
        onDone: () {
          if (generation == current) _finish('Radio stream closed.');
        },
      );
    } on Object {
      _finish('Unable to start location updates.');
    }
  }

  Future<void> _write(Future<void> Function() task) async {
    setState(() => busy = true);
    try {
      await task();
      if (mounted) setState(() => sessions = _load());
    } on Object {
      if (mounted) setState(() => issue = 'Could not update saved coverage.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Coverage sessions')),
    body: SafeArea(
      child: FutureBuilder(
        future: sessions,
        builder: (context, snapshot) {
          if (snapshot.hasError)
            return const Center(child: Text('Session storage unavailable.'));
          if (!snapshot.hasData)
            return const Center(child: CircularProgressIndicator());
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Keep this page open to match received radio packet logs with recent phone GPS fixes. Records time, accuracy, signal and phone position only. Up to 500 samples. Leaving discards unsaved points.',
              ),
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
                  'Recording · ${log.rows.length} samples',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  fix == null ? 'Waiting for GPS updates' : 'Waiting for packet logs with a fix less than 30 seconds old',
                ),
                const SizedBox(height: MeshbaseSpace.lg),
                FilledButton.icon(
                  onPressed: () => _finish(),
                  icon: const Icon(Icons.stop),
                  label: const Text('Stop recording'),
                ),
              ] else if (log.rows.isNotEmpty) ...[
                FilledButton(
                  onPressed: busy
                      ? null
                      : () => _write(() async {
                          await log.save(widget.db);
                          log.rows.clear();
                        }),
                  child: Text('Save ${log.rows.length} samples on phone'),
                ),
                const SizedBox(height: MeshbaseSpace.md),
                TextButton(
                  onPressed: busy ? null : () => setState(log.rows.clear),
                  child: const Text('Discard'),
                ),
              ] else if (widget.events == null)
                const Text('Connect a radio to record.')
              else
                FilledButton(
                  onPressed: busy ? null : _start,
                  child: const Text('Start recording'),
                ),
              const Divider(height: 36),
              if (snapshot.requireData.isEmpty) const Text('No saved sessions'),
              if (snapshot.requireData.isNotEmpty) ...[
                OutlinedButton.icon(
                  icon: const Icon(Icons.grid_on),
                  label: const Text('Coverage heatmap'),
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
                    '${row['samples']} observations · Show on map',
                  ),
                  onTap: busy || radio != null || log.rows.isNotEmpty
                      ? null
                      : () => Navigator.pop(context, row['session']),
                  trailing: IconButton(
                    tooltip: 'Delete session',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: busy || radio != null
                        ? null
                        : () async {
                            final yes = await showDialog<bool>(
                              context: context,
                              builder: (c) => AlertDialog(
                                title: const Text('Delete session?'),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(c),
                                    child: const Text('Cancel'),
                                  ),
                                  TextButton(
                                    onPressed: () => Navigator.pop(c, true),
                                    child: const Text('Delete'),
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
