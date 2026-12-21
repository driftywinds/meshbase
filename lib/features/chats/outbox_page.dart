import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/app_model.dart';
import '../../core/chat_message.dart';
import '../../core/radio/outbox_plan.dart';
import '../../core/radio/radio_controller.dart';
import '../contacts/contact_detail_page.dart';
import 'chat_thread_page.dart' show deliveryStatusText;
import 'retry_delivery.dart';

class OutboxPage extends StatefulWidget {
  const OutboxPage({required this.radio, this.focusId, super.key});
  final RadioController radio;
  final String? focusId;
  @override
  State<OutboxPage> createState() => _OutboxPageState();
}

class _OutboxPageState extends State<OutboxPage> {
  RadioController get radio => widget.radio;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_run(radio.expirePending));
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work) async {
    try {
      await work();
    } on Object {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not complete the action. Try again.'),
          ),
        );
    }
  }

  Future<void> _action(String action, PendingSend item) async {
    final (thread, m) = item;
    final id = m.id;
    if (action == 'first') return radio.moveFirst(id);
    if (action == 'cancel') return radio.cancelPending(id);
    if (action == 'retry') return reviewRetry(context, radio.model, thread, m);
    if (action == 'route') {
      final peer = radio.model.contactById(thread.substring('contact:'.length));
      if (peer == null) return;
      await ContactDetailPage.showPathDiscovery(context, radio, peer);
      return;
    }
    if (action == 'all') {
      final cancel = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          scrollable: true,
          title: const Text('Cancel remaining parts?'),
          content: const Text(
            'Only waiting parts can be cancelled. Transmitted parts cannot be recalled.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Keep sending'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Cancel remaining'),
            ),
          ],
        ),
      );
      if (cancel == true && mounted)
        await radio.cancelPending(id, remaining: true);
      return;
    }
    final minutes = int.parse(action);
    await radio.setExpiry(
      id,
      minutes == 0 ? null : DateTime.now().add(Duration(minutes: minutes)),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([radio.model, radio.outboxChanges]),
    builder: (context, _) {
      final waiting = radio.waiting;
      final positions = {
        for (final (i, item) in waiting.indexed) item.$2.id: i + 1,
      };
      final pending = <PendingSend>[];
      final attention = <PendingSend>[];
      final batches = <String, List<ChatMessageView>>{};
      final failures = <String, int>{};
      final latestFailure = <String, String>{};
      for (final item in radio.outbound) {
        final (thread, m) = item;
        if (m.id.contains('/')) (batches[batchOf(m.id)] ??= []).add(m);
        if (m.status == MessageStatus.sending ||
            m.status == MessageStatus.sent && radio.awaitingAck(m.id)) {
          pending.add(item);
        } else if (m.status?.retryable == true) {
          attention.add(item);
          latestFailure[thread] = m.id;
          failures[thread] = (failures[thread] ?? 0) + 1;
        }
      }
      timer?.cancel();
      final deadlines =
          waiting
              .map((e) => radio.expiresAt(e.$2.id))
              .whereType<DateTime>()
              .toList()
            ..sort();
      if (deadlines.isNotEmpty && deadlines.first.isAfter(DateTime.now())) {
        timer = Timer(
          deadlines.first.difference(DateTime.now()),
          () => _run(radio.expirePending),
        );
      }
      final entries = [...pending, ...waiting, ...attention.reversed];
      final focus = entries.indexWhere((e) => e.$2.id == widget.focusId);
      if (focus > 0) entries.insert(0, entries.removeAt(focus));
      final connected = radio.model.connection == RadioConnection.connected;
      final blocked =
          waiting.isNotEmpty &&
          waiting.first.$1.startsWith('contact:') &&
          radio.waitingForAckSlot;
      return Scaffold(
        appBar: AppBar(title: const Text('Outbox')),
        body: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          itemCount: entries.length + 1,
          itemBuilder: (context, index) {
            if (index == 0)
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Pause chat sends'),
                    subtitle: Text(
                      radio.paused
                          ? 'New messages will wait here.'
                          : !connected
                          ? 'Waiting for a radio connection.'
                          : blocked
                          ? 'Waiting for an acknowledgement slot. If the radio gives no timeout, reconnect to reset the window.'
                          : 'Only waiting messages can be changed.',
                    ),
                    value: radio.paused,
                    onChanged: radio.editingOutbox
                        ? null
                        : (v) => _run(() => radio.pauseOutbox(v)),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Busy radio retries'),
                    subtitle: const Text(
                      'Direct messages only, when the radio explicitly reports a full queue.',
                    ),
                    trailing: DropdownButton<int>(
                      value: radio.retryLimit,
                      onChanged: radio.editingOutbox
                          ? null
                          : (value) {
                              if (value != null)
                                _run(() => radio.setRetryLimit(value));
                            },
                      items: [
                        for (var i = 0; i <= OutboxPlan.maxRetries; i++)
                          DropdownMenuItem(
                            value: i,
                            child: Text(i == 0 ? 'Off' : '$i'),
                          ),
                      ],
                    ),
                  ),
                  if (entries.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(child: Text('No pending messages')),
                    ),
                ],
              );
            final (thread, m) = entries[index - 1];
            final id = m.id;
            final pos = positions[id];
            final deadline = radio.expiresAt(id);
            final siblings = batches[batchOf(id)];
            final direct = thread.startsWith('contact:');
            final peer = direct
                ? radio.model.contactById(thread.substring('contact:'.length))
                : null;
            final retry =
                m.status!.retryable &&
                m.attempt < 255 &&
                (!direct ||
                    peer?.type == ContactType.chat ||
                    peer?.type == ContactType.roomServer &&
                        radio.isLoggedIn(peer!.publicKeyPrefix));
            final discover =
                retry &&
                direct &&
                connected &&
                latestFailure[thread] == id &&
                ((failures[thread] ?? 0) > 1 || m.attempt > 0);
            final batch = siblings != null;
            final accepted = siblings
                ?.where(
                  (part) =>
                      part.status == MessageStatus.acknowledged ||
                      part.status == MessageStatus.sent,
                )
                .length;
            final info = [
              if (pos != null)
                'Queue position $pos'
              else if (m.status == MessageStatus.sent)
                'Waiting for ACK'
              else
                deliveryStatusText(m.status!),
              if (pos != null && deadline != null)
                'Expires ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(deadline))}',
              if (batch)
                '$accepted of ${siblings.length} parts accepted or acknowledged',
              if (m.status!.uncertain) 'May have arrived',
            ].join(' · ');
            return Card(
              margin: const EdgeInsets.only(top: 8),
              child: ListTile(
                selected: id == widget.focusId,
                title: Text(
                  radio.model.displayTitleFor(thread),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.text, maxLines: 2, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 6),
                    Text(info, style: Theme.of(context).textTheme.labelMedium),
                    if (discover)
                      TextButton.icon(
                        onPressed: () =>
                            _run(() => _action('route', (thread, m))),
                        icon: const Icon(Icons.route_outlined),
                        label: const Text('Discover route'),
                      ),
                  ],
                ),
                trailing: pos == null && !retry
                    ? null
                    : PopupMenuButton<String>(
                        tooltip: 'Message options',
                        enabled: !radio.editingOutbox,
                        onSelected: (value) =>
                            _run(() => _action(value, (thread, m))),
                        itemBuilder: (_) => [
                          if (pos != null) ...[
                            if (pos > 1)
                              PopupMenuItem(
                                value: 'first',
                                child: Text(
                                  batch
                                      ? 'Move draft to front'
                                      : 'Move to front',
                                ),
                              ),
                            PopupMenuItem(
                              value: '15',
                              child: Text(
                                batch
                                    ? 'Expire draft in 15 min'
                                    : 'Expire in 15 min',
                              ),
                            ),
                            PopupMenuItem(
                              value: '60',
                              child: Text(
                                batch
                                    ? 'Expire draft in 1 hour'
                                    : 'Expire in 1 hour',
                              ),
                            ),
                            if (deadline != null)
                              const PopupMenuItem(
                                value: '0',
                                child: Text('Remove expiry'),
                              ),
                            PopupMenuItem(
                              value: 'cancel',
                              child: Text(
                                batch ? 'Cancel this part' : 'Cancel send',
                              ),
                            ),
                            if (batch)
                              const PopupMenuItem(
                                value: 'all',
                                child: Text('Cancel remaining parts'),
                              ),
                          ],
                          if (retry)
                            const PopupMenuItem(
                              value: 'retry',
                              child: Text('Retry'),
                            ),
                        ],
                      ),
              ),
            );
          },
        ),
      );
    },
  );
}
