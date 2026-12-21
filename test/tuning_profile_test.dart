import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/radio/radio_presets.dart';
import 'package:meshbase/core/tuning_profile.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

void main() {
  sqfliteFfiInit();
  test('India uses the fixture tuning and preserves either repeat mode', () {
    final d = testModel().device!;
    for (final repeat in [true, false]) {
      final profile = TuningProfile.fromPreset(indiaPreset, repeat: repeat);
      expect(
        profile.encoded,
        TuningProfile(d.freqKhz, d.bwHz, d.sf, d.cr, repeat).encoded,
      );
    }
  });
  test(
    'named profiles are private to the radio and undo survives reopen',
    () async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      addTearDown(db.close);
      await AppStore.createSchema(db);
      final profiles = RadioProfiles(db);
      final device = testModel().device!;
      final profile = TuningProfile.capture(device);
      final key = device.publicKeyHex;
      await profiles.save(key, 'Home', profile);
      await expectLater(
        profiles.save(key, 'Home', profile),
        throwsA(isA<DatabaseException>()),
      );
      await expectLater(
        profiles.save(key, RadioProfiles.undo, profile),
        throwsArgumentError,
      );
      await profiles.save(key, RadioProfiles.undo, profile, previous: true);
      expect(await profiles.load('aa' * 32), isEmpty);
      await profiles.preserveBeforeApply(
        key,
        RadioProfiles.undo,
        TuningProfile(
          profile.freq,
          profile.bw,
          profile.sf,
          profile.cr,
          !profile.repeat,
        ),
      );
      final loaded = await RadioProfiles(db).load(key);
      expect(loaded[RadioProfiles.undo]!.matches(device), isTrue);
      expect(loaded['Home']!.summary, contains(device.frequencyLabel));
      await profiles.remove(key, 'Home');
      expect(await profiles.load(key), hasLength(1));
      expect(() => TuningProfile.decode('[1,2]'), throwsFormatException);
    },
  );
}
