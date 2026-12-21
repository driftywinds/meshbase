import 'dart:convert';
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';
import 'package:sqflite/sqflite.dart';
import 'package:xml/xml_events.dart';

typedef TrailFix = ({LatLng point, DateTime? time, double? elevation});
typedef TrailInfo = ({int id, String label, int count, double meters});
typedef TrailSelection = ({int id, FieldTrail trail});

bool validFieldPoint(LatLng p) =>
    p.latitude.abs() <= 85.05112878 && p.longitude.abs() <= 180;

class FieldTrail {
  FieldTrail(this.segments);
  final List<List<TrailFix>> segments;
  static const maxPoints = 5000;
  static const maxBytes = 2 * 1024 * 1024;
  int get count => segments.fold(0, (n, s) => n + s.length);
  double get meters {
    var length = 0.0;
    const distance = Distance(roundResult: false, calculator: Haversine());
    for (final s in segments) {
      for (var i = 1; i < s.length; i++) {
        length += distance(s[i - 1].point, s[i].point);
      }
    }
    return length;
  }

  // GPX 1.1 https://www.topografix.com/GPX/1/1/
  // Only numeric coordinates, UTC timestamps and heights survive conversion.
  Uint8List export() {
    final out = StringBuffer(
      '<?xml version="1.0" encoding="UTF-8"?><gpx version="1.1" creator="Meshbase" xmlns="http://www.topografix.com/GPX/1/1"><trk>',
    );
    for (final segment in segments) {
      out.write('<trkseg>');
      for (final fix in segment) {
        out.write(
          '<trkpt lat="${fix.point.latitude.toStringAsFixed(8)}" lon="${fix.point.longitude.toStringAsFixed(8)}">',
        );
        if (fix.elevation case final h?)
          out.write('<ele>${h.toStringAsFixed(3)}</ele>');
        if (fix.time case final t?)
          out.write('<time>${t.toUtc().toIso8601String()}</time>');
        out.write('</trkpt>');
      }
      out.write('</trkseg>');
    }
    return utf8.encode('$out</trk></gpx>');
  }

  static FieldTrail parse(Uint8List bytes) {
    if (bytes.length > maxBytes) throw const FormatException();
    final input = utf8.decode(bytes);
    if (input.contains('<!DOCTYPE') || input.contains('<!ENTITY'))
      throw const FormatException();
    final stack = <String>[];
    final segments = <List<TrailFix>>[];
    var total = 0;
    LatLng? point;
    int pointDepth = 0;
    DateTime? time;
    double? elevation;
    String? value;
    void close() {
      final tag = stack.removeLast();
      if (value != null) {
        if (tag == 'ele') {
          elevation = double.tryParse(value!.trim());
          if (elevation == null ||
              !elevation!.isFinite ||
              elevation!.abs() > 100000)
            throw const FormatException();
        } else if (tag == 'time') {
          final parsed = DateTime.tryParse(value!.trim());
          if (parsed == null || !parsed.isUtc) throw const FormatException();
          time = parsed;
        }
        value = null;
      }
      if (point != null && stack.length + 1 == pointDepth) {
        segments.last.add((point: point!, time: time, elevation: elevation));
        point = null;
      }
    }

    for (final event in parseEvents(
      input,
      validateNesting: true,
      validateDocument: true,
    )) {
      if (event is XmlStartElementEvent) {
        if (stack.length >= 24 || value != null) throw const FormatException();
        stack.add(event.localName);
        if (stack.first != 'gpx') throw const FormatException();
        final path = stack.join('/');
        if (path == 'gpx/trk/trkseg' ||
            path == 'gpx/rte' ||
            path == 'gpx/wpt') {
          if (segments.length >= 256) throw const FormatException();
          segments.add([]);
        }
        if (path == 'gpx/trk/trkseg/trkpt' ||
            path == 'gpx/rte/rtept' ||
            path == 'gpx/wpt') {
          if (++total > maxPoints) throw const FormatException();
          double field(String key) => double.parse(
            event.attributes.singleWhere((a) => a.name == key).value,
          );
          pointDepth = stack.length;
          point = LatLng(field('lat'), field('lon'));
          if (!validFieldPoint(point!)) throw const FormatException();
          time = null;
          elevation = null;
        } else if (point != null &&
            const {'ele', 'time'}.contains(event.localName) &&
            stack.length == pointDepth + 1) {
          value = '';
        }
        if (event.isSelfClosing) close();
      } else if (event is XmlEndElementEvent) {
        close();
      } else if (event is XmlTextEvent && value != null) {
        if (event.value.length + value!.length > 64)
          throw const FormatException();
        value = value! + event.value;
      }
    }
    if (total == 0) throw const FormatException();
    return FieldTrail(segments.where((s) => s.isNotEmpty).toList());
  }
}

class TrailStore {
  TrailStore(this.db);
  final Database db;
  Future<List<TrailInfo>> list() async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS trails(id INTEGER PRIMARY KEY AUTOINCREMENT,label TEXT,points INTEGER,meters REAL,gpx BLOB)',
    );
    return [
      for (final row in await db.query(
        'trails',
        columns: ['id', 'label', 'points', 'meters'],
        orderBy: 'id DESC',
      ))
        (
          id: row['id'] as int,
          label: row['label'] as String,
          count: row['points'] as int,
          meters: row['meters'] as double,
        ),
    ];
  }

  Future<int> save(String label, FieldTrail trail) async {
    if (trail.count == 0 || trail.count > FieldTrail.maxPoints)
      throw const FormatException();
    return db.insert('trails', {
      'label': label,
      'points': trail.count,
      'meters': trail.meters,
      'gpx': trail.export(),
    });
  }

  Future<Uint8List> read(int id) async =>
      (await db.query('trails', where: 'id=?', whereArgs: [id])).single['gpx']
          as Uint8List;
  Future<void> delete(int id) =>
      db.delete('trails', where: 'id=?', whereArgs: [id]);
}
