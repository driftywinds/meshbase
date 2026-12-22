import 'dart:convert';

import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:sqflite/sqflite.dart';

import '../../app/widgets/adaptive_title.dart';
import '../../core/app_model.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import 'map_markers.dart';

typedef TraceHop = ({String label, LatLng? point});

class FieldTrace {
  const FieldTrace(this.name, this.when, this.hashes, this.snrs, this.finalSnr);
  final String name;
  final DateTime when;
  final List<String> hashes;
  final List<double> snrs;
  final double finalSnr;

  static Future<void> prepare(Database db) => db.execute(
    'CREATE TABLE IF NOT EXISTS traces(id INTEGER PRIMARY KEY AUTOINCREMENT,radio TEXT,name TEXT,observed INTEGER,hashes TEXT,snrs TEXT,last REAL)',
  );
  static Future<void> save(
    Database db,
    String radio,
    String name,
    TraceData data,
  ) async {
    await prepare(db);
    final hashes = [
      for (var i = 0; i < data.hopCount; i++)
        hexOf(
          data.pathHashes.sublist(i * data.hashSize, (i + 1) * data.hashSize),
        ),
    ];
    await db.transaction((txn) async {
      await txn.insert('traces', {
        'radio': radio,
        'name': name,
        'observed': DateTime.now().millisecondsSinceEpoch,
        'hashes': jsonEncode(hashes),
        'snrs': jsonEncode(data.hopSnrs),
        'last': data.snrToNode,
      });
      await txn.rawDelete(
        'DELETE FROM traces WHERE radio=? AND id NOT IN (SELECT id FROM traces WHERE radio=? ORDER BY id DESC LIMIT 30)',
        [radio, radio],
      );
    });
  }

  static Future<List<FieldTrace>> list(Database db, String radio) async {
    await prepare(db);
    return [
      for (final row in await db.query(
        'traces',
        where: 'radio=?',
        whereArgs: [radio],
        orderBy: 'id DESC',
      ))
        FieldTrace(
          row['name'] as String,
          DateTime.fromMillisecondsSinceEpoch(row['observed'] as int),
          (jsonDecode(row['hashes'] as String) as List).cast<String>(),
          (jsonDecode(row['snrs'] as String) as List).cast<double>(),
          row['last'] as double,
        ),
    ];
  }

  List<TraceHop> resolve(AppModel model) {
    final markers = mapMarkersFromModel(model);
    final hops = <TraceHop>[];
    for (var i = 0; i < hashes.length; i++) {
      final hash = hashes[i];
      final matches = model.contacts
          .where((c) => c.publicKeyHex.toLowerCase().startsWith(hash))
          .toList();
      final contact = matches.length == 1 ? matches.first : null;
      final marker = contact == null
          ? null
          : markers.where((m) => m.id == contact.id).firstOrNull;
      final candidate = contact != null
          ? strings.fieldTracePossible(contact.displayName)
          : matches.isEmpty
          ? strings.fieldTraceNoLocalMatch
          : strings.fieldTracePossibleMatches(matches.length);
      hops.add((
        label: strings.fieldTraceDB(i + 1, hash, snrs[i], candidate),
        point: marker?.point,
      ));
    }
    return hops;
  }
}

class TraceReplay extends StatefulWidget {
  const TraceReplay({
    required this.trace,
    required this.model,
    required this.focus,
    required this.close,
    super.key,
  });
  final FieldTrace trace;
  final AppModel model;
  final ValueChanged<LatLng> focus;
  final VoidCallback close;
  @override
  State<TraceReplay> createState() => _ReplayState();
}

class _ReplayState extends State<TraceReplay> {
  int index = 0;
  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final hops = widget.trace.resolve(widget.model);
    final hop = hops[index];
    void go(int target) {
      setState(() => index = target);
      if (hops[target].point case final p?) widget.focus(p);
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    strings.fieldTraceHopOf(
                      widget.trace.name,
                      index + 1,
                      hops.length,
                    ),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: strings.fieldTraceEndReplay,
                  icon: const Icon(Icons.close),
                  onPressed: widget.close,
                ),
              ],
            ),
            Semantics(liveRegion: true, child: Text(hop.label)),
            Text(
              hop.point == null
                  ? strings.fieldTracePositionUnknownMapUnchanged
                  : formatMapCoordinates(hop.point!),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: strings.fieldTracePreviousHop,
                  onPressed: index == 0 ? null : () => go(index - 1),
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton(
                  tooltip: strings.fieldTraceCenterOnCandidate,
                  onPressed: hop.point == null ? null : () => go(index),
                  icon: const Icon(Icons.center_focus_strong),
                ),
                IconButton(
                  tooltip: strings.fieldTraceNextHop,
                  onPressed: index + 1 == hops.length
                      ? null
                      : () => go(index + 1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class TraceBrowser extends StatelessWidget {
  const TraceBrowser({
    required this.model,
    required this.items,
    required this.clear,
    super.key,
  });
  final AppModel model;
  final List<FieldTrace> items;
  final Future<void> Function() clear;
  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Scaffold(
      appBar: AppBar(title: AdaptiveTitle(strings.fieldLayersObservedPaths)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(strings.fieldTraceCompareUpTo30RecentTrace),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(strings.fieldTraceRunTracePathFromAContact),
              ),
            for (final trace in items)
              Builder(
                builder: (context) {
                  final hops = trace.resolve(model);
                  return ExpansionTile(
                    title: Text(
                      strings.fieldTraceHops(trace.name, hops.length),
                    ),
                    subtitle: Text(
                      strings.fieldTraceFinalDB(trace.when, trace.finalSnr),
                    ),
                    children: [
                      for (final hop in hops)
                        ListTile(
                          title: Text(hop.label),
                          subtitle: Text(
                            hop.point == null
                                ? strings.fieldTracePositionUnknown
                                : formatMapCoordinates(hop.point!),
                          ),
                        ),
                      TextButton.icon(
                        icon: const Icon(Icons.route_outlined),
                        label: Text(strings.fieldTraceShowNumberedHops),
                        onPressed: hops.any((h) => h.point != null)
                            ? () => Navigator.pop(context, trace)
                            : null,
                      ),
                    ],
                  );
                },
              ),
            if (items.isNotEmpty)
              TextButton(
                onPressed: () async {
                  final yes = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: Text(strings.fieldTraceClearAllSavedTracesForThis),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(c),
                          child: Text(strings.cancelAction),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(c, true),
                          child: Text(strings.activityClearAction),
                        ),
                      ],
                    ),
                  );
                  if (yes != true || !context.mounted) return;
                  try {
                    await clear();
                    if (context.mounted) Navigator.pop(context);
                  } on Object {
                    if (context.mounted)
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(strings.fieldTraceCouldNotClearTraces),
                        ),
                      );
                  }
                },
                child: Text(strings.fieldTraceClearTraceHistory),
              ),
          ],
        ),
      ),
    );
  }
}
