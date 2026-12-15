import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/app_model.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import 'input_dialog.dart';

/// Edits the settings living on the radio: radio parameters, advert, network
/// and tuning. Every value is read back from the radio after a write.
class RadioSettingsPage extends StatefulWidget {
  const RadioSettingsPage({required this.controller, super.key});

  final RadioController controller;

  @override
  State<RadioSettingsPage> createState() => _RadioSettingsPageState();
}

class _RadioSettingsPageState extends State<RadioSettingsPage> {
  bool _busy = false;
  AutoAddConfig? _autoAdd;
  TuningParams? _tuning;
  FloodScope? _scope;
  List<RepeatFrequencyRange>? _repeatRanges;

  RadioController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _loadExtras();
  }

  Future<void> _loadExtras() async {
    try {
      final results = await Future.wait<Object>(<Future<Object>>[
        _controller.getAutoAddConfig(),
        _controller.getTuningParams(),
        _controller.getDefaultFloodScope(),
        _controller.getAllowedRepeatFreq(),
      ]);
      if (!mounted) return;
      setState(() {
        _autoAdd = results[0] as AutoAddConfig;
        _tuning = results[1] as TuningParams;
        _scope = results[2] as FloodScope;
        _repeatRanges = results[3] as List<RepeatFrequencyRange>;
      });
    } on Object catch (error) {
      _snack('${Strings.loadFailed}: $error');
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(Future<void> Function() action, {String? done}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      _snack(done ?? Strings.changeApplied);
    } on Object catch (error) {
      _snack('$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setParams({
    int? freqKhz,
    int? bwHz,
    int? sf,
    int? cr,
    bool? repeat,
  }) async {
    final device = _controller.model.device;
    if (device == null) return;
    await _controller.setRadioParams(
      freqKhz: freqKhz ?? device.freqKhz,
      bandwidthHz: bwHz ?? device.bwHz,
      spreadingFactor: sf ?? device.sf,
      codingRate: cr ?? device.cr,
      repeat: repeat ?? device.repeat,
    );
  }

  Future<void> _editInt(
    String title,
    String initial,
    Future<void> Function(int value) onSave,
  ) async {
    final text = await promptText(
      context,
      title: title,
      initial: initial,
      keyboardType: const TextInputType.numberWithOptions(signed: true),
    );
    if (text == null) return;
    final value = int.tryParse(text);
    if (value == null) {
      _snack(Strings.invalidValue);
      return;
    }
    await onSave(value);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(Strings.radioSettingsTitle),
        actions: <Widget>[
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
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(Strings.noRadioForTools),
              ),
            );
          }
          return ListView(
            children: <Widget>[
              const _Header(Strings.sectionRadio),
              _row(
                Strings.frequencyLabel,
                device.frequencyLabel,
                () => _editFrequency(device),
              ),
              _row(
                Strings.bandwidthLabel,
                device.bandwidthLabel,
                () => _editBandwidth(device),
              ),
              _row(
                Strings.spreadingFactorLabel,
                'SF${device.sf}',
                () => _editInt(
                  Strings.spreadingFactorLabel,
                  '${device.sf}',
                  (int v) => _run(() => _setParams(sf: v)),
                ),
              ),
              _row(
                Strings.codingRateLabel,
                '${device.cr}/5',
                () => _editInt(
                  Strings.codingRateLabel,
                  '${device.cr}',
                  (int v) => _run(() => _setParams(cr: v)),
                ),
              ),
              SwitchListTile(
                title: const Text(Strings.repeatRow),
                value: device.repeat,
                onChanged: _busy
                    ? null
                    : (bool v) => _run(() => _setParams(repeat: v)),
              ),
              _row(
                Strings.txPowerLabel,
                '${device.txPowerDbm} dBm',
                () => _editInt(
                  Strings.txPowerRow,
                  '${device.txPowerDbm}',
                  (int v) => _run(() => _controller.setTxPower(v)),
                ),
              ),
              const _Header(Strings.sectionDevice),
              _row(
                Strings.nodeNameLabel,
                device.nodeName,
                () => _editNodeName(device.nodeName),
              ),
              _row(
                Strings.advertLocationRow,
                '${(device.latE6 / 1e6).toStringAsFixed(5)}, '
                '${(device.lonE6 / 1e6).toStringAsFixed(5)}',
                () => _editLocation(device),
              ),
              _row(
                Strings.sendAdvertZeroHop,
                '',
                () => _run(
                  () => _controller.sendSelfAdvert(flood: false),
                  done: Strings.advertSent,
                ),
              ),
              _row(
                Strings.sendAdvertFlood,
                '',
                () => _run(
                  () => _controller.sendSelfAdvert(flood: true),
                  done: Strings.advertSent,
                ),
              ),
              const _Header(Strings.sectionNetwork),
              _row(
                Strings.pathHashModeLabel,
                '${device.pathHashMode + 1} byte',
                () => _editInt(
                  Strings.pathHashModeRow,
                  '${device.pathHashMode}',
                  (int v) => _run(() => _controller.setPathHashMode(v)),
                ),
              ),
              _row(
                Strings.floodScopeRow,
                (_scope?.name ?? '').isEmpty ? '—' : _scope!.name!,
                () => _editFloodScope(),
              ),
              _row(
                Strings.autoAddRow,
                _autoAdd == null
                    ? '—'
                    : 'mask ${_autoAdd!.configMask}, '
                          '${_autoAdd!.maxHops} hops',
                () => _editAutoAdd(),
              ),
              _row(
                Strings.allowedRepeatRow,
                _repeatLabel(_repeatRanges),
                () => _showRepeatRanges(),
              ),
              const _Header(Strings.sectionAdvanced),
              _row(
                Strings.otherParamsRow,
                'manual add ${device.manualAddContacts ? 'on' : 'off'}',
                () => _editOtherParams(device),
              ),
              _row(
                Strings.tuningRow,
                _tuning == null
                    ? '—'
                    : 'rx ${_tuning!.rxDelayMilli}, '
                          'airtime ${_tuning!.airtimeFactorMilli}',
                () => _editTuning(),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _row(String title, String value, VoidCallback onTap) {
    return ListTile(
      title: Text(title),
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 170),
        child: Text(
          value,
          textAlign: TextAlign.end,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: MeshbaseColors.textSecondary),
        ),
      ),
      onTap: _busy ? null : onTap,
    );
  }

  Future<void> _editFrequency(RadioDevice device) async {
    final text = await promptText(
      context,
      title: Strings.frequencyLabel,
      initial: (device.freqKhz / 1000).toStringAsFixed(3),
      hint: 'MHz',
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
    );
    if (text == null) return;
    final mhz = double.tryParse(text);
    if (mhz == null) {
      _snack(Strings.invalidValue);
      return;
    }
    await _run(() => _setParams(freqKhz: (mhz * 1000).round()));
  }

  Future<void> _editBandwidth(RadioDevice device) async {
    final text = await promptText(
      context,
      title: Strings.bandwidthLabel,
      initial: (device.bwHz / 1000).toStringAsFixed(1),
      hint: 'kHz',
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
    );
    if (text == null) return;
    final khz = double.tryParse(text);
    if (khz == null) {
      _snack(Strings.invalidValue);
      return;
    }
    await _run(() => _setParams(bwHz: (khz * 1000).round()));
  }

  Future<void> _editNodeName(String initial) async {
    final text = await promptText(
      context,
      title: Strings.nodeNameLabel,
      initial: initial,
    );
    if (text == null) return;
    if (text.isEmpty || text.codeUnits.length > 31) {
      _snack(Strings.invalidValue);
      return;
    }
    await _run(() => _controller.setAdvertName(text));
  }

  Future<void> _editLocation(RadioDevice device) async {
    final text = await promptText(
      context,
      title: Strings.advertLocationRow,
      initial:
          '${(device.latE6 / 1e6).toStringAsFixed(6)}, '
          '${(device.lonE6 / 1e6).toStringAsFixed(6)}',
      helper: Strings.advertLocationHint,
    );
    if (text == null) return;
    final parts = text.split(',');
    final lat = parts.length == 2 ? double.tryParse(parts[0].trim()) : null;
    final lon = parts.length == 2 ? double.tryParse(parts[1].trim()) : null;
    if (lat == null || lon == null) {
      _snack(Strings.invalidValue);
      return;
    }
    await _run(() async {
      await _controller.setAdvertLatLon(
        latE6: (lat * 1e6).round(),
        lonE6: (lon * 1e6).round(),
      );
      await _controller.refreshSelf();
    });
  }

  Future<void> _editFloodScope() async {
    final scope = _scope;
    final text = await promptText(
      context,
      title: Strings.floodScopeRow,
      initial: scope?.name == null
          ? ''
          : '${scope!.name},${hexOfBytes(scope.key ?? const <int>[])}',
      helper: Strings.floodScopeHint,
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
    if (parts.length != 2) {
      _snack(Strings.invalidValue);
      return;
    }
    final name = parts[0].trim();
    final key = parseHexBytes(parts[1].trim(), length: 16);
    if (key == null) {
      _snack(Strings.invalidValue);
      return;
    }
    await _run(() async {
      await _controller.setDefaultFloodScope(name: name, key: key);
      await _loadExtras();
    });
  }

  Future<void> _editAutoAdd() async {
    final current = _autoAdd;
    final text = await promptText(
      context,
      title: Strings.autoAddRow,
      initial: current == null
          ? ''
          : '${current.configMask},${current.maxHops}',
      helper: Strings.autoAddHint,
    );
    if (text == null) return;
    final parts = text.split(',');
    final mask = parts.length == 2 ? int.tryParse(parts[0].trim()) : null;
    final hops = parts.length == 2 ? int.tryParse(parts[1].trim()) : null;
    if (mask == null || hops == null) {
      _snack(Strings.invalidValue);
      return;
    }
    await _run(() async {
      await _controller.setAutoAddConfig(mask, hops);
      final updated = await _controller.getAutoAddConfig();
      if (mounted) setState(() => _autoAdd = updated);
    });
  }

  Future<void> _editOtherParams(RadioDevice device) async {
    final text = await promptText(
      context,
      title: Strings.otherParamsRow,
      initial:
          '${device.manualAddContacts ? 1 : 0},${device.telemetryMode},'
          '${device.advertLocationPolicy},${device.multiAcks}',
      helper: Strings.otherParamsHint,
    );
    if (text == null) return;
    final parts = text.split(',');
    if (parts.length != 4) {
      _snack(Strings.invalidValue);
      return;
    }
    final values = parts.map((String p) => int.tryParse(p.trim())).toList();
    if (values.any((int? v) => v == null)) {
      _snack(Strings.invalidValue);
      return;
    }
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
      title: Strings.tuningRow,
      initial: current == null
          ? ''
          : '${current.rxDelayMilli},${current.airtimeFactorMilli}',
      helper: Strings.tuningHint,
    );
    if (text == null) return;
    final parts = text.split(',');
    final rx = parts.length == 2 ? int.tryParse(parts[0].trim()) : null;
    final af = parts.length == 2 ? int.tryParse(parts[1].trim()) : null;
    if (rx == null || af == null) {
      _snack(Strings.invalidValue);
      return;
    }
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
    if (ranges.isEmpty) return Strings.noRepeatRanges;
    return ranges
        .map(
          (RepeatFrequencyRange r) => r.lowerKhz == r.upperKhz
              ? '${(r.lowerKhz / 1000).toStringAsFixed(3)} MHz'
              : '${(r.lowerKhz / 1000).toStringAsFixed(3)}–'
                    '${(r.upperKhz / 1000).toStringAsFixed(3)} MHz',
        )
        .join(', ');
  }

  Future<void> _showRepeatRanges() async {
    final ranges = _repeatRanges;
    if (ranges == null) return;
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text(Strings.allowedRepeatRow),
        content: Text(
          ranges.isEmpty
              ? Strings.noRepeatRanges
              : ranges
                    .map(
                      (RepeatFrequencyRange r) => r.lowerKhz == r.upperKhz
                          ? '${(r.lowerKhz / 1000).toStringAsFixed(3)} MHz'
                          : '${(r.lowerKhz / 1000).toStringAsFixed(3)}–'
                                '${(r.upperKhz / 1000).toStringAsFixed(3)} MHz',
                    )
                    .join('\n'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text(Strings.cancelAction),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: MeshbaseColors.textSecondary, letterSpacing: 0.8),
      ),
    );
  }
}
