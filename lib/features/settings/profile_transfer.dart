import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/notifications.dart';
import '../../core/profile_link.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/tuning_profile.dart';

class ProfileRow extends StatelessWidget {
  const ProfileRow({
    required this.link,
    required this.apply,
    required this.remove,
    super.key,
  });
  final ProfileLink link;
  final VoidCallback apply, remove;
  Future<void> _share(BuildContext context) async {
    final String value;
    try {
      value = link.encoded;
    } on Object {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This profile cannot be shared. Check its name and tuning.',
          ),
        ),
      );
      return;
    }
    try {
      if (await ChatNotifications.channel.invokeMethod<bool>('shareProfile', {
            'link': value,
          }) ==
          true)
        return;
    } on PlatformException {
      // The share target was unavailable. Offer copy below.
    } on MissingPluginException {
      // Desktop hosts use the same copy fallback.
    }
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: const Text('Share tuning profile'),
        content: SelectableText(value),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                await Clipboard.setData(ClipboardData(text: value));
                if (dialog.mounted) Navigator.pop(dialog);
              } on Object {
                if (context.mounted)
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Select the link to copy it manually.'),
                    ),
                  );
              }
            },
            child: const Text('Copy link'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Share profile',
          icon: const Icon(Icons.share_outlined),
          onPressed: () => _share(context),
        ),
        IconButton(
          tooltip: 'Delete profile',
          icon: const Icon(Icons.delete_outline),
          onPressed: remove,
        ),
      ],
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(link.name, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          link.profile.summary,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
    return InkWell(
      onTap: apply,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
        child: LayoutBuilder(
          builder: (context, box) {
            if (box.maxWidth < 380 ||
                MediaQuery.textScalerOf(context).scale(16) > 20)
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  details,
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: actions,
                  ),
                ],
              );
            return Row(
              children: [
                Expanded(child: details),
                actions,
              ],
            );
          },
        ),
      ),
    );
  }
}

class ProfileImportPage extends StatefulWidget {
  const ProfileImportPage({required this.radio, this.link = '', super.key});
  final RadioController radio;
  final String link;
  @override
  State<ProfileImportPage> createState() => _ProfileImportPageState();
}

class _ProfileImportPageState extends State<ProfileImportPage> {
  late final input = TextEditingController(text: widget.link);
  final name = TextEditingController();
  ProfileLink? preview;
  bool saving = false;
  String? error;
  @override
  void initState() {
    super.initState();
    _parse();
  }

  void _parse() {
    preview = ProfileLink.parse(input.text);
    final suggested = preview?.name ?? '';
    name.text = suggested == RadioProfiles.undo ? 'Imported tuning' : suggested;
    error = null;
  }

  @override
  void dispose() {
    name.dispose();
    input.dispose();
    super.dispose();
  }

  Future<void> _save(String owner) async {
    final value = preview;
    if (value == null || saving) return;
    final label = name.text.trim();
    if (!ProfileLink.validName(label) || label == RadioProfiles.undo) {
      setState(() => error = 'Choose a name of 1–60 characters.');
      return;
    }
    setState(() => saving = true);
    try {
      final store = widget.radio.store;
      if (store == null || widget.radio.model.device?.publicKeyHex != owner)
        throw StateError('No profile store');
      if ((await store.profiles.load(owner)).containsKey(label)) {
        if (mounted)
          setState(() => error = 'A profile with this name already exists.');
        return;
      }
      if (!mounted || widget.radio.model.device?.publicKeyHex != owner)
        throw StateError('Radio changed');
      await store.profiles.save(owner, label, value.profile);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile imported. Radio tuning is unchanged.'),
          ),
        );
        Navigator.pop(context);
      }
    } on Object {
      if (mounted)
        setState(
          () => error =
              'Could not save this profile. Check the radio and storage.',
        );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Import profile')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: widget.radio.model,
        builder: (context, _) {
          final d = widget.radio.model.device;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: input,
                enabled: !saving,
                minLines: 1,
                maxLines: 3,
                autocorrect: false,
                enableSuggestions: false,
                onChanged: (_) => setState(_parse),
                decoration: InputDecoration(
                  labelText: 'Profile link',
                  hintText: 'meshbase://profile/…',
                  errorMaxLines: 3,
                  errorText: preview == null && input.text.isNotEmpty
                      ? 'Invalid or unsupported tuning link.'
                      : null,
                ),
              ),
              if (preview case final value?) ...[
                const SizedBox(height: 24),
                Text(
                  'Shared tuning',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(value.profile.summary),
                if (d != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Last known tuning · ${d.nodeName}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(TuningProfile.capture(d).summary),
                ],
                const SizedBox(height: 16),
                const Text(
                  'Only save profiles from sources you trust. Import stores a local copy. To apply it later, open Tuning profiles and review the radio settings.',
                ),
                if (value.profile.repeat) ...[
                  const SizedBox(height: MeshbaseSpace.sm),
                  const Text(
                    'Repeat requires a permitted frequency on the target radio.',
                  ),
                ],
                const SizedBox(height: 16),
                TextField(
                  controller: name,
                  enabled: !saving,
                  maxLength: 60,
                  onChanged: (_) => setState(() => error = null),
                  decoration: InputDecoration(
                    labelText: 'Profile name',
                    errorText: error,
                    errorMaxLines: 4,
                  ),
                ),
                if (d == null || widget.radio.store == null) ...[
                  const SizedBox(height: MeshbaseSpace.lg),
                  const Text(
                    'Connect a radio first, then reopen or paste this link.',
                  ),
                ],
                const SizedBox(height: MeshbaseSpace.lg),
                FilledButton(
                  onPressed: saving || d == null || widget.radio.store == null
                      ? null
                      : () => _save(d.publicKeyHex),
                  child: Text(saving ? 'Saving…' : 'Save profile'),
                ),
              ],
            ],
          );
        },
      ),
    ),
  );
}
