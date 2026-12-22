import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';

/// Live view of the asynchronous pushes the radio delivered: telemetry, trace,
/// status, binary, raw/log-RX/control frames, adverts and contact changes.
class ActivityPage extends StatefulWidget {
  const ActivityPage({required this.controller, super.key});

  final RadioController controller;

  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  StreamSubscription<RadioEvent>? _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = widget.controller.events.listen((RadioEvent _) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final entries = widget.controller.activity;
    return Scaffold(
      appBar: AppBar(
        title: AdaptiveTitle(strings.activityTitle),
        actions: <Widget>[
          TextButton(
            onPressed: entries.isEmpty
                ? null
                : () {
                    widget.controller.activity.clear();
                    setState(() {});
                  },
            child: Text(strings.activityClearAction),
          ),
        ],
      ),
      body: entries.isEmpty
          ? EmptyState(
              icon: Icons.receipt_long_outlined,
              title: strings.activityEmpty,
              body: strings.activityEmptyBody,
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                MeshbaseSpace.gutter,
                MeshbaseSpace.sm,
                MeshbaseSpace.gutter,
                MeshbaseSpace.xl,
              ),
              children: <Widget>[
                SectionHeader(strings.activityRecent),
                MeshCard(
                  children: <Widget>[
                    for (final entry in entries.reversed)
                      _ActivityRow(entry: entry),
                  ],
                ),
              ],
            ),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.entry});

  final RadioActivity entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final time = entry.time;
    final stamp =
        '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}:'
        '${time.second.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: MeshbaseSpace.lg,
        vertical: MeshbaseSpace.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(
              stamp,
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.palette.textSecondary,
                fontFamily: 'monospace',
              ),
            ),
          ),
          const SizedBox(width: MeshbaseSpace.md),
          Expanded(
            child: SelectableText(
              entry.label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
