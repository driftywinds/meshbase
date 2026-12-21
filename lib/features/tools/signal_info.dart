import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart'
    show ErrorCode, LinkStats, MeshcoreProtocolException;

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/error_text.dart';
import '../../core/radio/link_rssi.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';

/// Four qualitative bars for a connected BLE RSSI reading in dBm.
///
/// A presentation scale only (shown beside the exact dBm value): it is not a
/// calibrated link-quality score, a range estimate or a LoRa measurement.
int bleRssiBars(int rssi) {
  if (rssi >= -60) return 4;
  if (rssi >= -70) return 3;
  if (rssi >= -80) return 2;
  return 1;
}

/// A reusable toolbar action that opens the Signal Info bottom sheet.
///
/// The four main tabs' universal toolbar (ticket #121) can place this beside
/// their advert menu without duplicating the readout. Opening it while no
/// radio is connected is allowed and shows the no-radio state honestly.
class SignalInfoAction extends StatelessWidget {
  const SignalInfoAction({
    required this.model,
    this.controller,
    this.clock,
    this.icon = Icons.signal_cellular_alt,
    super.key,
  });

  final AppModel model;
  final RadioController? controller;

  /// Test seam for the captured-at clock; defaults to the wall clock.
  final DateTime Function()? clock;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return IconButton(
      tooltip: strings.signalInfoTitle,
      icon: Icon(icon),
      onPressed: () => showSignalInfo(
        context,
        model: model,
        controller: controller,
        clock: clock,
      ),
    );
  }
}

/// Opens the reusable Signal Info sheet over [context].
Future<void> showSignalInfo(
  BuildContext context, {
  required AppModel model,
  RadioController? controller,
  DateTime Function()? clock,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext sheetContext) =>
        SignalInfoSheet(model: model, controller: controller, clock: clock),
  );
}

/// Three separate readings, never merged into one signal claim:
///
/// * the phone↔companion-radio BLE link RSSI read from the connected
///   peripheral ([LinkRssiSource]), with qualitative bars;
/// * the radio's latest LoRa RF stats from `CMD_GET_STATS` type 1
///   (`LinkStats`, `MyMesh.cpp:1905-1955`, via [RadioController.getStats]);
/// * the latest radio battery voltage from [RadioDevice.batteryMv].
///
/// The RF stats are radio-wide, not per contact or per hop. Battery is shown
/// in volts only; the radio reports no percentage. RSSI and stats are read on
/// open and on Refresh, not polled. A failure in one group leaves the others
/// visible.
class SignalInfoSheet extends StatefulWidget {
  const SignalInfoSheet({
    required this.model,
    this.controller,
    this.clock,
    super.key,
  });

  final AppModel model;
  final RadioController? controller;

  /// Test seam for the captured-at clock; defaults to the wall clock.
  final DateTime Function()? clock;

  @override
  State<SignalInfoSheet> createState() => _SignalInfoSheetState();
}

final class _Capture<T> {
  const _Capture(this.value) : error = null;

  const _Capture.error(this.error) : value = null;

  final T? value;
  final Object? error;
}

class _SignalInfoSheetState extends State<SignalInfoSheet> {
  bool _live = false;
  bool _loading = false;
  int _generation = 0;
  DateTime? _capturedAt;
  _Capture<LinkRssiReading>? _rssi;
  _Capture<LinkStats>? _stats;

  bool get _isLive =>
      widget.controller?.isConnected == true &&
      widget.model.connection == RadioConnection.connected;

  @override
  void initState() {
    super.initState();
    widget.model.addListener(_onModelChanged);
    _live = _isLive;
    if (_live) _load();
  }

  @override
  void dispose() {
    widget.model.removeListener(_onModelChanged);
    super.dispose();
  }

  void _onModelChanged() {
    if (!mounted) return;
    final live = _isLive;
    if (live != _live) {
      _live = live;
      if (live) {
        _load();
      } else {
        _generation++;
        setState(() {
          _loading = false;
          _capturedAt = null;
          _rssi = null;
          _stats = null;
        });
      }
    } else if (live) {
      // The latest batteryMv can change while the sheet is open.
      setState(() {});
    }
  }

