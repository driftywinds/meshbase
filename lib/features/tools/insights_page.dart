import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/chat_message.dart';
import '../../core/heard_node.dart';
import '../../core/mesh_insights.dart';
import '../../core/radio/radio_controller.dart';
import '../chats/outbox_page.dart';
import '../contacts/directory_page.dart';
import 'signal_info.dart';
import 'stats_page.dart';

/// Phone time can move backwards after the radio replies.
String? radioReplyAge(DateTime? reply, DateTime now) {
  if (reply == null) return null;
  if (reply.isAfter(now)) return 'Time unavailable. Check the phone clock.';
  return formatAge(reply, now: now);
}

class InsightsPage extends StatefulWidget {
  const InsightsPage({required this.radio, this.contact, super.key});
  final RadioController radio;
  final ContactView? contact;
  @override
  State<InsightsPage> createState() => _InsightsPageState();
}

class _EstimateSummary extends StatelessWidget {
  const _EstimateSummary(this.estimate);
  final AckEstimate estimate;

  @override
  Widget build(BuildContext context) {
    final probability = estimate.probability;
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(MeshbaseSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MeshbaseSpace.sm,
        children: [
          Text(
            probability == null
                ? 'Not enough recent history'
                : '${_percent(probability)} estimated ACK likelihood for the next part',
            style: theme.titleMedium,
          ),
          Text(
            '${estimate.acks} of ${estimate.parts} eligible parts acknowledged in this chat over the last ${AckEstimate.window.inDays} days.',
          ),
          if (probability == null)
            Text(_requirements, style: theme.bodySmall)
          else
            Text(
              'Conditions can change. Delivery is never guaranteed.',
              style: theme.bodySmall,
            ),
          ExpansionTile(
            title: const Text('How the estimate works'),
            tilePadding: EdgeInsets.zero,
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (probability != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: MeshbaseSpace.sm),
                  child: Text(_requirements, style: theme.bodySmall),
                ),
              Text(
                'Each part counts separately. Only acknowledged or unconfirmed parts with a recorded ACK request count. Retried parts are excluded. Frequent retries can make the estimate look too optimistic. A message can arrive even if its ACK is missing.',
                style: theme.bodySmall,
              ),
              const SizedBox(height: MeshbaseSpace.sm),
              Text(
                'We estimate ACK likelihood from observed chat history. Adding one success and one miss pulls small samples toward 50%. This chat can include nodes with the same key prefix.',
                style: theme.bodySmall,
              ),
            ],
          ),
        ],
      ),
    );
  }

  static final _requirements =
      'Needs ${AckEstimate.minimumParts} parts spanning at least ${AckEstimate.minimumSpan.inHours} hours, with one in the last ${AckEstimate.maximumAge.inHours} hours.';

  String _percent(double probability) => switch ((probability * 100).round()) {
    0 => '<1%',
    100 => '>99%',
    final value => '$value%',
  };
}

class _InsightsPageState extends State<InsightsPage> {
  late DateTime now;
  late Future<MeshInsights?> snapshot;
  RadioController get radio => widget.radio;
  bool savingEstimate = false;

  Future<void> _toggleEstimate(bool enabled) async {
    if (savingEstimate) return;
    setState(() => savingEstimate = true);
    try {
      await radio.store!.setAckEstimates(enabled);
      if (mounted) setState(load);
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Couldn’t save the prediction setting.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => savingEstimate = false);
    }
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  void load() {
    now = DateTime.now();
    snapshot =
        radio.store?.insights(now, contactKey: widget.contact?.key) ??
        Future.value();
  }

