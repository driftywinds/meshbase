import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/strings.dart';
import '../theme/meshbase_theme.dart';

/// The Meshbase mark from `assets/meshbase-logo.svg`, tinted by [color].
///
/// The source SVG is a plain black, transparent mark; the app always renders
/// it in a theme colour rather than shipping a second coloured copy.
class MeshLogo extends StatelessWidget {
  const MeshLogo({
    this.size = 40,
    this.color,
    this.semanticLabel,
    this.excludeFromSemantics = false,
    super.key,
  });

  final double size;
  final Color? color;
  final String? semanticLabel;

  /// Set when the word "Meshbase" is already next to the mark, so a screen
  /// reader does not announce the name twice.
  final bool excludeFromSemantics;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final logo = SvgPicture.asset(
      'assets/meshbase-logo.svg',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(
        color ?? context.palette.accent,
        BlendMode.srcIn,
      ),
    );
    if (excludeFromSemantics) return ExcludeSemantics(child: logo);
    return Semantics(
      image: true,
      label: semanticLabel ?? strings.appName,
      child: logo,
    );
  }
}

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
  final int? toneIndex;
  const MeshAvatar({
    this.toneIndex,
    required this.seed,
    this.icon,
    this.size = 44,
    super.key,
  });

  /// Chooses the tone and, without an [icon], the initial.
  final String seed;
  final IconData? icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final i = toneIndex;
    final tone = i != null && i >= 0 && i < context.palette.tones.length
        ? context.palette.tones[i]
        : context.palette.toneFor(seed);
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
    this.action,
    super.key,
  });

  final String text;
  final IconData icon;
  final BannerTone tone;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final (Color background, Color foreground) = switch (tone) {
      BannerTone.neutral => (
        context.palette.surface,
        context.palette.textSecondary,
      ),
      BannerTone.warning => (
        context.palette.warningContainer,
        context.palette.warning,
      ),
      BannerTone.danger => (
        context.palette.dangerContainer,
        context.palette.onDangerContainer,
      ),
    };
    final message = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Icon(icon, size: 16, color: foreground),
        const SizedBox(width: MeshbaseSpace.sm),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: foreground),
          ),
        ),
      ],
    );
    return Container(
      width: double.infinity,
      color: background,
      padding: EdgeInsets.symmetric(
        horizontal: MeshbaseSpace.gutter,
        vertical: action == null ? MeshbaseSpace.md : MeshbaseSpace.xs,
      ),
      child: action == null
          ? message
          : LayoutBuilder(
              builder: (context, bounds) {
                if (bounds.maxWidth <
                    MediaQuery.textScalerOf(context).scale(14) * 18) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: MeshbaseSpace.sm),
                      message,
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: action!,
                      ),
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: message),
                    const SizedBox(width: MeshbaseSpace.sm),
                    action!,
                  ],
                );
              },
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
    this.isError = false,
    super.key,
  });

  final bool isError;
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
                decoration: BoxDecoration(
                  color: isError
                      ? context.palette.dangerContainer
                      : context.palette.accentContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 32,
                  color: isError
                      ? context.palette.onDangerContainer
                      : context.palette.onAccentContainer,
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
                    color: context.palette.textSecondary,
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

/// A quiet list section heading. The accent is reserved for actions, selection
/// and connection state, so headings use the secondary text colour.
class SectionHeader extends StatelessWidget {
  const SectionHeader(
    this.title, {
    this.topPadding = MeshbaseSpace.xl,
    this.gutter = true,
    super.key,
  });

  final String title;
  final double topPadding;

  /// Set false inside a parent that already has the page gutter.
  final bool gutter;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        (gutter ? MeshbaseSpace.gutter : 0) + MeshbaseSpace.xs,
        topPadding,
        gutter ? MeshbaseSpace.gutter : MeshbaseSpace.xs,
        MeshbaseSpace.sm,
      ),
      child: Semantics(
        header: true,
        child: Text(
          title,
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: context.palette.textSecondary),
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
    this.color,
    this.background,
    super.key,
  });

  final String label;
  final IconData? icon;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final foreground = color ?? context.palette.textSecondary;
    final fill = background ?? context.palette.surfaceRaised;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(MeshbaseRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 12, color: foreground),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: foreground, letterSpacing: 0.2),
          ),
        ],
      ),
    );
  }
}

/// A grouped container for related rows: a borderless raised surface with
/// rounded corners and hairlines between the rows. Rows keep their own ink, because the
/// card is a [Material] rather than a painted box.
class MeshCard extends StatelessWidget {
  const MeshCard({
    required this.children,
    this.margin = const EdgeInsets.symmetric(
      horizontal: MeshbaseSpace.gutter,
      vertical: MeshbaseSpace.xs,
    ),
    this.dividers = true,
    super.key,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry margin;

  /// Draw a hairline between consecutive children.
  final bool dividers;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (dividers && i > 0) {
        rows.add(
          const Divider(
            height: 1,
            indent: MeshbaseSpace.lg,
            endIndent: MeshbaseSpace.lg,
          ),
        );
      }
      rows.add(children[i]);
    }
    return Padding(
      padding: margin,
      child: Material(
        color: context.palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MeshbaseRadius.lg),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        ),
      ),
    );
  }
}

/// A label with its value at the trailing edge. [monospace] suits keys, paths
/// and hex. Long values wrap below the label instead of squeezing it. Read-only
/// rows are compact so a fact list stays dense; tappable rows keep the full
/// touch target.
class ValueRow extends StatelessWidget {
  const ValueRow({
    required this.label,
    required this.value,
    this.monospace = false,
    this.dense = false,
    this.onTap,
    this.enabled = true,
    this.showChevron,
    super.key,
  });

  final String label;
  final String value;
  final bool monospace;
  final bool dense;
  final VoidCallback? onTap;
  final bool enabled;

  /// Defaults to showing the chevron only when [onTap] is set. Pass true for a
  /// row that normally opens something but is unavailable right now.
  final bool? showChevron;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tappable = showChevron ?? onTap != null;
    return ListTile(
      dense: dense,
      enabled: enabled,
      onTap: onTap,
      minTileHeight: tappable ? MeshbaseTarget.minSize : 40,
      minVerticalPadding: tappable ? null : 6,
      trailing: tappable ? const Icon(Icons.chevron_right, size: 20) : null,
      title: Wrap(
        spacing: MeshbaseSpace.md,
        runSpacing: MeshbaseSpace.xs,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(label),
          if (value.isNotEmpty)
            Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                color: context.palette.textSecondary,
                fontFamily: monospace ? 'monospace' : null,
                fontSize: monospace ? 13 : null,
              ),
            ),
        ],
      ),
    );
  }
}

/// A radio read that failed, with a way to try again.
class LoadFailure extends StatelessWidget {
  const LoadFailure({required this.error, required this.onRetry, super.key});

  final String error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return EmptyState(
      icon: Icons.error_outline,
      isError: true,
      title: strings.loadFailed,
      body: error,
      action: FilledButton.tonalIcon(
        onPressed: onRetry,
        icon: const Icon(Icons.refresh),
        label: Text(strings.refreshAction),
      ),
    );
  }
}

/// A centred spinner for a screen that is still reading from the radio.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Center(
      child: CircularProgressIndicator(
        semanticsLabel: strings.loading,
        strokeWidth: 3,
        strokeCap: StrokeCap.round,
      ),
    );
  }
}

/// A small filled dot: online, warning or offline beside a name.
class StatusDot extends StatelessWidget {
  const StatusDot({required this.color, this.size = 8, super.key});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    ),
  );
}
