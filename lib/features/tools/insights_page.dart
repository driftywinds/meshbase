import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/chat_message.dart';
import '../../core/mesh_insights.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../chats/outbox_page.dart';
import '../contacts/directory_page.dart';
import 'signal_info.dart';
import 'stats_page.dart';

/// Phone time can move backwards after the radio replies.
String? radioReplyAge(DateTime? reply, DateTime now) {
  if (reply == null) return null;
  if (reply.isAfter(now))
    return strings.insightsTimeUnavailableCheckThePhoneClock;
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
    final strings = context.messages;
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
                ? strings.insightsNotEnoughRecentHistory
                : strings.insightsEstimatedACKLikelihoodForTheNext(
                    _percent(probability),
                  ),
            style: theme.titleMedium,
          ),
          Text(
            strings.insightsOfEligiblePartsAcknowledgedInThis(
              estimate.acks,
              estimate.parts,
              AckEstimate.window.inDays,
            ),
          ),
          if (probability == null)
            Text(_requirements, style: theme.bodySmall)
          else
            Text(
              strings.insightsConditionsCanChangeDeliveryIsNever,
              style: theme.bodySmall,
            ),
          ExpansionTile(
            title: Text(strings.insightsHowTheEstimateWorks),
            tilePadding: EdgeInsets.zero,
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (probability != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: MeshbaseSpace.sm),
                  child: Text(_requirements, style: theme.bodySmall),
                ),
              Text(
                strings.insightsEachPartCountsSeparatelyOnlyAcknowledged,
                style: theme.bodySmall,
              ),
              const SizedBox(height: MeshbaseSpace.sm),
              Text(
                strings.insightsWeEstimateACKLikelihoodFromObserved,
                style: theme.bodySmall,
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String get _requirements =>
      strings.insightsNeedsPartsSpanningAtLeastHours(
        AckEstimate.minimumParts,
        AckEstimate.minimumSpan.inHours,
        AckEstimate.maximumAge.inHours,
      );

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
          SnackBar(
            content: Text(strings.insightsCouldnTSaveThePredictionSetting),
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
    final strings = context.messages;
    final contact = widget.contact;
    return Scaffold(
      appBar: actionAppBar(
        context,
        title: contact?.name ?? strings.settingsMeshbaseInsights,
        actions: [
          SignalInfoAction(model: radio.model, controller: radio),
          IconButton(
            tooltip: strings.refreshAction,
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
            return EmptyState(
              icon: Icons.history,
              title: strings.insightsCouldnTLoadLocalHistory,
              body: strings.insightsRefreshToTryAgain,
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
              SectionHeader(strings.insightsDirectMessagesLast7Days),
              MeshCard(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(MeshbaseSpace.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          data.submitted == 0
                              ? strings.insightsNoDirectSends
                              : strings.insightsOfAcknowledged(
                                  data.acknowledged,
                                  data.submitted,
                                ),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        if (data.submitted > 0) ...[
                          const SizedBox(height: MeshbaseSpace.md),
                          LinearProgressIndicator(
                            value: data.acknowledged / data.submitted,
                            semanticsLabel: strings.insightsAcknowledgedShare,
                          ),
                        ],
                        const SizedBox(height: MeshbaseSpace.sm),
                        Text(
                          strings.insightsEachPartCountsOnceIncludingRetries,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (data.timed > 0)
                    ValueRow(
                      label: strings.insightsMedianRoundTripTimed(data.timed),
                      value: strings.insightsMs(
                        data.medianMs!.toStringAsFixed(
                          data.medianMs! % 1 == 0 ? 0 : 1,
                        ),
                      ),
                    ),
                  if (data.retried > 0)
                    ValueRow(
                      label: strings.insightsRetriedMessagesWithACK,
                      value: strings.insightsOf(data.retryAcks, data.retried),
                    ),
                  if (data.pending > 0)
                    ValueRow(
                      label: strings.insightsStillQueued,
                      value: '${data.pending}',
                    ),
                ],
              ),
              if (contact != null &&
                  data.submitted >= 3 &&
                  data.acknowledged == 0)
                StatusBanner(
                  text: strings.insightsNoMatchingAcknowledgementsThisWeekCheck,
                ),
              if (contact != null)
                MeshCard(
                  children: [
                    SwitchListTile(
                      value: data.estimate != null,
                      onChanged: savingEstimate ? null : _toggleEstimate,
                      title: Text(
                        strings.insightsDeliveryPredictionsExperimental,
                      ),
                      subtitle: Text(
                        strings
                            .insightsEstimateAcknowledgementsLocallyForAllDirect,
                      ),
                    ),
                    if (data.estimate case final estimate?)
                      _EstimateSummary(estimate),
                  ],
                ),
              SectionHeader(strings.telemetryReceipts),
              MeshCard(
                children: [
                  ValueRow(
                    label: strings.insightsLast7Days,
                    value: '${data.received}',
                  ),
                  ValueRow(
                    label: strings.insightsPrevious7Days,
                    value: '${data.previousReceived}',
                  ),
                  if (data.lastReceipt != null)
                    ValueRow(
                      label: strings.insightsLatestThisWeek,
                      value: formatAge(data.lastReceipt!, now: now),
                    ),
                  if (peaks.length == 1 && busiest >= 3)
                    ValueRow(
                      label: strings.insightsBusiestLocalHourThisWeek,
                      value: strings.insights00Messages(
                        peaks.first.toString().padLeft(2, '0'),
                        busiest,
                      ),
                    ),
                ],
              ),
              if (data.received == 0)
                StatusBanner(text: strings.insightsNoMessagesRecordedThisWeekA),
              if (contact == null)
                ListenableBuilder(
                  listenable: radio.model,
                  builder: (context, _) => _health(context),
                ),
              Padding(
                padding: const EdgeInsets.all(MeshbaseSpace.gutter),
                child: Text(
                  strings.insightsHistorySnapshotAtTimesUse(
                    formatMessageTime(now),
                  ),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _summary(BuildContext context, MeshInsights data) {
    final time = DateTime.now();
    final connection = radio.model.connection;
    final reply = radioReplyAge(radio.session?.lastReply, time);
    final active =
        data.receivedInLastDay(time) ||
        radio.model.advertActivity(time).nodes > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: SectionHeader(strings.insightsMeshHealth)),
            const ManualHelpButton(ManualTopic.health),
          ],
        ),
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
                      strings.insightsPhoneDisconnectedFromRadio,
                    RadioConnection.connecting =>
                      strings.insightsConnectingToRadio,
                    RadioConnection.connected =>
                      strings.insightsPhoneConnectedToRadio,
                  }, style: Theme.of(context).textTheme.titleMedium),
                  if (connection == RadioConnection.connected)
                    Text(
                      reply == null
                          ? strings.insightsNoRadioReplyRecordedThisSession
                          : strings.insightsLastRadioReply(reply),
                    ),
                  Text(
                    active
                        ? strings.insightsIncomingMessagesOrAdvertsRecordedIn
                        : strings.insightsNoIncomingMessagesOrAdvertsRecorded,
                  ),
                  if (data.unconfirmed > 0)
                    Text(
                      strings.insightsUnconfirmedDirectMessagePartsInThe(
                        data.unconfirmed,
                      ),
                    ),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                    title: Text(strings.insightsTroubleshoot),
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
                ? strings.insightsWaitForTheConnectionToFinish
                : strings.insightsCheckRadioPowerAndThePhone,
          ),
        if (connected &&
            (radio.session?.lastReply == null || radio.history.errors > 0))
          Text(strings.insightsCheckTheConnectionLogBelowIf),
        if (connected && battery > 0 && battery <= threshold)
          Text(strings.insightsLastBatteryReadingMVIsAt(battery, threshold)),
        if (!active && connected)
          Text(strings.insightsCheckTheAntennaAndCompareYour),
        if (connected) ...[
          Text(strings.insightsCheckBluetoothStrengthIfUsingBluetooth),
          OutlinedButton(
            onPressed: () =>
                showSignalInfo(context, model: model, controller: radio),
            child: Text(strings.insightsOpenSignalInfo),
          ),
        ],
        if (full && radio.store != null) ...[
          Text(strings.insightsRadioContactSlotsAreFullReview),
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
            child: Text(strings.insightsReviewContactDirectory),
          ),
        ],
        if (data.unconfirmed > 0)
          Text(strings.insightsCheckDeliveryDetailsBeforeRetryingA),
        if (waiting.isNotEmpty)
          Text(
            radio.paused
                ? strings.insightsTheQueueIsPausedReviewWaiting
                : !connected
                ? strings.insightsQueuedMessagesAreWaitingForA
                : waiting.first.$1.startsWith('contact:') &&
                      radio.waitingForAckSlot
                ? strings.insightsWaitingForAnAcknowledgementSlotCheck
                : strings.insightsReviewQueueOrderExpiryAndProgress,
          ),
        if (data.unconfirmed > 0 || waiting.isNotEmpty || data.pending > 0)
          OutlinedButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => OutboxPage(radio: radio)),
            ),
            child: Text(strings.insightsReviewOutbox),
          ),
        TextButton.icon(
          onPressed: () => openManual(context, ManualTopic.troubleshooting),
          icon: const Icon(Icons.open_in_new),
          label: Text(strings.userManual),
        ),
      ],
    );
  }

  Widget _health(BuildContext context) {
    final model = radio.model;
    final device = model.device;
    final recent = model.advertActivity(DateTime.now());
    final connected = model.connection == RadioConnection.connected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(strings.insightsAdvertObservationsLast24Hours),
        MeshCard(
          children: [
            ValueRow(
              label: strings.insightsDistinctNodes,
              value: '${recent.nodes}',
            ),
            ValueRow(
              label: strings.insightsRepeaters,
              value: '${recent.repeaters}',
            ),
          ],
        ),
        SectionHeader(strings.insightsPhoneAndRadio),
        MeshCard(
          children: [
            ValueRow(
              label: strings.insightsLink,
              value: connected
                  ? (radio.usbLink
                        ? strings.insightsUSBSerial
                        : radio.manualLink
                        ? strings.insightsTCPWiFi
                        : strings.toolbarBluetoothLabel)
                  : model.connection == RadioConnection.connecting
                  ? strings.connecting
                  : strings.disconnected,
              onTap: () =>
                  showSignalInfo(context, model: model, controller: radio),
            ),
            if (device != null) ...[
              if (device.batteryMv > 0)
                ValueRow(
                  label: strings.insightsLastBatteryReading,
                  value: device.batteryLabel,
                ),
              if (device.contactCap > 0)
                ValueRow(
                  label: strings.insightsContactSlotsUsed,
                  value: strings.insightsOf2(
                    model.contacts.length,
                    device.contactCap,
                  ),
                ),
              if (device.firmwareVersion > 0)
                ValueRow(
                  label: strings.insightsProtocolVersion,
                  value: '${device.firmwareVersion}',
                ),
            ],
          ],
        ),
        SectionHeader(strings.insightsConnectionLogThisAppSession),
        MeshCard(
          children: [
            if (radioReplyAge(radio.session?.lastReply, DateTime.now())
                case final reply?)
              ValueRow(label: strings.insightsLastRadioResponse, value: reply),
            ValueRow(
              label: strings.insightsLinkLosses,
              value: '${radio.history.losses}',
            ),
            ValueRow(
              label: strings.insightsReconnectAttempts,
              value: '${radio.history.retries}',
            ),
            ValueRow(
              label: strings.insightsSessionErrors,
              value: '${radio.history.errors}',
            ),
            if (connected && device != null && device.supports(8))
              ListTile(
                title: Text(strings.insightsUptimeAndRadioStatistics),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => StatsPage(controller: radio),
                  ),
                ),
              ),
            if (radio.history.events.isNotEmpty)
              ExpansionTile(
                title: Text(strings.activityRecent),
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
              title: Text(strings.insightsCopyDiagnostics),
              subtitle: Text(strings.insightsProtocolCountsAndEventsOnly),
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
                    SnackBar(content: Text(strings.insightsDiagnosticsCopied)),
                  );
              },
            ),
          ],
        ),
        if (device != null &&
            device.contactCap > 0 &&
            model.contacts.length >= device.contactCap)
          StatusBanner(
            text: strings.insightsContactStorageIsFullReviewInactive,
          ),
      ],
    );
  }
}