  Future<_Capture<T>> _capture<T>(Future<T> Function() read) async {
    try {
      return _Capture<T>(await read());
    } on Object catch (error) {
      return _Capture<T>.error(error);
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
    final controller = widget.controller;
    if (!_live || controller == null) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _capturedAt = null;
      _rssi = null;
      _stats = null;
    });
    // Both reads start together: RSSI is a phone-side BLE query while the RF
    // stats are the radio's answer to CMD_GET_STATS type 1.
    final rssiFuture = _capture<LinkRssiReading>(controller.readLinkRssi);
    final statsFuture = _capture<LinkStats>(() async {
      final stats = await controller.getStats(1);
      if (stats is! LinkStats) {
        throw StateError('Unexpected RF stats response');
      }
      return stats;
    });
    final rssi = await rssiFuture;
    final stats = await statsFuture;
    if (!mounted || generation != _generation || !_live) return;
    setState(() {
      _loading = false;
      _capturedAt = widget.clock?.call() ?? DateTime.now();
      _rssi = rssi;
      _stats = stats;
    });
  }

  static String _clockLabel(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}:'
      '${time.second.toString().padLeft(2, '0')}';

  static bool _unsupportedFirmware(Object? error) =>
      error is MeshcoreProtocolException &&
      error.errorCode == ErrorCode.unsupportedCommand;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final theme = Theme.of(context);
    final time = _capturedAt == null ? null : _clockLabel(_capturedAt!);
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MeshbaseSpace.gutter,
                0,
                MeshbaseSpace.sm,
                MeshbaseSpace.xs,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      strings.signalInfoTitle,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    key: const ValueKey<String>('signal-info-refresh'),
                    tooltip: strings.refreshAction,
                    onPressed: _live && !_loading ? _load : null,
                    icon: const Icon(Icons.refresh),
                  ),
                  IconButton(
                    key: const ValueKey<String>('signal-info-close'),
                    tooltip: strings.closeAction,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            if (!_live)
              Flexible(
                child: EmptyState(
                  icon: Icons.bluetooth_disabled,
                  title: strings.signalNoRadioTitle,
                  body: strings.signalNoRadioBody,
                ),
              )
            else if (_loading)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: MeshbaseSpace.gutter,
                  vertical: MeshbaseSpace.xxl,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                    const SizedBox(height: MeshbaseSpace.md),
                    Text(
                      strings.signalReading,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: context.palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              )
            else
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: MeshbaseSpace.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      SectionHeader(strings.signalBleSection),
                      _bleCard(time),
                      SectionHeader(strings.signalRfSection),
                      _rfStatsCard(time),
                      SectionHeader(strings.signalBatterySection),
                      _batteryCard(),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _bleCard(String? time) {
    final capture = _rssi;
    final reading = capture?.value;
    if (reading != null && reading.isAvailable) {
      final dbm = reading.dbm!;
      return MeshCard(
        children: <Widget>[
          ValueRow(
            label: strings.signalBleRssiRow,
            value: strings.signalInfoDBm(dbm),
          ),
          _BleStrength(rssi: dbm),
          if (bleRssiBars(dbm) == 1)
            Padding(
              padding: const EdgeInsets.all(MeshbaseSpace.lg),
              child: Text(strings.signalInfoWeakBluetoothSignalMoveThePhone),
            ),
          _CardNotes(
            group: 'BLE',
            provenance: time == null
                ? strings.signalBleScope
                : strings.signalBleProvenance(time),
            caveats: <String>[
              strings.signalBleScope,
              strings.signalBleBarsNote,
              if (time != null) strings.signalBleCapturedAt(time),
            ],
          ),
        ],
      );
    }
    final status = reading?.status;
    final detail = switch (status) {
      LinkRssiStatus.unsupported => strings.signalRssiUnsupported,
      LinkRssiStatus.disconnected => strings.signalRssiDisconnected,
      _ => strings.signalRssiReadError,
    };
    return MeshCard(
      children: <Widget>[
        _UnavailableNotice(
          title: strings.signalBleRssiUnavailable,
          detail: detail,
          isError: status == LinkRssiStatus.error || capture?.error != null,
        ),
      ],
    );
  }

  Widget _rfStatsCard(String? time) {
    final capture = _stats;
    final stats = capture?.value;
    if (stats != null) {
      return MeshCard(
        children: <Widget>[
          ValueRow(
            label: strings.lastRssiRow,
            value: strings.signalInfoDBm2(stats.lastRssi),
          ),
          ValueRow(
            label: strings.lastSnrRow,
            value: strings.signalInfoDB(stats.lastSnr.toStringAsFixed(2)),
          ),
          ValueRow(
            label: strings.noiseFloorRow,
            value: strings.signalInfoDBm3(stats.noiseFloor),
          ),
          _CardNotes(
            group: 'RF',
            provenance: strings.signalRfProvenance(time ?? ''),
            caveats: <String>[
              strings.signalRfScope,
              if (time != null) strings.signalRfCapturedAt(time),
            ],
          ),
        ],
      );
    }
    final error = capture?.error;
    return MeshCard(
      children: <Widget>[
        _UnavailableNotice(
          title: strings.signalRfUnavailable,
          detail: error == null
              ? strings.signalRfReadError
              : describeError(error),
          isError: !_unsupportedFirmware(error),
        ),
      ],
    );
  }

  Widget _batteryCard() {
    final device = widget.model.device;
    if (device == null) {
      return MeshCard(
        children: <Widget>[
          _UnavailableNotice(
            title: strings.signalBatteryUnavailableTitle,
            detail: strings.signalBatteryUnavailable,
          ),
        ],
      );
    }
    return MeshCard(
      children: <Widget>[
        ValueRow(label: strings.signalBatteryRow, value: device.batteryLabel),
        _CardNotes(
          group: 'battery',
          provenance: strings.signalBatteryProvenance,
          caveats: <String>[
            strings.signalBatteryScope,
            strings.signalBatteryFreshness,
          ],
        ),
      ],
    );
  }
}

