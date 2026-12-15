import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';

/// Core, radio and packet counters from `CMD_GET_STATS`.
class StatsPage extends StatefulWidget {
  const StatsPage({required this.controller, super.key});

  final RadioController controller;

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  bool _loading = true;
  String? _error;
  CoreStats? _core;
  LinkStats? _link;
  PacketStats? _packets;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<Object>(<Future<Object>>[
        widget.controller.getStats(0),
        widget.controller.getStats(1),
        widget.controller.getStats(2),
      ]);
      if (!mounted) return;
      setState(() {
        _core = results[0] as CoreStats;
        _link = results[1] as LinkStats;
        _packets = results[2] as PacketStats;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = '$error';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(Strings.statsTitle),
        actions: <Widget>[
          IconButton(
            tooltip: Strings.refreshAction,
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text('${Strings.loadFailed}: $_error'),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _load,
                      child: const Text(Strings.refreshAction),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              children: <Widget>[
                const _Header(Strings.statsCore),
                if (_core != null) ...<Widget>[
                  _row(Strings.batteryLabel, '${_core!.batteryMv} mV'),
                  _row(
                    Strings.uptimeRow,
                    Strings.statsSeconds(_core!.uptimeSeconds),
                  ),
                  _row(Strings.errFlagsRow, '${_core!.errFlags}'),
                  _row(
                    Strings.outboundQueueRow,
                    '${_core!.outboundQueueLength}',
                  ),
                ],
                const _Header(Strings.statsRadio),
                if (_link != null) ...<Widget>[
                  _row(Strings.noiseFloorRow, '${_link!.noiseFloor} dBm'),
                  _row(Strings.lastRssiRow, '${_link!.lastRssi} dBm'),
                  _row(
                    Strings.lastSnrRow,
                    '${_link!.lastSnr.toStringAsFixed(2)} dB',
                  ),
                  _row(
                    Strings.txAirRow,
                    Strings.statsSeconds(_link!.txAirSeconds),
                  ),
                  _row(
                    Strings.rxAirRow,
                    Strings.statsSeconds(_link!.rxAirSeconds),
                  ),
                ],
                const _Header(Strings.statsPackets),
                if (_packets != null) ...<Widget>[
                  _row(Strings.recvRow, '${_packets!.recv}'),
                  _row(Strings.sentRow, '${_packets!.sent}'),
                  _row(Strings.sentFloodRow, '${_packets!.sentFlood}'),
                  _row(Strings.sentDirectRow, '${_packets!.sentDirect}'),
                  _row(Strings.recvFloodRow, '${_packets!.recvFlood}'),
                  _row(Strings.recvDirectRow, '${_packets!.recvDirect}'),
                  _row(Strings.recvErrorsRow, '${_packets!.recvErrors}'),
                ],
              ],
            ),
    );
  }

  Widget _row(String label, String value) {
    return ListTile(
      dense: true,
      title: Text(label),
      trailing: Text(
        value,
        style: const TextStyle(color: MeshbaseColors.textSecondary),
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
