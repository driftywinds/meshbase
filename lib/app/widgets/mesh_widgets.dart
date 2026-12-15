import 'package:material_ui/material_ui.dart';

import '../theme/meshbase_theme.dart';

/// The first visible character of [name], upper-cased, for an avatar. A leading
/// `#` (channel names) is skipped, and an empty name gives `?`. Works on code
/// points, so an emoji is not split in half.
String initialOf(String name) {
  var trimmed = name.trim();
  while (trimmed.startsWith('#')) {
    trimmed = trimmed.substring(1).trimLeft();
  }
  if (trimmed.isEmpty) return '?';
  return String.fromCharCode(trimmed.runes.first).toUpperCase();
}

/// A round avatar: an [icon] or the initial of [seed], tinted by a tone that is
/// derived from [seed], so the same node or channel always looks the same.
class MeshAvatar extends StatelessWidget {
  const MeshAvatar({required this.seed, this.icon, this.size = 44, super.key});

  /// Chooses the tone and, without an [icon], the initial.
  final String seed;
  final IconData? icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tone = MeshbaseTone.of(seed);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: tone.background,
          shape: BoxShape.circle,
        ),
        child: icon != null
            ? Icon(icon, size: size * 0.5, color: tone.foreground)
            : Text(
                initialOf(seed),
                style: TextStyle(
                  fontSize: size * 0.42,
                  height: 1,
                  fontWeight: FontWeight.w600,
                  color: tone.foreground,
                ),
              ),
      ),
    );
  }
}

/// How loudly a [StatusBanner] speaks.
enum BannerTone { neutral, warning, danger }

/// A full-width, single-purpose line of status: the radio is offline, names in
/// channels are unverified. A banner states a fact; it never blocks the screen.
class StatusBanner extends StatelessWidget {
  const StatusBanner({
    required this.text,
    this.icon = Icons.info_outline,
    this.tone = BannerTone.neutral,
    super.key,
  });

  final String text;
  final IconData icon;
  final BannerTone tone;

  @override
  Widget build(BuildContext context) {
    final (Color background, Color foreground) = switch (tone) {
      BannerTone.neutral => (
        MeshbaseColors.surface,
        MeshbaseColors.textSecondary,
      ),
      BannerTone.warning => (
        MeshbaseColors.warningContainer,
        MeshbaseColors.warning,
      ),
      BannerTone.danger => (
        MeshbaseColors.dangerContainer,
        MeshbaseColors.onDangerContainer,
      ),
    };
    return Container(
      width: double.infinity,
      color: background,
      padding: const EdgeInsets.symmetric(
        horizontal: MeshbaseSpace.lg,
        vertical: 10,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 16, color: foreground),
          ),
          const SizedBox(width: MeshbaseSpace.sm),
          Expanded(
            child: Text(
              text,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: foreground),
            ),
          ),
        ],
      ),
    );
  }
}

/// The empty, not-yet and nothing-found state: an icon in a quiet disc, a
/// headline, an optional explanation and an optional action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.icon,
    required this.title,
    this.body,
    this.action,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(MeshbaseSpace.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  color: MeshbaseColors.surfaceRaised,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 32,
                  color: MeshbaseColors.textSecondary,
                ),
              ),
              const SizedBox(height: MeshbaseSpace.lg),
              Text(
                title,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              if (body != null) ...<Widget>[
                const SizedBox(height: MeshbaseSpace.sm),
                Text(
                  body!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: MeshbaseColors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
              if (action != null) ...<Widget>[
                const SizedBox(height: MeshbaseSpace.xl),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A list section heading in the accent colour.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MeshbaseSpace.gutter,
        MeshbaseSpace.xl,
        MeshbaseSpace.gutter,
        MeshbaseSpace.xs,
      ),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: MeshbaseColors.accent,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

/// A small tonal label, for a contact type or a state.
class MeshChip extends StatelessWidget {
  const MeshChip({
    required this.label,
    this.icon,
    this.color = MeshbaseColors.textSecondary,
    this.background = MeshbaseColors.surfaceRaised,
    super.key,
  });

  final String label;
  final IconData? icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(MeshbaseRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}
