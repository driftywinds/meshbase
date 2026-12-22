import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../core/app_model.dart';
import '../../core/notifications.dart';
import '../../core/notifications/alert_rules.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';

class AlertRulesPage extends StatefulWidget {
  const AlertRulesPage({required this.radio, super.key});
  final RadioController radio;
  @override
  State<AlertRulesPage> createState() => _AlertRulesPageState();
}

class _AlertRulesPageState extends State<AlertRulesPage> {
  late final rules = AlertRules.parse(widget.radio.alertRules.encode());
  bool saving = false;

  Future<void> _save() async {
    if (saving) return;
    if (rules.enabled.contains('quiet') && rules.start == rules.end) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(strings.alertRulesChooseDifferentStartAndEndHours),
        ),
      );
      return;
    }
    setState(() => saving = true);
    try {
      await widget.radio.saveAlertRules(rules);
      if (mounted) Navigator.pop(context);
    } on Object {
      if (mounted) {
        setState(() => saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(strings.alertRulesCouldNotSaveNotificationRules),
          ),
        );
      }
    }
  }

  Widget toggle(String id, String label, {String? hint}) =>
      SwitchListTile.adaptive(
        title: Text(label),
        subtitle: hint == null ? null : Text(hint),
        value: rules.enabled.contains(id),
        onChanged: (v) => setState(
          () => v ? rules.enabled.add(id) : rules.enabled.remove(id),
        ),
      );
  Widget choose(
    String label,
    int value,
    List<int> options,
    String suffix,
    void Function(int) set,
  ) => ListTile(
    title: Text(label),
    trailing: DropdownButton<int>(
      value: value,
      items: [
        for (final v in options)
          DropdownMenuItem(value: v, child: Text('$v$suffix')),
      ],
      onChanged: (v) {
        if (v != null) setState(() => set(v));
      },
    ),
  );
  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Scaffold(
      appBar: AppBar(
        title: AdaptiveTitle(strings.alertRulesNotificationRules),
        actions: [
          TextButton(
            onPressed: saving ? null : _save,
            child: Text(strings.saveAction),
          ),
        ],
      ),
      body: AbsorbPointer(
        absorbing: saving,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 36),
          children: [
            toggle(
              'quiet',
              strings.alertRulesQuietHours,
              hint: strings.alertRulesSilenceAlertsAndMessageNotificationsIn,
            ),
            if (rules.enabled.contains('quiet')) ...[
              choose(
                strings.messageInfoFromLabel,
                rules.start,
                List.generate(24, (i) => i),
                ':00',
                (v) => rules.start = v,
              ),
              choose(
                strings.alertRulesUntil,
                rules.end,
                List.generate(24, (i) => i),
                ':00',
                (v) => rules.end = v,
              ),
            ],
            choose(
              strings.alertRulesCooldownPerConversationOrAlert,
              rules.cooldown,
              [0, 1, 5, 15, 30, 60],
              strings.alertRulesMin,
              (v) => rules.cooldown = v,
            ),
            toggle(
              'keywords',
              strings.alertRulesFilterChannelAlertsByKeyword,
              hint: strings.alertRulesMutedChannelsStaySilentMentionFilters,
            ),
            if (rules.enabled.contains('keywords'))
              Padding(
                padding: const EdgeInsets.all(MeshbaseSpace.lg),
                child: TextFormField(
                  initialValue: rules.words,
                  maxLength: 256,
                  onChanged: (v) => rules.words = v,
                  decoration: InputDecoration(
                    labelText: strings.alertRulesCommaSeparatedWords,
                    helperText:
                        strings.alertRulesMatchAnySubstringBlankAllowsAll,
                  ),
                ),
              ),
            if (rules.enabled.contains('keywords') &&
                widget.radio.model.channels.isNotEmpty)
              ExpansionTile(
                childrenPadding: const EdgeInsets.only(
                  bottom: MeshbaseSpace.lg,
                ),
                title: Text(strings.alertRulesPerChannelKeywords),
                subtitle: Text(strings.alertRulesReplaceTheDefaultWordsForA),
                children: [
                  for (final channel in widget.radio.model.channels)
                    Padding(
                      padding: const EdgeInsets.only(
                        left: MeshbaseSpace.gutter,
                        right: MeshbaseSpace.gutter,
                        top: MeshbaseSpace.lg,
                      ),
                      child: Builder(
                        builder: (_) {
                          final key = AlertRules.scope(
                            channel.key,
                            channel.name,
                            channel.hash,
                          );
                          return TextFormField(
                            key: ValueKey(key),
                            initialValue: rules.channelWords[key],
                            maxLength: 256,
                            decoration: InputDecoration(
                              labelText: channel.name,
                              hintText: strings.alertRulesCommaSeparatedWords,
                            ),
                            onChanged: (v) {
                              if (v.split(',').every((s) => s.trim().isEmpty)) {
                                rules.channelWords.remove(key);
                              } else {
                                rules.channelWords[key] = v;
                              }
                            },
                          );
                        },
                      ),
                    ),
                ],
              ),
            ExpansionTile(
              title: Text(strings.alertRulesConversationSounds),
              subtitle: Text(
                strings.alertRulesOpenAndroidSettingsForAConversation,
              ),
              children: [
                if (widget.radio.model.chatList.isEmpty)
                  ListTile(title: Text(strings.alertRulesNoConversations)),
                for (final entry in widget.radio.model.chatList)
                  if (!entry.key.startsWith('cli:'))
                    ListTile(
                      title: Text(
                        widget.radio.model.displayTitleFor(entry.key),
                      ),
                      trailing: const Icon(Icons.open_in_new),
                      onTap: () async {
                        final opened = await ChatNotifications.configureSound(
                          entry.key,
                        );
                        if (!opened && context.mounted)
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                strings
                                    .alertRulesConversationSoundsRequireAndroid8Or,
                              ),
                            ),
                          );
                      },
                    ),
              ],
            ),
            ExpansionTile(
              title: Text(strings.alertRulesPriorityContacts),
              subtitle: Text(
                strings.alertRulesAllowDirectMessagesDuringQuietHours,
              ),
              children: [
                if (widget.radio.model.contacts.isEmpty)
                  ListTile(title: Text(strings.alertRulesNoContacts)),
                for (final c in widget.radio.model.contacts)
                  CheckboxListTile(
                    title: Text(c.displayName),
                    subtitle: Text(c.publicKeyPrefix),
                    value: rules.priority.contains(c.publicKeyHex),
                    onChanged: (v) => setState(
                      () => v == true
                          ? rules.priority.add(c.publicKeyHex)
                          : rules.priority.remove(c.publicKeyHex),
                    ),
                  ),
              ],
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                strings.alertRulesLocalAlertsUseObservationsWhileMeshbase,
              ),
            ),
            ListTile(
              title: Text(strings.alertRulesActivitySummary),
              subtitle: Text(
                strings.alertRulesPreviousDayOrMondaySundayAfter0900,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final entry in {
                    'off': strings.outboxOff,
                    'day': strings.alertRulesDaily,
                    'week': strings.alertRulesWeekly,
                  }.entries)
                    ChoiceChip(
                      label: Text(entry.value),
                      selected: rules.digest == entry.key,
                      onSelected: (_) =>
                          setState(() => rules.digest = entry.key),
                    ),
                ],
              ),
            ),
            toggle('favourite', strings.alertRulesFavouriteAdvertReceived),
            toggle('repeater', strings.alertRulesRepeaterAdvertReceived),
            if (rules.enabled.contains('repeater')) ...[
              toggle(
                'selectedRepeaters',
                strings.alertRulesOnlySpecificRepeaters,
                hint: strings.alertRulesFavouriteAlertsRemainSeparate,
              ),
              if (rules.enabled.contains('selectedRepeaters'))
                ExpansionTile(
                  title: Text(
                    strings.alertRulesSelectedRepeaters(rules.repeaters.length),
                  ),
                  children: [
                    if (!widget.radio.model.contacts.any(
                      (c) => c.type == ContactType.repeater,
                    ))
                      ListTile(title: Text(strings.alertRulesNoSavedRepeaters)),
                    for (final c in widget.radio.model.contacts.where(
                      (c) => c.type == ContactType.repeater,
                    ))
                      CheckboxListTile(
                        value: rules.repeaters.contains(c.publicKeyHex),
                        title: Text(c.displayName),
                        subtitle: Text(c.publicKeyPrefix),
                        onChanged: (v) => setState(
                          () => v == true
                              ? rules.repeaters.add(c.publicKeyHex)
                              : rules.repeaters.remove(c.publicKeyHex),
                        ),
                      ),
                    if (rules.repeaters.isNotEmpty)
                      TextButton(
                        onPressed: () => setState(rules.repeaters.clear),
                        child: Text(strings.alertRulesClearSelection),
                      ),
                  ],
                ),
            ],
            toggle(
              'battery',
              strings.alertRulesLowRadioVoltage,
              hint: strings.alertRulesCheckedOnConnectionAndDeviceRefresh,
            ),
            if (rules.enabled.contains('battery'))
              choose(
                strings.alertRulesAtOrBelow,
                rules.battery,
                [for (var i = 2800; i <= 4200; i += 100) i],
                strings.alertRulesMV,
                (v) => rules.battery = v,
              ),
            toggle('lost', strings.alertRulesConnectionLost),
            if (rules.enabled.contains('lost'))
              choose(
                strings.alertRulesDisconnectedFor,
                rules.disconnect,
                [1, 5, 15, 30, 60],
                strings.alertRulesMin,
                (v) => rules.disconnect = v,
              ),
            toggle('expiry', strings.alertRulesQueuedMessageExpired),
            toggle(
              'telemetry',
              strings.alertRulesSensorThresholdOrStaleReading,
            ),
          ],
        ),
      ),
    );
  }
}
