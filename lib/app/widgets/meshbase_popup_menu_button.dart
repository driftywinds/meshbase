import 'package:material_ui/material_ui.dart';

import '../theme/meshbase_theme.dart';

/// A [PopupMenuButton] that clips item ink to the menu's rounded shape.
///
/// [PopupMenuButton.clipBehavior] defaults to [Clip.none] and
/// [PopupMenuThemeData] has no clip property, so every app menu goes through
/// this button to pass [kMenuClip]; the shape itself comes from the theme's
/// [PopupMenuThemeData].
class MeshbasePopupMenuButton<T> extends PopupMenuButton<T> {
  const MeshbasePopupMenuButton({
    super.key,
    required super.itemBuilder,
    super.initialValue,
    super.onOpened,
    super.onSelected,
    super.onCanceled,
    super.tooltip,
    super.elevation,
    super.shadowColor,
    super.surfaceTintColor,
    super.padding,
    super.menuPadding,
    super.child,
    super.borderRadius,
    super.splashRadius,
    super.icon,
    super.iconSize,
    super.offset,
    super.enabled,
    super.shape,
    super.color,
    super.iconColor,
    super.enableFeedback,
    super.constraints,
    super.position,
    super.useRootNavigator,
    super.popUpAnimationStyle,
    super.routeSettings,
    super.style,
    super.requestFocus,
  }) : super(clipBehavior: kMenuClip);
}
