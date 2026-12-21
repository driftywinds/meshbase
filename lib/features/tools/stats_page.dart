import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import 'radio_trends_page.dart';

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
    CoreStats? core;
    LinkStats? link;
    PacketStats? packets;
    Object? firstError;
    try {
      core = await widget.controller.getStats(0) as CoreStats;
    } on Object catch (error) {
      firstError ??= error;
    }
    try {
      link = await widget.controller.getStats(1) as LinkStats;
    } on Object catch (error) {
      firstError ??= error;
    }
    try {
      packets = await widget.controller.getStats(2) as PacketStats;
    } on Object catch (error) {
      firstError ??= error;
    }
    if (!mounted) return;
    setState(() {
      _core = core;
      _link = link;
      _packets = packets;
      _error = core == null && link == null && packets == null
          ? '$firstError'
          : null;
      _loading = false;
    });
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
          ? const LoadingView()
          : _error != null
          ? LoadFailure(error: _error!, onRetry: _load)
          : ListView(
              padding: const EdgeInsets.only(bottom: MeshbaseSpace.xxl),
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.show_chart),
                  title: const Text('Live radio trends'),
                  subtitle: const Text('Noise floor and battery voltage'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          RadioTrendsPage(controller: widget.controller),
                    ),
                  ),
                ),
                const SectionHeader(Strings.statsCore),
                if (_core == null)
                  _unavailable()
                else
                  MeshCard(
                    children: <Widget>[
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
                  ),
                const SectionHeader(Strings.statsRadio),
                if (_link == null)
                  _unavailable()
                else
                  MeshCard(
                    children: <Widget>[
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
                  ),
                const SectionHeader(Strings.statsPackets),
                if (_packets == null)
                  _unavailable()
                else
                  MeshCard(
                    children: <Widget>[
                      _row(Strings.recvRow, '${_packets!.recv}'),
                      _row(Strings.sentRow, '${_packets!.sent}'),
                      _row(Strings.sentFloodRow, '${_packets!.sentFlood}'),
                      _row(Strings.sentDirectRow, '${_packets!.sentDirect}'),
                      _row(Strings.recvFloodRow, '${_packets!.recvFlood}'),
                      _row(Strings.recvDirectRow, '${_packets!.recvDirect}'),
                      _row(Strings.recvErrorsRow, '${_packets!.recvErrors}'),
                    ],
                  ),
              ],
            ),
    );
  }

  Widget _row(String label, String value) =>
      ValueRow(label: label, value: value, dense: true);

  Widget _unavailable() => const MeshCard(
    children: <Widget>[
      Padding(
        padding: EdgeInsets.all(MeshbaseSpace.md),
        child: Text(Strings.notAvailableOnFirmware),
      ),
    ],
  );
}
