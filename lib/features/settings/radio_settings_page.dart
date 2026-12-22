import 'dart:convert';

import 'package:flutter_map/flutter_map.dart' show TileProvider;
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/chat_message.dart';
import '../../core/error_text.dart';
import '../../core/location/coordinates.dart';
import '../../core/location/device_location.dart';
import '../../core/profile_link.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/radio/radio_presets.dart';
import '../../core/strings.dart';
import '../../core/tuning_profile.dart';
import '../contacts/node_tools.dart' show showFloodScopeDialog;
import '../map/location_picker_page.dart';
import '../map/map_markers.dart' show isPlausibleMapPosition;
import 'input_dialog.dart';
import 'profile_transfer.dart';

/// A radio-parameter write changes the radio's own RF settings immediately
/// and has no rollback. Ask first, naming the network risk, the still-working
/// Bluetooth link and the fact that the firmware bounds are not a regional
/// approval. Cancel never reaches `CMD_SET_RADIO_PARAMS`.
///
/// Shared by Settings → Radio and the onboarding preset step so both paths
/// use the same warning before the first radio-parameter frame.
Future<bool> confirmRadioParamsChange(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      scrollable: true,
      title: Text(strings.radioParamsWarningTitle),
      content: Text(strings.radioParamsWarningBody),
      actions: <Widget>[
        TextButton(
          key: const ValueKey<String>('radio-params-cancel'),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(strings.cancelAction),
        ),
        FilledButton(
          key: const ValueKey<String>('radio-params-confirm'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(strings.radioParamsWarningAction),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// Says what the auto-add setting makes the radio do.
///
/// Firmware v1.19.0: `MyMesh::shouldAutoAddContactType` adds every type while
/// manual add is off and reads the type bits only when it is on. The bits are
/// `AUTO_ADD_*` (0x01 overwrite oldest, 0x02 chat, 0x04 repeater, 0x08 room,
/// 0x10 sensor). `BaseChatMesh.cpp:167` defines the hop value: 0 is no limit,
/// 1 is direct only and N is up to N-1 hops. Masks with other bits stay raw.
String autoAddConfigLabel(
  int configMask,
  int maxHops, {
  required bool manualAdd,
}) {
  if (configMask & ~0x1F != 0) {
    return strings.radioSettingsMaskHops(configMask, maxHops);
  }
  final types = <String>[
    if (configMask & 0x02 != 0) strings.radioSettingsAutoAddChat,
    if (configMask & 0x04 != 0) strings.radioSettingsAutoAddRepeater,
    if (configMask & 0x08 != 0) strings.radioSettingsAutoAddRoom,
    if (configMask & 0x10 != 0) strings.radioSettingsAutoAddSensor,
  ];
  return <String>[
    if (!manualAdd || types.length == 4)
      strings.radioSettingsAutoAddAll
    else if (types.isEmpty)
      strings.radioSettingsAutoAddNone
    else
      _capitalizeFirst(types.join(', ')),
    if (configMask & 0x01 != 0) strings.radioSettingsAutoAddOverwrite,
    switch (maxHops) {
      0 => strings.radioSettingsAutoAddNoLimit,
      1 => strings.radioSettingsAutoAddDirect,
      _ => strings.radioSettingsAutoAddUpTo(maxHops - 1),
    },
  ].join(' · ');
}

String _capitalizeFirst(String value) =>
    value.isEmpty ? value : '${value[0].toUpperCase()}${value.substring(1)}';

/// Edits the settings living on the radio: radio parameters, advert, network
/// and tuning. Every value is read back from the radio after a write.
class RadioSettingsPage extends StatefulWidget {
  const RadioSettingsPage({
    required this.controller,
    this.deviceLocation,
    this.mapTileProvider,
    super.key,
  });

  final RadioController controller;

  /// Phone-location seam for the picker; production reads the phone through
  /// `geolocator`. Tests inject a fake.
  final DeviceLocationService? deviceLocation;

  /// Test seam for the picker's map tiles; production uses OpenStreetMap.
  final TileProvider? mapTileProvider;

  @override
  State<RadioSettingsPage> createState() => _RadioSettingsPageState();
}

class _RadioSettingsPageState extends State<RadioSettingsPage> {
  late final DeviceLocationService _deviceLocation =
      widget.deviceLocation ?? const GeolocatorDeviceLocationService();
  bool _busy = false;
  AutoAddConfig? _autoAdd;
  TuningParams? _tuning;
  FloodScope? _scope;
  List<RepeatFrequencyRange>? _repeatRanges;

  /// The radio clock from a `GET_DEVICE_TIME` reply on the current link.
  /// `SET_DEVICE_TIME` only answers `OK` (`MyMesh.cpp:1278-1287`), so a set
  /// is not a read-back; the clock is read again explicitly, and the row only
  /// shows that read. Nothing here survives a link change.
  ({int linkGeneration, DateTime time})? _radioTime;
  int? _readingClockLink;

  RadioController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _controller.model.addListener(_dropClockOnLinkChange);
    _loadExtras();
  }

  @override
  void didUpdateWidget(covariant RadioSettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.model.removeListener(_dropClockOnLinkChange);
      widget.controller.model.addListener(_dropClockOnLinkChange);
      _dropClockOnLinkChange();
    }
  }

  @override
  void dispose() {
    _controller.model.removeListener(_dropClockOnLinkChange);
    super.dispose();
  }

  void _dropClockOnLinkChange() {
    final link = _controller.model.linkGeneration;
    if ((_radioTime != null && _radioTime!.linkGeneration != link) ||
        (_readingClockLink != null && _readingClockLink != link)) {
      setState(() {
        _radioTime = null;
        if (_readingClockLink != link) _readingClockLink = null;
      });
    }
  }

  Future<void> _loadExtras() async {
    // These are optional reads: a firmware build can lack any one of them.
    // Keep the rest of the page usable and leave just the missing row at '—'
    // instead of replacing the whole screen with an error because one optional
    // command was not understood.
    final link = _controller.model.linkGeneration;
    AutoAddConfig? autoAdd;
    TuningParams? tuning;
    FloodScope? scope;
    List<RepeatFrequencyRange>? repeatRanges;
    final device = _controller.model.device;
    if (device?.supports(14) ?? true) {
      try {
        autoAdd = await _controller.getAutoAddConfig();
      } on Object {
        // Left at null; the row shows '—'.
      }
    }
    try {
      tuning = await _controller.getTuningParams();
    } on Object {
      // Left at null; the row shows '—'.
    }
    try {
      scope = await _controller.getDefaultFloodScope();
    } on Object {
      // Left at null; the row shows '—'.
    }
    if (device?.supports(9) ?? true) {
      try {
        repeatRanges = await _controller.getAllowedRepeatFreq();
      } on Object {
        // Left at null; the row shows '—'.
      }
    }
    if (!mounted || _controller.model.linkGeneration != link) return;
    setState(() {
      _autoAdd = autoAdd;
      _tuning = tuning;
      _scope = scope;
      _repeatRanges = repeatRanges;
    });
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(
    Future<void> Function() action, {
    String? done,
    String Function(Object error)? errorText,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      _snack(done ?? strings.changeApplied);
    } on Object catch (error) {
      // Radio-parameter writes apply without rollback: any failure after the
      // frame leaves the device's state unknown, unless a local check already
      // refused the value (those never reach `_run`).
      _snack(errorText?.call(error) ?? describeRadioParamsError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _profiles() async {
    final radio = _controller;
    final profiles = radio.store?.profiles;
    final d = radio.model.device;
    if (profiles == null || d == null || _busy) return;
    final link = radio.model.linkGeneration;
    final owner = d.publicKeyHex;
    final current = TuningProfile.capture(d);
    bool unchanged() =>
        mounted &&
        link == radio.model.linkGeneration &&
        radio.model.connection == RadioConnection.connected &&
        radio.model.device?.publicKeyHex == owner &&
        current.matches(radio.model.device!);
    try {
      final items = await profiles.load(owner);
      if (!mounted || !unchanged()) return;
      final result = await showModalBottomSheet<({String? name, bool delete})>(
        context: context,
        showDragHandle: true,
        useSafeArea: true,
        builder: (ctx) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                title: Text(strings.radioSettingsSaveCurrentTuning),
                subtitle: Text(current.summary),
                leading: const Icon(Icons.add),
                onTap: () => Navigator.pop(ctx, (name: '', delete: false)),
              ),
              ListTile(
                leading: const Icon(Icons.link),
                title: Text(strings.radioSettingsImportProfileLink),
                onTap: () async {
                  await Navigator.of(ctx).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ProfileImportPage(radio: radio),
                    ),
                  );
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    if (unchanged()) await _profiles();
                  }
                },
              ),
              ListTile(
                title: Text(indiaPreset.displayTitle),
                subtitle: Text(
                  strings
                      .radioSettingsBuiltInSuggestionCheckLocalSettingsBefore(
                        indiaPreset.summary,
                      ),
                ),
                leading: const Icon(Icons.radio_outlined),
                onTap: () => Navigator.pop<({String? name, bool delete})>(ctx, (
                  name: null,
                  delete: false,
                )),
              ),
              for (final entry in items.entries)
                ProfileRow(
                  link: ProfileLink(entry.key, entry.value),
                  apply: () =>
                      Navigator.pop(ctx, (name: entry.key, delete: false)),
                  remove: () =>
                      Navigator.pop(ctx, (name: entry.key, delete: true)),
                ),
            ],
          ),
        ),
      );
      if (!mounted || result == null || !unchanged()) return;
      // A saved profile may share the built-in label. Keep the selection distinct.
      final name = result.name ?? indiaPreset.title;
      final displayName = result.name == null
          ? indiaPreset.displayTitle
          : name == RadioProfiles.undo
          ? strings.profileUndoName
          : name;
      if (name.isEmpty) {
        final label = await promptText(
          context,
          title: strings.radioSettingsSaveCurrentTuning,
          hint: strings.profileTransferProfileName,
          validator: (s) =>
              s.trim().isEmpty ||
                  s.trim().length > 60 ||
                  s.trim() == RadioProfiles.undo ||
                  items.containsKey(s.trim())
              ? strings.radioSettingsUseAUniqueNameUpTo
              : null,
        );
        if (label == null || !unchanged()) return;
        await profiles.save(owner, label.trim(), current);
        _snack(strings.radioSettingsProfileSavedOnThisPhone);
        return;
      }
      final target = result.name == null
          ? TuningProfile.fromPreset(indiaPreset, repeat: d.repeat)
          : items[name]!;
      if (!result.delete && target.matches(d)) {
        _snack(strings.radioSettingsAlreadyUsingTheseSettings);
        return;
      }
      if (!result.delete && target.repeat && !d.supports(9)) {
        _snack(strings.radioSettingsRepeatIsUnavailableOnThisFirmware);
        return;
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(
            result.delete
                ? strings.radioSettingsDelete(displayName)
                : strings.radioSettingsApply(displayName),
          ),
          content: Text(
            result.delete
                ? strings.radioSettingsTheRadioWillKeepItsCurrent
                : strings.radioSettingsCurrentProfile(
                    current.summary,
                    target.summary,
                    name == RadioProfiles.undo
                        ? strings.profilePreserveUndo
                        : strings.profileReplaceUndo(strings.profileUndoName),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(strings.cancelAction),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                result.delete
                    ? strings.coverageDelete
                    : strings.onboardingContinueAction,
              ),
            ),
          ],
        ),
      );
      if (confirmed != true || !unchanged()) return;
      if (result.delete) {
        await profiles.remove(owner, name);
        _snack(strings.radioSettingsProfileDeleted);
        return;
      }
      await _setParams(
        freqKhz: target.freq,
        bwHz: target.bw,
        sf: target.sf,
        cr: target.cr,
        repeat: target.repeat,
        beforeApply: () async {
          if (!unchanged()) throw StateError(strings.directoryRadioChanged);
          await profiles.preserveBeforeApply(owner, name, current);
          if (!unchanged()) throw StateError(strings.directoryRadioChanged);
        },
      );
    } on Object {
      _snack(strings.radioSettingsCouldnTUpdateLocalProfilesCheckStorage);
    }
  }

  Future<void> _setParams({
    Future<void> Function()? beforeApply,
    int? freqKhz,
    int? bwHz,
    int? sf,
    int? cr,
    bool? repeat,
  }) async {
    final device = _controller.model.device;
    if (device == null) return;
    final nextFreq = freqKhz ?? device.freqKhz;
    final nextBw = bwHz ?? device.bwHz;
    final nextSf = sf ?? device.sf;
    final nextCr = cr ?? device.cr;
    final nextRepeat = repeat ?? device.repeat;
    // Validation bounds from `CMD_SET_RADIO_PARAMS`
    // (`MyMesh.cpp:1415-1450`): freq 150000-2500000, bw 7000-500000,
    // sf 5-12, cr 5-8, and a repeat frequency inside an allowed range.
    if (nextFreq < 150000 || nextFreq > 2500000) {
      _snack('${strings.invalidValue}: ${strings.freqRangeHint}');
      return;
    }
    if (nextBw < 7000 || nextBw > 500000) {
      _snack('${strings.invalidValue}: ${strings.bwRangeHint}');
      return;
    }
    if (nextSf < 5 || nextSf > 12) {
      _snack('${strings.invalidValue}: ${strings.sfRangeHint}');
      return;
    }
    if (nextCr < 5 || nextCr > 8) {
      _snack('${strings.invalidValue}: ${strings.crRangeHint}');
      return;
    }
    if (nextRepeat) {
      final ranges = _repeatRanges;
      if (ranges == null) {
        _snack(strings.repeatNeedsAllowedFrequency);
        return;
      }
      final allowed = ranges.any(
        (RepeatFrequencyRange r) =>
            nextFreq >= r.lowerKhz && nextFreq <= r.upperKhz,
      );
      if (!allowed) {
        _snack(strings.repeatNeedsAllowedFrequency);
        return;
      }
    }
    final changesRadio =
        nextFreq != device.freqKhz ||
        nextBw != device.bwHz ||
        nextSf != device.sf ||
        nextCr != device.cr;
    if (changesRadio) {
      final confirmed = await confirmRadioParamsChange(context);
      if (!confirmed || !mounted) return;
    }
    await _run(() async {
      final link = _controller.model.linkGeneration;
      await beforeApply?.call();
      if (!mounted || link != _controller.model.linkGeneration)
        throw StateError(strings.directoryRadioChanged);
      await _controller.setRadioParams(
        freqKhz: nextFreq,
        bandwidthHz: nextBw,
        spreadingFactor: nextSf,
        codingRate: nextCr,
        repeat: nextRepeat,
      );
      if (beforeApply != null) {
        final read = _controller.model.device;
        if (read == null ||
            link != _controller.model.linkGeneration ||
            !TuningProfile(
              nextFreq,
              nextBw,
              nextSf,
              nextCr,
              nextRepeat,
            ).matches(read))
          throw StateError(strings.radioSettingsTuningWasNotConfirmed);
      }
    }, errorText: describeRadioParamsError);
  }

  Future<void> _editInt(
    String title,
    String initial,
    String unit,
    String range,
    Future<void> Function(int value) onSave, {
    bool codingRate = false,
  }) async {
    // The radio stores the coding rate as its denominator, 5..8, shown as 4/5
    // to 4/8 (see `RadioDevice.codingRateLabel`); accept either form. The same
    // parser both validates and produces the saved integer, so input like
    // `4 / 6` (accepted by the validator) can never fail the later parse.
    int? parse(String value) {
      final text = value.trim();
      if (!codingRate) return int.tryParse(text);
      // ASCII digits only: `int.tryParse` also accepts some Unicode digits.
      final parts = text.split('/');
      if (parts.length > 2) return null;
      if (parts.length == 2 && parts[0].trim() != '4') return null;
      final denominator = parts.last.trim();
      if (!RegExp(r'^\d{1,2}$').hasMatch(denominator)) return null;
      final parsed = int.parse(denominator);
      return parsed >= 5 && parsed <= 8 ? parsed : null;
    }

    int? acceptedValue;
    String? acceptedDraft;
    final text = await promptText(
      context,
      title: title,
      initial: initial,
      helper: unitHelper(unit: unit, range: range, current: initial),
      keyboardType: const TextInputType.numberWithOptions(signed: true),
      validator: fieldValidator((String value) {
        final parsed = parse(value);
        acceptedValue = parsed;
        acceptedDraft = value;
        return parsed == null ? '' : null;
      }),
    );
    if (text == null) return;
    // The prompt returns the draft the validator accepted (already trimmed).
    // Save that integer. Re-parsing the returned text would corrupt the same
    // accepted values: `6/ 5` would be split into the stored integer 5, and
    // `6 / 5` could throw on its untrimmed half after the prompt had closed.
    final value = text == acceptedDraft ? acceptedValue : parse(text);
    if (value == null) return;
    await onSave(value);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Scaffold(
      appBar: AppBar(
        title: AdaptiveTitle(strings.radioSettingsTitle),
        actions: <Widget>[
          const ManualHelpButton(ManualTopic.tuning),
          if (_busy)
            const Padding(
              padding: EdgeInsets.all(14),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
        ],
      ),
      body: ListenableBuilder(
        listenable: _controller.model,
        builder: (BuildContext context, Widget? _) {
          final device = _controller.model.device;
          if (device == null) {
            return EmptyState(
              icon: Icons.settings_input_antenna,
              title: strings.noRadioForTools,
            );
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: MeshbaseSpace.xxl),
            children: <Widget>[
              SectionHeader(strings.sectionRadio),
              MeshCard(
                children: <Widget>[
                  if (_controller.store != null)
                    _row(
                      strings.radioSettingsTuningProfiles,
                      strings.radioSettingsSaveOrApply,
                      _profiles,
                    ),
                  _row(
                    strings.frequencyLabel,
                    device.frequencyLabel,
                    () => _editFrequency(device),
                  ),
                  _row(
                    strings.bandwidthLabel,
                    device.bandwidthLabel,
                    () => _editBandwidth(device),
                  ),
                  _row(
                    strings.spreadingFactorLabel,
                    strings.radioSettingsSF(device.sf),
                    () => _editInt(
                      strings.spreadingFactorLabel,
                      '${device.sf}',
                      strings.spreadingFactorUnit,
                      strings.spreadingFactorRangeInUnit,
                      (int value) => _setParams(sf: value),
                    ),
                  ),
                  _row(
                    strings.codingRateLabel,
                    device.codingRateLabel,
                    () => _editInt(
                      strings.codingRateLabel,
                      device.codingRateLabel,
                      strings.codingRateUnit,
                      strings.codingRateRangeInUnit,
                      (int v) => _setParams(cr: v),
                      codingRate: true,
                    ),
                  ),
                  SwitchListTile(
                    title: Text(strings.repeatRow),
                    value: device.repeat,
                    onChanged: _busy || !device.supports(9)
                        ? null
                        : (bool v) => _setParams(repeat: v),
                  ),
                  _row(
                    strings.txPowerLabel,
                    strings.radioSettingsDBm(device.txPowerDbm),
                    () => _editTxPower(device),
                  ),
                  _row(
                    strings.deviceTimeRow,
                    _radioTime == null
                        ? (_readingClockLink == _controller.model.linkGeneration
                              ? '…'
                              : '—')
                        : formatDateTime(_radioTime!.time, seconds: true),
                    () => _showDeviceTime(),
                  ),
                ],
              ),
              SectionHeader(strings.sectionDevice),
              MeshCard(
                children: <Widget>[
                  _row(
                    strings.nodeNameLabel,
                    device.nodeName,
                    () => _editNodeName(device.nodeName),
                  ),
                  _row(
                    strings.locationRow,
                    _locationLabel(device),
                    () => _editLocation(device),
                    monospace: true,
                  ),
                  _row(
                    strings.sendAdvertZeroHop,
                    '',
                    () => _run(
                      () => _controller.sendSelfAdvert(flood: false),
                      done: strings.advertQueuedZeroHop,
                    ),
                  ),
                  _row(
                    strings.sendAdvertFlood,
                    '',
                    () => _run(
                      () => _controller.sendSelfAdvert(flood: true),
                      done: strings.advertQueuedFlood(strings.advertFloodScope),
                    ),
                  ),
                ],
              ),
              SectionHeader(strings.sectionNetwork),
              MeshCard(
                children: <Widget>[
                  _row(
                    strings.pathHashModeLabel,
                    strings.radioSettingsByte(device.pathHashMode + 1),
                    () => _editPathHashMode(device),
                    enabled: device.supports(10),
                  ),
                  _row(
                    strings.floodScopeRow,
                    (_scope?.name ?? '').isEmpty ? '—' : _scope!.name!,
                    () => _editFloodScope(),
                  ),
                  _row(strings.sessionScopeRow, '', () => _editSessionScope()),
                  _row(
                    strings.autoAddRow,
                    _autoAdd == null
                        ? '—'
                        : autoAddConfigLabel(
                            _autoAdd!.configMask,
                            _autoAdd!.maxHops,
                            manualAdd: device.manualAddContacts,
                          ),
                    () => _editAutoAdd(),
                    enabled: device.supports(14),
                  ),
                  _row(
                    strings.allowedRepeatRow,
                    _repeatLabel(_repeatRanges),
                    () => _showRepeatRanges(),
                  ),
                ],
              ),
              SectionHeader(strings.sectionAdvanced),
              MeshCard(
                children: <Widget>[
                  _row(
                    strings.otherParamsRow,
                    strings.radioSettingsManualAdd(
                      device.manualAddContacts
                          ? strings.optionOn
                          : strings.optionOff,
                    ),
                    () => _editOtherParams(device),
                  ),
                  _row(
                    strings.tuningRow,
                    _tuning == null
                        ? '—'
                        : strings.radioSettingsRxAirtime(
                            _tuning!.rxDelayMilli,
                            _tuning!.airtimeFactorMilli,
                          ),
                    () => _editTuning(),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _row(
    String title,
    String value,
    VoidCallback onTap, {
    bool enabled = true,
    bool monospace = false,
  }) {
    return ValueRow(
      label: title,
      value: value,
      monospace: monospace,
      enabled: enabled && !_busy,
      showChevron: true,
      onTap: enabled && !_busy ? onTap : null,
    );
  }

  /// The radio's path hash mode is the hash size minus one (`path_hash_mode`
  /// 0..2 = 1, 2 or 3 bytes; `MyMesh.cpp:1495-1503`, `RadioPreset.pathHashMode`).
  /// The editor therefore asks for bytes and converts back to the stored mode.
  Future<void> _editPathHashMode(RadioDevice device) async {
    final currentBytes = device.pathHashMode + 1;
    final text = await promptText(
      context,
      title: strings.pathHashModeRow,
      initial: '$currentBytes',
      helper: unitHelper(
        unit: strings.pathHashModeUnit,
        range: strings.pathHashModeRangeInUnit,
        current: strings.radioSettingsBytes(currentBytes),
      ),
      keyboardType: const TextInputType.numberWithOptions(signed: true),
      validator: fieldValidator((String value) {
        final bytes = int.tryParse(value);
        return bytes == null || bytes < 1 || bytes > 3 ? '' : null;
      }),
    );
    if (text == null) return;
    final bytes = int.parse(text);
    if (bytes == currentBytes) return;
    await _run(() => _controller.setPathHashMode(bytes - 1));
  }

  Future<void> _editFrequency(RadioDevice device) async {
    final text = await promptText(
      context,
      title: strings.frequencyLabel,
      initial: (device.freqKhz / 1000).toStringAsFixed(3),
      helper: unitHelper(
        unit: strings.frequencyUnit,
        range: strings.frequencyRangeInUnit,
        current: (device.freqKhz / 1000).toStringAsFixed(3),
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      validator: fieldValidator((String value) {
        final mhz = double.tryParse(value);
        return mhz == null || !frequencyMhzInRange(mhz) ? '' : null;
      }),
    );
    if (text == null) return;
    await _setParams(freqKhz: frequencyMhzToKhz(double.parse(text)));
  }

  Future<void> _editBandwidth(RadioDevice device) async {
    final text = await promptText(
      context,
      title: strings.bandwidthLabel,
      initial: (device.bwHz / 1000).toStringAsFixed(1),
      helper: unitHelper(
        unit: strings.bandwidthUnit,
        range: strings.bandwidthRangeInUnit,
        current: (device.bwHz / 1000).toStringAsFixed(1),
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      validator: fieldValidator((String value) {
        final khz = double.tryParse(value);
        return khz == null || !bandwidthKhzInRange(khz) ? '' : null;
      }),
    );
    if (text == null) return;
    await _setParams(bwHz: bandwidthKhzToHz(double.parse(text)));
  }

  Future<void> _editTxPower(RadioDevice device) async {
    final max = device.maxTxPowerDbm;
    final maxLabel = max > 0 ? '$max' : strings.radioSettingsBoardMax;
    final text = await promptText(
      context,
      title: strings.txPowerRow,
      initial: '${device.txPowerDbm}',
      helper: unitHelper(
        unit: strings.txPowerUnit,
        range: strings.radioSettings9To(maxLabel),
        current: '${device.txPowerDbm}',
      ),
      keyboardType: const TextInputType.numberWithOptions(signed: true),
      validator: (String value) {
        final parsed = int.tryParse(value);
        if (parsed == null || parsed < -9 || (max > 0 && parsed > max)) {
          return strings.txPowerRangeError;
        }
        return null;
      },
    );
    if (text == null || !mounted) return;
    final confirmed = await confirmRadioParamsChange(context);
    if (!confirmed || !mounted) return;
    await _run(
      () => _controller.setTxPower(int.parse(text)),
      errorText: describeRadioParamsError,
    );
  }

  /// Reads the radio clock and offers the write. A reply is shown only if it
  /// was requested on the link that is still attached when it arrives.
  Future<void> _showDeviceTime() async {
    final requestLink = _controller.model.linkGeneration;
    if (_busy || _readingClockLink == requestLink) return;
    setState(() => _readingClockLink = requestLink);
    int? seconds;
    Object? error;
    var stale = false;
    try {
      final reading = await _controller.getDeviceTime();
      // The controller tags the reply with the link it was requested on; a
      // reply can resolve after a disconnect, or after a new radio attached.
      if (reading.linkGeneration == requestLink &&
          _controller.model.linkGeneration == requestLink) {
        seconds = reading.unixSeconds;
      } else {
        stale = true;
      }
    } on Object catch (failure) {
      error = failure;
    }
    if (!mounted) return;
    if (stale || _controller.model.linkGeneration != requestLink) {
      // Discard the whole answer, including an error from the lost link.
      if (_readingClockLink == requestLink) {
        setState(() => _readingClockLink = null);
      }
      return;
    }
    setState(() {
      _readingClockLink = null;
      // A zero (epoch) clock means the radio has no clock set; it is not a
      // reading to show as a date. The row stays "—" just as after
      // `_readDeviceTime` discards the same value.
      if (seconds != null && seconds > 0) {
        _radioTime = (
          linkGeneration: requestLink,
          time: DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
        );
      } else if (seconds != null) {
        _radioTime = null;
      }
    });
    if (error != null) {
      _snack(describeError(error));
      return;
    }
    if (seconds == null) return;
    final zero = seconds == 0;
    final setNow = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(strings.timeReadTitle),
        content: Text(
          zero
              ? strings.timeZeroLabel
              : formatDateTime(
                  DateTime.fromMillisecondsSinceEpoch(seconds! * 1000),
                  seconds: true,
                ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(strings.cancelAction),
          ),
          // `SET_DEVICE_TIME` refuses (ILLEGAL_ARG) zero or earlier time
          // (`MyMesh.cpp:1278-1287`); there is nothing to set a zero clock to.
          TextButton(
            onPressed: zero
                ? null
                : () => Navigator.of(dialogContext).pop(true),
            child: Text(strings.setTimeToNowAction),
          ),
        ],
      ),
    );
    if (setNow != true || !mounted) return;
    if (_controller.model.linkGeneration != requestLink) return;
    await _setClockToNow(requestLink);
  }

  Future<void> _setClockToNow(int link) async {
    if (_busy) return;
    final now = DateTime.now();
    ({int linkGeneration, DateTime time})? read;
    var acknowledged = false;
    await _run(() async {
      await _controller.setDeviceTime(now.millisecondsSinceEpoch ~/ 1000);
      acknowledged = true;
      // `OK` acknowledges the frame; it is not a clock reading. Only after it
      // does the app issue GET_DEVICE_TIME on the same link.
      if (_controller.model.linkGeneration != link) return;
      read = await _readDeviceTime(link);
    }, done: strings.timeSet);
    if (!mounted || !acknowledged) return;
    final linkNow = _controller.model.linkGeneration == link;
    final result = read;
    // The generic `_run` confirmation was wrong for an unanswered or stale
    // read-back; replace it with the outcome the page actually has.
    final feedback = !linkNow
        ? strings.timeSetClosedAck
        : (result == null ? strings.timeNotReadLabel : null);
    if (feedback != null) {
      ScaffoldMessenger.of(context)
        ..removeCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(feedback)));
    }
    if (!linkNow || result == null) return;
    setState(() => _radioTime = result);
  }

  /// Reads the radio clock on [link]. Null means no clock was read back for
  /// this link, or the radio reported its unset epoch value.
  Future<({int linkGeneration, DateTime time})?> _readDeviceTime(
    int link,
  ) async {
    try {
      final reading = await _controller.getDeviceTime();
      if (reading.linkGeneration != link ||
          _controller.model.linkGeneration != link ||
          reading.unixSeconds <= 0) {
        return null;
      }
      return (
        linkGeneration: link,
        time: DateTime.fromMillisecondsSinceEpoch(reading.unixSeconds * 1000),
      );
    } on Object {
      return null;
    }
  }

  Future<void> _editSessionScope() async {
    await showFloodScopeDialog(context, _controller);
    await _loadExtras();
  }

  Future<void> _editNodeName(String initial) async {
    // The firmware copies 31 UTF-8 bytes (`Commands.setAdvertName` and
    // `CMD_SET_ADVERT_NAME`); the validator counts bytes, not code units.
    final text = await promptText(
      context,
      title: strings.nodeNameLabel,
      initial: initial,
      validator: fieldValidator((String value) {
        final bytes = utf8.encode(value).length;
        return value.isEmpty || bytes > 31 ? '' : null;
      }),
    );
    if (text == null) return;
    await _run(() => _controller.setAdvertName(text));
  }

  /// The radio's advertised position, or null when it is the all-zero "not
  /// set" value the map already treats as no fix.
  LatLng? _radioLocation(RadioDevice device) =>
      isPlausibleMapPosition(device.latE6, device.lonE6)
      ? LatLng(device.latE6 / 1e6, device.lonE6 / 1e6)
      : null;

  String _locationLabel(RadioDevice device) {
    final location = _radioLocation(device);
    return location == null
        ? strings.locationNotSet
        : formatCoordinates(location.latitude, location.longitude);
  }

  Future<void> _editLocation(RadioDevice device) async {
    final current = _radioLocation(device);
    final selected = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute<LatLng>(
        builder: (BuildContext context) => LocationPickerPage(
          service: _deviceLocation,
          initialLocation: current,
          tileProvider: widget.mapTileProvider,
          coordinateEntry: _editCoordinates,
        ),
      ),
    );
    if (selected == null || !mounted) return;
    await _run(() async {
      await _controller.setAdvertLatLon(
        latE6: (selected.latitude * 1e6).round(),
        lonE6: (selected.longitude * 1e6).round(),
      );
      await _controller.refreshSelf();
    });
  }

  /// The manual coordinate dialog of the map picker. It stays empty (with a
  /// dash placeholder) for the all-zero "not set" position instead of
  /// pre-filling a fake `0.00000, 0.00000`, and validates each field inline.
  Future<LatLng?> _editCoordinates(BuildContext context, LatLng? initial) {
    return showDialog<LatLng>(
      context: context,
      builder: (BuildContext dialogContext) =>
          _CoordinatesDialog(initial: initial),
    );
  }

  Future<void> _editFloodScope() async {
    final scope = _scope;
    final text = await promptText(
      context,
      title: strings.floodScopeRow,
      initial: scope?.name == null
          ? ''
          : '${scope!.name},${hexOfBytes(scope.key ?? const <int>[])}',
      helper: strings.floodScopeHint,
      validator: fieldValidator((String value) {
        if (value.isEmpty) return null;
        final parts = value.split(',');
        if (parts.length != 2) return '';
        final name = parts[0].trim();
        final key = parseHexBytes(parts[1].trim(), length: 16);
        if (key == null ||
            name.isEmpty ||
            utf8.encode(name).length > 30 ||
            name.contains('\u0000')) {
          return '';
        }
        return null;
      }),
    );
    if (text == null) return;
    if (text.isEmpty) {
      await _run(() async {
        await _controller.setDefaultFloodScope();
        await _loadExtras();
      });
      return;
    }
    final parts = text.split(',');
    final name = parts[0].trim();
    final key = parseHexBytes(parts[1].trim(), length: 16)!;
    await _run(() async {
      await _controller.setDefaultFloodScope(name: name, key: key);
      await _loadExtras();
    });
  }

  Future<void> _editAutoAdd() async {
    final current = _autoAdd;
    final text = await promptText(
      context,
      title: strings.autoAddRow,
      initial: current == null
          ? ''
          : '${current.configMask},${current.maxHops}',
      helper: strings.autoAddHint,
      validator: fieldValidator((String value) {
        final parts = value.split(',');
        final mask = parts.length == 2 ? int.tryParse(parts[0].trim()) : null;
        final hops = parts.length == 2 ? int.tryParse(parts[1].trim()) : null;
        if (mask == null ||
            hops == null ||
            mask < 0 ||
            mask > 255 ||
            hops < 0 ||
            hops > 64) {
          return '';
        }
        return null;
      }),
    );
    if (text == null) return;
    final parts = text.split(',');
    final mask = int.parse(parts[0].trim());
    final hops = int.parse(parts[1].trim());
    await _run(() async {
      await _controller.setAutoAddConfig(mask, hops);
      final updated = await _controller.getAutoAddConfig();
      if (mounted) setState(() => _autoAdd = updated);
    });
  }

  Future<void> _editOtherParams(RadioDevice device) async {
    bool valid(String value) {
      final parts = value.split(',');
      if (parts.length != 4) return false;
      final values = parts.map((String p) => int.tryParse(p.trim())).toList();
      if (values.any((int? v) => v == null)) return false;
      final manual = values[0]!;
      final telemetry = values[1]!;
      final advertPolicy = values[2]!;
      final multiAcks = values[3]!;
      return (manual == 0 || manual == 1) &&
          telemetry >= 0 &&
          telemetry <= 63 &&
          (advertPolicy == 0 || advertPolicy == 1) &&
          multiAcks >= 0 &&
          multiAcks <= 255;
    }

    final text = await promptText(
      context,
      title: strings.otherParamsRow,
      initial:
          '${device.manualAddContacts ? 1 : 0},${device.telemetryMode},'
          '${device.advertLocationPolicy},${device.multiAcks}',
      helper: strings.otherParamsHint,
      validator: fieldValidator((String value) => valid(value) ? null : ''),
    );
    if (text == null) return;
    final values = text
        .split(',')
        .map((String p) => int.parse(p.trim()))
        .toList();
    await _run(
      () => _controller.setOtherParams(
        manualAddContacts: values[0] != 0,
        telemetryMode: values[1],
        advertLocationPolicy: values[2],
        multiAcks: values[3],
      ),
    );
  }

  Future<void> _editTuning() async {
    final current = _tuning;
    final text = await promptText(
      context,
      title: strings.tuningRow,
      initial: current == null
          ? ''
          : '${current.rxDelayMilli},${current.airtimeFactorMilli}',
      helper: strings.tuningHint,
      validator: fieldValidator((String value) {
        final parts = value.split(',');
        final rx = parts.length == 2 ? int.tryParse(parts[0].trim()) : null;
        final af = parts.length == 2 ? int.tryParse(parts[1].trim()) : null;
        if (rx == null ||
            af == null ||
            rx < 0 ||
            rx > 20000 ||
            af < 0 ||
            af > 9000) {
          return '';
        }
        return null;
      }),
    );
    if (text == null) return;
    final parts = text.split(',');
    final rx = int.parse(parts[0].trim());
    final af = int.parse(parts[1].trim());
    await _run(() async {
      await _controller.setTuningParams(
        rxDelayMilli: rx,
        airtimeFactorMilli: af,
      );
      final updated = await _controller.getTuningParams();
      if (mounted) setState(() => _tuning = updated);
    });
  }

  String _repeatLabel(List<RepeatFrequencyRange>? ranges) {
    if (ranges == null) return '—';
    if (ranges.isEmpty) return strings.noRepeatRanges;
    return ranges
        .map(
          (RepeatFrequencyRange r) => r.lowerKhz == r.upperKhz
              ? strings.radioSettingsMHz((r.lowerKhz / 1000).toStringAsFixed(3))
              : strings.radioSettingsMHz2(
                  (r.lowerKhz / 1000).toStringAsFixed(3),
                  (r.upperKhz / 1000).toStringAsFixed(3),
                ),
        )
        .join(', ');
  }

  Future<void> _showRepeatRanges() async {
    final ranges = _repeatRanges;
    if (ranges == null) return;
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(strings.allowedRepeatRow),
        content: Text(
          ranges.isEmpty
              ? strings.noRepeatRanges
              : ranges
                    .map(
                      (RepeatFrequencyRange r) => r.lowerKhz == r.upperKhz
                          ? strings.radioSettingsMHz(
                              (r.lowerKhz / 1000).toStringAsFixed(3),
                            )
                          : strings.radioSettingsMHz2(
                              (r.lowerKhz / 1000).toStringAsFixed(3),
                              (r.upperKhz / 1000).toStringAsFixed(3),
                            ),
                    )
                    .join('\n'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(strings.closeAction),
          ),
        ],
      ),
    );
  }
}

/// Typed latitude/longitude dialog opened by the picker's "Enter manually".
/// When the radio has no advertised position ([initial] is null) the fields
/// start empty with a dash placeholder rather than pre-filling zeros.
class _CoordinatesDialog extends StatefulWidget {
  const _CoordinatesDialog({required this.initial});

  final LatLng? initial;

  @override
  State<_CoordinatesDialog> createState() => _CoordinatesDialogState();
}

class _CoordinatesDialogState extends State<_CoordinatesDialog> {
  static const String _placeholder = '—';

  late final TextEditingController _latitude = TextEditingController(
    text: widget.initial?.latitude.toStringAsFixed(5) ?? '',
  );
  late final TextEditingController _longitude = TextEditingController(
    text: widget.initial?.longitude.toStringAsFixed(5) ?? '',
  );
  String? _latitudeError;
  String? _longitudeError;

  @override
  void dispose() {
    _latitude.dispose();
    _longitude.dispose();
    super.dispose();
  }

  void _clearErrors() {
    if (_latitudeError == null && _longitudeError == null) return;
    setState(() {
      _latitudeError = null;
      _longitudeError = null;
    });
  }

  void _submit() {
    final latitudeText = _latitude.text.trim();
    final longitudeText = _longitude.text.trim();
    // Typed coordinates are decimal degrees; parse the same trimmed number
    // text as the previous manual dialog (`double.tryParse`).
    final latitude = double.tryParse(latitudeText);
    final longitude = double.tryParse(longitudeText);
    final latitudeError =
        latitude == null ||
            !latitude.isFinite ||
            latitude < -90 ||
            latitude > 90
        ? strings.locationLatitudeHelper
        : null;
    final longitudeError =
        longitude == null ||
            !longitude.isFinite ||
            longitude < -180 ||
            longitude > 180
        ? strings.locationLongitudeHelper
        : null;
    if (latitudeError != null || longitudeError != null) {
      setState(() {
        _latitudeError = latitudeError;
        _longitudeError = longitudeError;
      });
      return;
    }
    Navigator.of(context).pop<LatLng>(LatLng(latitude!, longitude!));
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final theme = Theme.of(context);
    const coordinates = TextStyle(fontFamily: 'monospace');
    return AlertDialog(
      title: Text(strings.locationManualTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              key: const ValueKey<String>('location-coordinates-latitude'),
              controller: _latitude,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                signed: true,
                decimal: true,
              ),
              textInputAction: TextInputAction.next,
              style: coordinates,
              decoration: InputDecoration(
                labelText: strings.latitudeLabel,
                hintText: widget.initial == null ? _placeholder : null,
                helperText: strings.locationLatitudeHelper,
                errorText: _latitudeError,
              ),
              onChanged: (_) => _clearErrors(),
            ),
            const SizedBox(height: MeshbaseSpace.lg),
            TextField(
              key: const ValueKey<String>('location-coordinates-longitude'),
              controller: _longitude,
              keyboardType: const TextInputType.numberWithOptions(
                signed: true,
                decimal: true,
              ),
              textInputAction: TextInputAction.done,
              style: coordinates,
              decoration: InputDecoration(
                labelText: strings.longitudeLabel,
                hintText: widget.initial == null ? _placeholder : null,
                helperText: strings.locationLongitudeHelper,
                errorText: _longitudeError,
              ),
              onChanged: (_) => _clearErrors(),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: MeshbaseSpace.lg),
            Text(
              strings.locationCoordinatesHelper,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const ValueKey<String>('location-coordinates-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(strings.cancelAction),
        ),
        TextButton(
          key: const ValueKey<String>('location-coordinates-apply'),
          onPressed: _submit,
          child: Text(strings.locationManualApplyAction),
        ),
      ],
    );
  }
}
