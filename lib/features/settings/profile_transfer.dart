import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../core/notifications.dart';
import '../../core/profile_link.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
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
        SnackBar(
          content: Text(strings.profileTransferThisProfileCannotBeSharedCheck),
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
        title: Text(strings.profileTransferShareTuningProfile),
        content: SelectableText(value),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(strings.closeAction),
          ),
          FilledButton(
            onPressed: () async {
              try {
                await Clipboard.setData(ClipboardData(text: value));
                if (dialog.mounted) Navigator.pop(dialog);
              } on Object {
                if (context.mounted)
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        strings.profileTransferSelectTheLinkToCopyIt,
                      ),
                    ),
                  );
              }
            },
            child: Text(strings.profileTransferCopyLink),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: strings.profileTransferShareProfile,
          icon: const Icon(Icons.share_outlined),
          onPressed: () => _share(context),
        ),
        IconButton(
          tooltip: strings.profileTransferDeleteProfile,
          icon: const Icon(Icons.delete_outline),
          onPressed: remove,
        ),
      ],
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          link.name == RadioProfiles.undo ? strings.profileUndoName : link.name,
          style: Theme.of(context).textTheme.titleMedium,
        ),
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
    name.text = suggested == RadioProfiles.undo
        ? strings.profileTransferImportedTuning
        : suggested;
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
      setState(() => error = strings.profileTransferChooseANameOf160Characters);
      return;
    }
    setState(() => saving = true);
    try {
      final store = widget.radio.store;
      if (store == null || widget.radio.model.device?.publicKeyHex != owner)
        throw StateError('No profile store');
      if ((await store.profiles.load(owner)).containsKey(label)) {
        if (mounted)
          setState(
            () => error = strings.profileTransferAProfileWithThisNameAlready,
          );
        return;
      }
      if (!mounted || widget.radio.model.device?.publicKeyHex != owner)
        throw StateError(strings.directoryRadioChanged);
      await store.profiles.save(owner, label, value.profile);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              strings.profileTransferProfileImportedRadioTuningIsUnchanged,
            ),
          ),
        );
        Navigator.pop(context);
      }
    } on Object {
      if (mounted)
        setState(
          () => error = strings.profileTransferCouldNotSaveThisProfileCheck,
        );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Scaffold(
      appBar: AppBar(
        title: AdaptiveTitle(strings.profileTransferImportProfile),
        actions: const [ManualHelpButton(ManualTopic.profiles)],
      ),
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
                    labelText: strings.profileTransferProfileLink,
                    hintText: 'meshbase://profile/…',
                    errorMaxLines: 3,
                    errorText: preview == null && input.text.isNotEmpty
                        ? strings.profileTransferInvalidOrUnsupportedTuningLink
                        : null,
                  ),
                ),
                if (preview case final value?) ...[
                  const SizedBox(height: 24),
                  Text(
                    strings.profileTransferSharedTuning,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(value.profile.summary),
                  if (d != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      strings.profileTransferLastKnownTuning(d.nodeName),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(TuningProfile.capture(d).summary),
                  ],
                  const SizedBox(height: 16),
                  Text(strings.profileTransferOnlySaveProfilesFromSourcesYou),
                  if (value.profile.repeat) ...[
                    const SizedBox(height: MeshbaseSpace.sm),
                    Text(
                      strings
                          .profileTransferRepeatRequiresAPermittedFrequencyOn,
                    ),
                  ],
                  const SizedBox(height: 16),
                  TextField(
                    controller: name,
                    enabled: !saving,
                    maxLength: 60,
                    onChanged: (_) => setState(() => error = null),
                    decoration: InputDecoration(
                      labelText: strings.profileTransferProfileName,
                      errorText: error,
                      errorMaxLines: 4,
                    ),
                  ),
                  if (d == null || widget.radio.store == null) ...[
                    const SizedBox(height: MeshbaseSpace.lg),
                    Text(strings.profileTransferConnectARadioFirstThenReopen),
                  ],
                  const SizedBox(height: MeshbaseSpace.lg),
                  FilledButton(
                    onPressed: saving || d == null || widget.radio.store == null
                        ? null
                        : () => _save(d.publicKeyHex),
                    child: Text(
                      saving
                          ? strings.profileTransferSaving
                          : strings.profileTransferSaveProfile,
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