/// Four small bars plus a qualitative word; the exact dBm is in the row above.
class _BleStrength extends StatelessWidget {
  const _BleStrength({required this.rssi});

  final int rssi;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final bars = bleRssiBars(rssi);
    final quality = strings.signalBleQuality(bars);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MeshbaseSpace.lg,
        MeshbaseSpace.xs,
        MeshbaseSpace.lg,
        MeshbaseSpace.md,
      ),
      child: Semantics(
        key: const ValueKey<String>('signal-ble-bars'),
        container: true,
        label: strings.signalBleBarsSemantics(bars, quality),
        child: ExcludeSemantics(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              for (var index = 0; index < 4; index++)
                Padding(
                  padding: const EdgeInsets.only(right: MeshbaseSpace.xs),
                  child: Container(
                    key: ValueKey<String>(
                      'signal-ble-bar-${index + 1}-'
                      '${index < bars ? 'on' : 'off'}',
                    ),
                    width: 5,
                    height: 7 + index * 4,
                    decoration: BoxDecoration(
                      color: index < bars
                          ? context.palette.accent
                          : context.palette.outlineStrong,
                      borderRadius: BorderRadius.circular(MeshbaseRadius.pill),
                    ),
                  ),
                ),
              const SizedBox(width: MeshbaseSpace.sm),
              Text(
                quality,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: context.palette.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardNotes extends StatefulWidget {
  const _CardNotes({
    required this.group,
    required this.provenance,
    required this.caveats,
  });

  final String group;
  final String provenance;
  final List<String> caveats;

  @override
  State<_CardNotes> createState() => _CardNotesState();
}

class _CardNotesState extends State<_CardNotes> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: context.palette.textSecondary,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MeshbaseSpace.lg,
        MeshbaseSpace.xs,
        MeshbaseSpace.lg,
        MeshbaseSpace.md,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: Text(widget.provenance, style: style)),
              IconButton(
                key: ValueKey<String>('signal-caveats-${widget.group}'),
                tooltip: strings.signalCaveatsLabel(widget.group),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: () => setState(() => _open = !_open),
                icon: Icon(_open ? Icons.expand_less : Icons.info_outline),
              ),
            ],
          ),
          if (_open)
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (
                  var index = 0;
                  index < widget.caveats.length;
                  index++
                ) ...<Widget>[
                  if (index > 0) const SizedBox(height: MeshbaseSpace.xs),
                  Text(
                    widget.caveats[index],
                    style: style,
                    key: ValueKey<String>(
                      'signal-caveat-${widget.group}-$index',
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _UnavailableNotice extends StatelessWidget {
  const _UnavailableNotice({
    required this.title,
    required this.detail,
    this.isError = false,
  });

  final String title;
  final String detail;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final iconColor = isError
        ? context.palette.danger
        : context.palette.textSecondary;
    return Padding(
      padding: const EdgeInsets.all(MeshbaseSpace.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              isError ? Icons.error_outline : Icons.info_outline,
              size: 20,
              color: iconColor,
            ),
          ),
          const SizedBox(width: MeshbaseSpace.md),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: theme.textTheme.titleSmall),
                const SizedBox(height: MeshbaseSpace.xs),
                Text(
                  detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: context.palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
