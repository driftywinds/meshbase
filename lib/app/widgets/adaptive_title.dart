import 'package:material_ui/material_ui.dart';

/// AppBar normally disables wrapping. Measure after leading and trailing
/// widgets have taken their actual space, including custom user fonts.
class AdaptiveTitle extends StatelessWidget {
  const AdaptiveTitle(
    this.label, {
    this.style,
    this.availableHeight = 52,
    super.key,
  });

  final String label;
  final TextStyle? style;
  final double availableHeight;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final base = DefaultTextStyle.of(context).style.merge(style);
      final size = base.fontSize ?? 21;
      final compact = base.copyWith(
        fontSize: size > 18 ? 18 : size,
        height: 1.15,
      );

      // Text applies these accessibility preferences at paint time. Use
      // the same metrics when deciding whether a line fits.
      final overrides = TextStyle(
        fontWeight: MediaQuery.boldTextOf(context) ? FontWeight.bold : null,
        height: MediaQuery.maybeLineHeightScaleFactorOverrideOf(context),
        letterSpacing: MediaQuery.maybeLetterSpacingOverrideOf(context),
        wordSpacing: MediaQuery.maybeWordSpacingOverrideOf(context),
      );
      bool fits(TextStyle candidate, int lines) {
        final painter = TextPainter(
          text: TextSpan(text: label, style: candidate.merge(overrides)),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
          maxLines: lines,
        )..layout(maxWidth: constraints.maxWidth);
        final ok =
            !painter.didExceedMaxLines &&
            painter.height <= availableHeight &&
            painter.computeLineMetrics().every(
              (line) => line.width <= constraints.maxWidth,
            );
        painter.dispose();
        return ok;
      }

      Widget text(TextStyle selected, int lines) => Text(
        label,
        style: selected,
        softWrap: lines > 1,
        maxLines: lines,
        overflow: TextOverflow.clip,
      );
      if (fits(base, 1)) return text(base, 1);
      if (fits(compact, 1)) return text(compact, 1);
      if (fits(compact, 2)) return text(compact, 2);
      if (size > 16) {
        final wrapped = base.copyWith(fontSize: 16, height: 1.15);
        if (fits(wrapped, 2)) return text(wrapped, 2);
      }

      // A name can be arbitrarily long. Keep its full text accessible
      // without shrinking to an unreadable size or clipping the last word.
      return SingleChildScrollView(
        key: ValueKey(label),
        scrollDirection: Axis.horizontal,
        primary: false,
        child: text(compact, 1),
      );
    },
  );
}

/// Move crowded action groups onto their own row on compact screens.
/// Allow room for the back button, both title margins and each tap target.
AppBar actionAppBar(
  BuildContext context, {
  required String title,
  required List<Widget> actions,
}) {
  final width =
      MediaQuery.sizeOf(context).width -
      MediaQuery.paddingOf(context).horizontal;
  final remaining =
      width - kToolbarHeight - 32 - actions.length * kMinInteractiveDimension;
  final stacked =
      actions.isNotEmpty &&
      remaining < MediaQuery.textScalerOf(context).scale(18) * 8;
  return AppBar(
    title: AdaptiveTitle(title),
    actions: stacked ? null : actions,
    bottom: stacked
        ? PreferredSize(
            preferredSize: const Size.fromHeight(kMinInteractiveDimension),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: actions,
            ),
          )
        : null,
  );
}