  @override
  Widget build(BuildContext context) {
    final contact = widget.contact;
    return Scaffold(
      appBar: AppBar(
        title: Text(contact?.name ?? 'Meshbase Insights'),
        actions: [
          SignalInfoAction(model: radio.model, controller: radio),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: savingEstimate ? null : () => setState(load),
          ),
        ],
      ),
      body: FutureBuilder<MeshInsights?>(
        future: snapshot,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done)
            return const Center(child: CircularProgressIndicator());
          final data = snap.data;
          if (data == null)
            return const EmptyState(
              icon: Icons.history,
              title: 'Couldn’t load local history',
              body: 'Refresh to try again.',
              isError: true,
            );
          final busiest = data.hourly.reduce((a, b) => a > b ? a : b);
          final peaks = [
            for (var i = 0; i < 24; i++)
              if (data.hourly[i] == busiest) i,
          ];
          return ListView(
            padding: const EdgeInsets.only(bottom: MeshbaseSpace.xxl),
            children: [
              if (contact == null)
                ListenableBuilder(
                  listenable: radio.model,
                  builder: (context, _) => _summary(context, data),
                ),
              const SectionHeader('Direct messages · Last 7 days'),
              MeshCard(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(MeshbaseSpace.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          data.submitted == 0
                              ? 'No direct sends'
                              : '${data.acknowledged} of ${data.submitted} acknowledged',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        if (data.submitted > 0) ...[
                          const SizedBox(height: MeshbaseSpace.md),
                          LinearProgressIndicator(
                            value: data.acknowledged / data.submitted,
                            semanticsLabel: 'Acknowledged share',
                          ),
                        ],
                        const SizedBox(height: MeshbaseSpace.sm),
                        Text(
                          'Each part counts once, including retries. A missing acknowledgement does not prove a message was lost.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (data.timed > 0)
                    ValueRow(
                      label: 'Median round trip · ${data.timed} timed',
                      value:
                          '${data.medianMs!.toStringAsFixed(data.medianMs! % 1 == 0 ? 0 : 1)} ms',
                    ),
                  if (data.retried > 0)
                    ValueRow(
                      label: 'Retried messages with ACK',
                      value: '${data.retryAcks} of ${data.retried}',
                    ),
                  if (data.pending > 0)
                    ValueRow(label: 'Still queued', value: '${data.pending}'),
                ],
              ),
              if (contact != null &&
                  data.submitted >= 3 &&
                  data.acknowledged == 0)
                const StatusBanner(
                  text: 'No matching acknowledgements this week. Check the saved route before retrying.',
                ),
              if (contact != null)
                MeshCard(
                  children: [
                    SwitchListTile(
                      value: data.estimate != null,
                      onChanged: savingEstimate ? null : _toggleEstimate,
                      title: const Text('Delivery predictions · Experimental'),
                      subtitle: const Text(
                        'Estimate acknowledgements locally for all direct chats.',
                      ),
                    ),
                    if (data.estimate case final estimate?)
                      _EstimateSummary(estimate),
                  ],
                ),
              const SectionHeader('Received on this phone'),
              MeshCard(
                children: [
                  ValueRow(label: 'Last 7 days', value: '${data.received}'),
                  ValueRow(
                    label: 'Previous 7 days',
                    value: '${data.previousReceived}',
                  ),
                  if (data.lastReceipt != null)
                    ValueRow(
                      label: 'Latest this week',
                      value: formatAge(data.lastReceipt!, now: now),
                    ),
                  if (peaks.length == 1 && busiest >= 3)
                    ValueRow(
                      label: 'Busiest local hour this week',
                      value:
                          '${peaks.first.toString().padLeft(2, '0')}:00 · $busiest messages',
                    ),
                ],
              ),
              if (data.received == 0)
                const StatusBanner(
                  text: 'No messages recorded this week. A quiet history can also mean the phone was disconnected.',
                ),
              if (contact == null)
                ListenableBuilder(
                  listenable: radio.model,
                  builder: (context, _) => _health(context),
                ),
              Padding(
                padding: const EdgeInsets.all(MeshbaseSpace.gutter),
                child: Text(
                  'History snapshot at ${formatMessageTime(now)}. Times use this phone’s clock. Clearing history removes the corresponding observations.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  List<HeardNode> _recentNodes(DateTime time) {
    final clock = time.millisecondsSinceEpoch ~/ 1000;
    return radio.model.heardNodes
        .where(
          (node) =>
              node.appObserved &&
              node.lastObservedAt <= clock &&
              node.lastObservedAt > clock - const Duration(hours: 24).inSeconds,
        )
        .toList();
  }

  Widget _summary(BuildContext context, MeshInsights data) {
    final time = DateTime.now();
    final connection = radio.model.connection;
    final reply = radioReplyAge(radio.session?.lastReply, time);
    final active =
        data.receivedInLastDay(time) || _recentNodes(time).isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('Mesh health'),
        MeshCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(MeshbaseSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: MeshbaseSpace.sm,
                children: [
                  Text(switch (connection) {
                    RadioConnection.disconnected =>
                      'Phone disconnected from radio',
                    RadioConnection.connecting => 'Connecting to radio…',
                    RadioConnection.connected => 'Phone connected to radio',
                  }, style: Theme.of(context).textTheme.titleMedium),
                  if (connection == RadioConnection.connected)
                    Text(
                      reply == null
                          ? 'No radio reply recorded this session.'
                          : 'Last radio reply: $reply',
                    ),
                  Text(
                    active
                        ? 'Incoming messages or adverts recorded in the last 24 hours.'
                        : 'No incoming messages or adverts recorded in 24 hours. The mesh may still be active.',
                  ),
                  if (data.unconfirmed > 0)
                    Text(
                      'Unconfirmed direct message parts in the last 7 days: ${data.unconfirmed}. They may still have arrived.',
                    ),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                    title: const Text('Troubleshoot'),
                    children: [
                      ListenableBuilder(
                        listenable: radio.outboxChanges,
                        builder: (context, _) =>
                            _guidance(context, data, active),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _guidance(BuildContext context, MeshInsights data, bool active) {
    final model = radio.model;
    final connected = model.connection == RadioConnection.connected;
    final device = model.device;
    final waiting = radio.waiting;
    final battery = device?.batteryMv ?? 0;
    final threshold = radio.alertRules.battery;
    final full =
        device != null &&
        device.contactCap > 0 &&
        model.contacts.length >= device.contactCap;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: MeshbaseSpace.md,
      children: [
        if (!connected)
          Text(
            model.connection == RadioConnection.connecting
                ? 'Wait for the connection to finish before checking signal levels.'
                : 'Check radio power and the phone connection. Reconnect before testing the mesh.',
          ),
        if (connected &&
            (radio.session?.lastReply == null || radio.history.errors > 0))
          const Text(
            'Check the connection log below. If Signal info still gets no response, check power and reconnect.',
          ),
        if (connected && battery > 0 && battery <= threshold)
          Text(
            'Last battery reading $battery mV is at or below the $threshold mV alert threshold. Check the power supply and charge the radio if needed.',
          ),
        if (!active && connected)
          const Text(
            'Check the antenna and compare your tuning profile with a nearby node. A quiet channel alone does not indicate a fault.',
          ),
        if (connected) ...[
          const Text(
            'Check Bluetooth strength if using Bluetooth. Compare the noise floor with your usual readings at this location. If higher, move away from nearby electronics and check again.',
          ),
          OutlinedButton(
            onPressed: () =>
                showSignalInfo(context, model: model, controller: radio),
            child: const Text('Open Signal info'),
          ),
        ],
        if (full && radio.store != null) ...[
          const Text(
            'Radio contact slots are full. Review saved contacts before archiving any.',
          ),
          OutlinedButton(
            onPressed: () {
              if (model.device == device && radio.store != null) {
                Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => DirectoryPage(radio: radio),
                  ),
                );
              }
            },
            child: const Text('Review contact directory'),
          ),
        ],
        if (data.unconfirmed > 0)
          const Text(
            'Check delivery details before retrying. A retry can duplicate a message. If the same contact repeatedly misses acknowledgements, review their saved path.',
          ),
        if (waiting.isNotEmpty)
          Text(
            radio.paused
                ? 'The queue is paused. Review waiting messages before resuming.'
                : !connected
                ? 'Queued messages are waiting for a radio connection.'
                : waiting.first.$1.startsWith('contact:') &&
                      radio.waitingForAckSlot
                ? 'Waiting for an acknowledgement slot. Check earlier sends before retrying.'
                : 'Review queue order, expiry and progress in Outbox.',
          ),
        if (data.unconfirmed > 0 || waiting.isNotEmpty || data.pending > 0)
          OutlinedButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => OutboxPage(radio: radio)),
            ),
            child: const Text('Review Outbox'),
          ),
      ],
    );
  }

  Widget _health(BuildContext context) {
    final model = radio.model;
    final device = model.device;
    final recent = _recentNodes(DateTime.now());
    final connected = model.connection == RadioConnection.connected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('Advert observations · Last 24 hours'),
        MeshCard(
          children: [
            ValueRow(label: 'Distinct nodes', value: '${recent.length}'),
            ValueRow(
              label: 'Repeaters',
              value:
                  '${recent.where((n) => n.type == ContactType.repeater).length}',
            ),
          ],
        ),
        const SectionHeader('Phone and radio'),
        MeshCard(
          children: [
            ValueRow(
              label: 'Link',
              value: connected
                  ? (radio.usbLink
                        ? 'USB serial'
                        : radio.manualLink
                        ? 'TCP / Wi-Fi'
                        : 'Bluetooth')
                  : model.connection == RadioConnection.connecting
                  ? 'Connecting'
                  : 'Disconnected',
              onTap: () =>
                  showSignalInfo(context, model: model, controller: radio),
            ),
            if (device != null) ...[
              if (device.batteryMv > 0)
                ValueRow(
                  label: 'Last battery reading',
                  value: device.batteryLabel,
                ),
              if (device.contactCap > 0)
                ValueRow(
                  label: 'Contact slots used',
                  value: '${model.contacts.length} of ${device.contactCap}',
                ),
              if (device.firmwareVersion > 0)
                ValueRow(
                  label: 'Protocol version',
                  value: '${device.firmwareVersion}',
                ),
            ],
          ],
        ),
        const SectionHeader('Connection log · This app session'),
        MeshCard(
          children: [
            if (radioReplyAge(radio.session?.lastReply, DateTime.now())
                case final reply?)
              ValueRow(label: 'Last radio response', value: reply),
            ValueRow(label: 'Link losses', value: '${radio.history.losses}'),
            ValueRow(
              label: 'Reconnect attempts',
              value: '${radio.history.retries}',
            ),
            ValueRow(label: 'Session errors', value: '${radio.history.errors}'),
            if (connected && device != null && device.supports(8))
              ListTile(
                title: const Text('Uptime and radio statistics'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => StatsPage(controller: radio),
                  ),
                ),
              ),
            if (radio.history.events.isNotEmpty)
              ExpansionTile(
                title: const Text('Recent events'),
                children: [
                  for (final item in radio.history.events)
                    ValueRow(
                      label: item.event.label,
                      value:
                          '${formatListTimestamp(item.time)} · ${formatMessageTime(item.time)}',
                    ),
                ],
              ),
            ListTile(
              leading: const Icon(Icons.copy_outlined),
              title: const Text('Copy diagnostics'),
              subtitle: const Text('Protocol, counts and events only'),
              onTap: () async {
                await Clipboard.setData(
                  ClipboardData(
                    text: radio.history.report(
                      protocol: device?.firmwareVersion,
                    ),
                  ),
                );
                if (context.mounted)
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Diagnostics copied')),
                  );
              },
            ),
          ],
        ),
        if (device != null &&
            device.contactCap > 0 &&
            model.contacts.length >= device.contactCap)
          const StatusBanner(
            text: 'Contact storage is full. Review inactive contacts before adding another.',
          ),
      ],
    );
  }
}
