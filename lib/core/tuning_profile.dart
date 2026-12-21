import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'app_model.dart';
import 'radio/radio_presets.dart';
import 'strings.dart';

/// The reversible unit is CMD_SET_RADIO_PARAMS only. Power, keys, identity,
/// admin settings, channels and contacts are deliberately independent.
class TuningProfile {
  const TuningProfile(this.freq, this.bw, this.sf, this.cr, this.repeat);
  factory TuningProfile.fromPreset(
    RadioPreset preset, {
    required bool repeat,
  }) =>
      TuningProfile(preset.freqKhz, preset.bwHz, preset.sf, preset.cr, repeat);
  factory TuningProfile.capture(RadioDevice d) =>
      TuningProfile(d.freqKhz, d.bwHz, d.sf, d.cr, d.repeat);
  final int freq, bw, sf, cr;
  final bool repeat;
  String get summary => strings.tuningSummary(
    (freq / 1000).toStringAsFixed(3),
    bw,
    sf,
    cr,
    repeat ? strings.optionOn : strings.optionOff,
  );
  String get encoded => jsonEncode([freq, bw, sf, cr, repeat]);
  factory TuningProfile.decode(String data) {
    final values = jsonDecode(data);
    if (values case [int freq, int bw, int sf, int cr, bool repeat]) {
      return TuningProfile(freq, bw, sf, cr, repeat);
    }
    throw const FormatException();
  }
  bool matches(RadioDevice d) => encoded == TuningProfile.capture(d).encoded;
}

class RadioProfiles {
  RadioProfiles(this.db);
  final Database db;
  static const undo = 'Before last change';
  String prefix(String owner) {
    if (!RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(owner)) throw ArgumentError();
    return 'profile/${owner.toLowerCase()}/';
  }

  Future<Map<String, TuningProfile>> load(String owner) async {
    final start = prefix(owner);
    final rows = await db.query(
      'meta',
      where: 'key GLOB ?',
      whereArgs: ['$start*'],
      orderBy: 'key COLLATE NOCASE',
    );
    return {
      for (final row in rows)
        (row['key'] as String).substring(start.length): TuningProfile.decode(
          row['value'] as String,
        ),
    };
  }

  Future<void> preserveBeforeApply(
    String owner,
    String target,
    TuningProfile current,
  ) async {
    // Undo must remain retryable if the link drops during the write.
    if (target != undo) await save(owner, undo, current, previous: true);
  }

  Future<void> save(
    String owner,
    String name,
    TuningProfile p, {
    bool previous = false,
  }) async {
    if (name.trim().isEmpty || name.length > 60 || (!previous && name == undo))
      throw ArgumentError();
    await db.insert(
      'meta',
      {'key': '${prefix(owner)}$name', 'value': p.encoded},
      conflictAlgorithm: previous
          ? ConflictAlgorithm.replace
          : ConflictAlgorithm.abort,
    );
  }

  Future<void> remove(String owner, String name) async {
    await db.delete(
      'meta',
      where: 'key = ?',
      whereArgs: ['${prefix(owner)}$name'],
    );
  }
}
