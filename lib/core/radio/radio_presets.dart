import 'package:material_ui/material_ui.dart';

import '../strings.dart';

/// One offline radio starter preset.
///
/// These are suggestions from the MeshCore docs and local profiles, not
/// firmware data and not a regulatory or network check.
@immutable
class RadioPreset {
  const RadioPreset({
    required this.id,
    required this.title,
    required this.freqKhz,
    required this.bwHz,
    required this.sf,
    required this.cr,
    this.pathHashBytes,
  });

  final String id;
  final String title;
  String get displayTitle => switch (id) {
    'india-meshbase' => strings.presetIndiaMeshbase,
    'australia-narrow' => strings.presetAustraliaNarrow,
    'new-zealand-narrow' => strings.presetNewZealandNarrow,
    'portugal-868' => strings.presetPortugal868,
    'usa-canada' => strings.presetUsaCanada,
    _ => title,
  };
  final int freqKhz;
  final int bwHz;
  final int sf;
  final int cr;

  /// Optional `network_settings.path_hash_size` (1, 2 or 3 bytes per hop).
  final int? pathHashBytes;

  /// Firmware `path_hash_mode` is the hash size minus one and accepts 0..2
  /// (`MyMesh.cpp:1495-1503` at the v1.19.0 / code 14 pin).
  int? get pathHashMode => pathHashBytes == null ? null : pathHashBytes! - 1;

  String get frequencyLabel => '${(freqKhz / 1000).toStringAsFixed(3)} MHz';
  String get bandwidthLabel => '${(bwHz / 1000).toStringAsFixed(1)} kHz';

  String get summary {
    final hash = pathHashBytes == null
        ? ''
        : strings.presetPathHash(pathHashBytes!);
    return '$frequencyLabel · $bandwidthLabel · SF$sf · CR$cr$hash';
  }
}

/// Project profile requested for 867.200 MHz. See test/fixtures.dart
/// (Heltec V3), docs/ble-verification.md and MeshCore docs/faq.md section
/// 2.3 for narrow bandwidth, SF and CR. No path hash change.
const indiaPreset = RadioPreset(
  id: 'india-meshbase',
  title: 'India (Meshbase)',
  freqKhz: 867200,
  bwHz: 62500,
  sf: 7,
  cr: 5,
);

/// Keep the upstream snapshot separate from project-specific suggestions.
final class MeshbaseRadioPresetSource implements RadioPresetSource {
  const MeshbaseRadioPresetSource();
  @override
  List<RadioPreset> get presets => const [
    ...MeshcoreDocsRadioPresetSource.starterPresets,
    indiaPreset,
  ];
}

/// Injectable seam for the onboarding preset list. The shipped source is a
/// static offline snapshot; a live source can be added later without changing
/// the wizard.
abstract interface class RadioPresetSource {
  List<RadioPreset> get presets;
}

/// Offline starter presets transcribed from the MeshCore docs read on
/// 2026-12-18 (meshcore-dev/MeshCore, `room-server-v1.19.0` / commit `a292187`):
///
/// - `docs/radio_presets.md` example entries: Australia (Narrow), New Zealand
///   (Narrow, `network_settings.path_hash_size: 2`) and Portugal 868.
/// - `docs/faq.md` §2.3: USA/Canada (Recommended) 910.525 MHz SF7 BW62.5 CR5.
///
/// The upstream docs call presets suggestions only and say values may change;
/// this app therefore ships no network fetch or JSON parser for them (research
/// #134). It must never present them as verified, legal or regulatory advice.
final class MeshcoreDocsRadioPresetSource implements RadioPresetSource {
  const MeshcoreDocsRadioPresetSource();

  /// The date this static snapshot was transcribed from the docs.
  static const String snapshotDate = '2026-12-18';

  static const List<RadioPreset> starterPresets = <RadioPreset>[
    RadioPreset(
      id: 'australia-narrow',
      title: 'Australia (Narrow)',
      freqKhz: 916575,
      bwHz: 62500,
      sf: 7,
      cr: 7,
    ),
    RadioPreset(
      id: 'new-zealand-narrow',
      title: 'New Zealand (Narrow)',
      freqKhz: 917375,
      bwHz: 62500,
      sf: 7,
      cr: 5,
      pathHashBytes: 2,
    ),
    RadioPreset(
      id: 'portugal-868',
      title: 'Portugal 868',
      freqKhz: 869618,
      bwHz: 62500,
      sf: 7,
      cr: 6,
    ),
    RadioPreset(
      id: 'usa-canada',
      title: 'USA/Canada (Recommended)',
      freqKhz: 910525,
      bwHz: 62500,
      sf: 7,
      cr: 5,
    ),
  ];

  @override
  List<RadioPreset> get presets => starterPresets;
}
