import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/chat_message.dart';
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
    final strings = context.messages;
    return Scaffold(
      appBar: AppBar(
        title: AdaptiveTitle(strings.statsTitle),
        actions: <Widget>[
          IconButton(
            tooltip: strings.refreshAction,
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
                  title: Text(strings.radioTrendsLiveRadioTrends),
                  subtitle: Text(strings.statsNoiseFloorAndBatteryVoltage),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          RadioTrendsPage(controller: widget.controller),
                    ),
                  ),
                ),
                SectionHeader(strings.statsCore),
                if (_core == null)
                  _unavailable()
                else
                  MeshCard(
                    children: <Widget>[
                      _row(
                        strings.batteryLiveStatsLabel,
                        formatVolts(_core!.batteryMv),
                      ),
                      _row(
                        strings.uptimeRow,
                        formatDuration(Duration(seconds: _core!.uptimeSeconds)),
                      ),
                      _row(strings.errFlagsRow, '${_core!.errFlags}'),
                      _row(
                        strings.outboundQueueRow,
                        '${_core!.outboundQueueLength}',
                      ),
                    ],
                  ),
                SectionHeader(strings.statsRadio),
                if (_link == null)
                  _unavailable()
                else
                  MeshCard(
                    children: <Widget>[
                      _row(
                        strings.noiseFloorRow,
                        strings.statsDBm(_link!.noiseFloor),
                      ),
                      _row(
                        strings.lastRssiRow,
                        strings.statsDBm(_link!.lastRssi),
                      ),
                      _row(
                        strings.lastSnrRow,
                        strings.statsDB(_link!.lastSnr.toStringAsFixed(2)),
                      ),
                      _row(
                        strings.txAirRow,
                        formatDuration(Duration(seconds: _link!.txAirSeconds)),
                      ),
                      _row(
                        strings.rxAirRow,
                        formatDuration(Duration(seconds: _link!.rxAirSeconds)),
                      ),
                    ],
                  ),
                SectionHeader(strings.statsPackets),
                if (_packets == null)
                  _unavailable()
                else
                  MeshCard(
                    children: <Widget>[
                      _row(strings.recvRow, '${_packets!.recv}'),
                      _row(strings.sentRow, '${_packets!.sent}'),
                      _row(strings.sentFloodRow, '${_packets!.sentFlood}'),
                      _row(strings.sentDirectRow, '${_packets!.sentDirect}'),
                      _row(strings.recvFloodRow, '${_packets!.recvFlood}'),
                      _row(strings.recvDirectRow, '${_packets!.recvDirect}'),
                      _row(strings.recvErrorsRow, '${_packets!.recvErrors}'),
                    ],
                  ),
              ],
            ),
    );
  }

  Widget _row(String label, String value) =>
      ValueRow(label: label, value: value, dense: true);

  Widget _unavailable() => MeshCard(
    children: <Widget>[
      Padding(
        padding: const EdgeInsets.all(MeshbaseSpace.md),
        child: Text(strings.notAvailableOnFirmware),
      ),
    ],
  );
}
