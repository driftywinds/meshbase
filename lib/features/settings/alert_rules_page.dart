import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/app_model.dart';
import '../../core/notifications.dart';
import '../../core/notifications/alert_rules.dart';
import '../../core/radio/radio_controller.dart';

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
        const SnackBar(content: Text('Choose different start and end hours.')),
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
          const SnackBar(content: Text('Could not save notification rules.')),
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Notification rules'),
      actions: [
        TextButton(onPressed: saving ? null : _save, child: const Text('Save')),
      ],
    ),
    body: AbsorbPointer(
      absorbing: saving,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 36),
        children: [
          toggle(
            'quiet',
            'Quiet hours',
            hint: 'Silence alerts and message notifications in local time.',
          ),
          if (rules.enabled.contains('quiet')) ...[
            choose(
              'From',
              rules.start,
              List.generate(24, (i) => i),
              ':00',
              (v) => rules.start = v,
            ),
            choose(
              'Until',
              rules.end,
              List.generate(24, (i) => i),
              ':00',
              (v) => rules.end = v,
            ),
          ],
          choose(
            'Cooldown per conversation or alert',
            rules.cooldown,
            [0, 1, 5, 15, 30, 60],
            ' min',
            (v) => rules.cooldown = v,
          ),
          toggle(
            'keywords',
            'Filter channel alerts by keyword',
            hint: 'Muted channels stay silent. Mention filters still apply.',
          ),
          if (rules.enabled.contains('keywords'))
            Padding(
              padding: const EdgeInsets.all(MeshbaseSpace.lg),
              child: TextFormField(
                initialValue: rules.words,
                maxLength: 256,
                onChanged: (v) => rules.words = v,
                decoration: const InputDecoration(
                  labelText: 'Comma-separated words',
                  helperText: 'Match any substring. Blank allows all.',
                ),
              ),
            ),
          if (rules.enabled.contains('keywords') &&
              widget.radio.model.channels.isNotEmpty)
            ExpansionTile(
              childrenPadding: const EdgeInsets.only(bottom: MeshbaseSpace.lg),
              title: const Text('Per-channel keywords'),
              subtitle: const Text(
                'Replace the default words for a channel. Leave blank to inherit.',
              ),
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
                            hintText: 'Comma-separated words',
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
            title: const Text('Conversation sounds'),
            subtitle: const Text(
              'Open Android settings for a conversation. Changes apply immediately.',
            ),
            children: [
              if (widget.radio.model.chatList.isEmpty)
                const ListTile(title: Text('No conversations')),
              for (final entry in widget.radio.model.chatList)
                if (!entry.key.startsWith('cli:'))
                  ListTile(
                    title: Text(widget.radio.model.displayTitleFor(entry.key)),
                    trailing: const Icon(Icons.open_in_new),
                    onTap: () async {
                      final opened = await ChatNotifications.configureSound(
                        entry.key,
                      );
                      if (!opened && context.mounted)
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Conversation sounds require Android 8 or later.',
                            ),
                          ),
                        );
                    },
                  ),
            ],
          ),
          ExpansionTile(
            title: const Text('Priority contacts'),
            subtitle: const Text(
              'Allow direct messages during quiet hours and cooldowns. Mutes still apply.',
            ),
            children: [
              if (widget.radio.model.contacts.isEmpty)
                const ListTile(title: Text('No contacts')),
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
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Local alerts use observations while Meshbase runs. No extra radio requests are made.',
            ),
          ),
          const ListTile(
            title: Text('Activity summary'),
            subtitle: Text(
              'Previous day or Monday–Sunday. After 09:00 local time when the app runs. Muted chats are excluded.',
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              children: [
                for (final entry in const {
                  'off': 'Off',
                  'day': 'Daily',
                  'week': 'Weekly',
                }.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: rules.digest == entry.key,
                    onSelected: (_) => setState(() => rules.digest = entry.key),
                  ),
              ],
            ),
          ),
          toggle('favourite', 'Favourite advert received'),
          toggle('repeater', 'Repeater advert received'),
          if (rules.enabled.contains('repeater')) ...[
            toggle(
              'selectedRepeaters',
              'Only specific repeaters',
              hint: 'Favourite alerts remain separate.',
            ),
            if (rules.enabled.contains('selectedRepeaters'))
              ExpansionTile(
                title: Text('Selected repeaters (${rules.repeaters.length})'),
                children: [
                  if (!widget.radio.model.contacts.any(
                    (c) => c.type == ContactType.repeater,
                  ))
                    const ListTile(title: Text('No saved repeaters')),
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
                      child: const Text('Clear selection'),
                    ),
                ],
              ),
          ],
          toggle(
            'battery',
            'Low radio voltage',
            hint: 'Checked on connection and device refresh. Set a threshold appropriate for your radio.',
          ),
          if (rules.enabled.contains('battery'))
            choose(
              'At or below',
              rules.battery,
              [for (var i = 2800; i <= 4200; i += 100) i],
              ' mV',
              (v) => rules.battery = v,
            ),
          toggle('lost', 'Connection lost'),
          if (rules.enabled.contains('lost'))
            choose(
              'Disconnected for',
              rules.disconnect,
              [1, 5, 15, 30, 60],
              ' min',
              (v) => rules.disconnect = v,
            ),
          toggle('expiry', 'Queued message expired'),
          toggle('telemetry', 'Sensor threshold or stale reading'),
        ],
      ),
    ),
  );
}
