import 'package:material_ui/material_ui.dart';

/// Keep navigation, overlays and destinations in the largest uninterrupted
/// pane. Flat folds do not split the viewport. Keep the wrapper tree stable
/// across posture changes so an open route keeps its state.
Widget usableScreen(BuildContext context, Widget? navigator) {
  final media = MediaQuery.of(context);
  final full = Offset.zero & media.size;
  final panes = DisplayFeatureSubScreen.subScreensInBounds(
    full,
    DisplayFeatureSubScreen.avoidBounds(media),
  );
  var best = full;
  var area = 0.0;
  for (final pane in panes) {
    final candidate = pane.width * pane.height;
    if (candidate > area) {
      area = candidate;
      best = pane;
    }
  }
  return Padding(
    padding: EdgeInsets.fromLTRB(
      best.left,
      best.top,
      full.right - best.right,
      full.bottom - best.bottom,
    ),
    child: MediaQuery(
      data: media.removeDisplayFeatures(best).copyWith(size: best.size),
      child: navigator!,
    ),
  );
}
