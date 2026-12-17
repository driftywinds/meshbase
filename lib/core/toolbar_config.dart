import 'package:flutter/foundation.dart';

/// The optional icons the four main tabs can place beside the always-present
/// advert (three-dot) menu. The menu itself is not part of this pool: it can
/// never be hidden or reordered.
enum ToolbarAction { bluetooth, signalInfo, loraScan }

/// The user's main-tab toolbar selection and order.
///
/// Only selected actions are stored; their list order is the left-to-right
/// order shown in the app bar. Missing, malformed or unrecognised storage
/// falls back to [defaults] (Bluetooth + Signal Info, LoRa scan off). An empty
/// list is a valid explicit choice: only the advert menu remains.
@immutable
class ToolbarConfig {
  const ToolbarConfig(this.actions);

  static const ToolbarConfig defaults = ToolbarConfig(<ToolbarAction>[
    ToolbarAction.bluetooth,
    ToolbarAction.signalInfo,
  ]);

  /// Selected actions in display order. Must not contain duplicates.
  final List<ToolbarAction> actions;

  bool isEnabled(ToolbarAction action) => actions.contains(action);

  ToolbarConfig withToggled(ToolbarAction action, bool enabled) {
    final current = actions.contains(action);
    if (enabled == current) return this;
    if (enabled) {
      return ToolbarConfig(
        List<ToolbarAction>.unmodifiable(<ToolbarAction>[...actions, action]),
      );
    }
    return ToolbarConfig(
      List<ToolbarAction>.unmodifiable(
        actions.where((ToolbarAction a) => a != action),
      ),
    );
  }

  /// Applies a new order for the selected actions. Unknown, duplicate or
  /// unselected entries are dropped; any selected action missing from
  /// [ordered] stays enabled at the end, so a reorder can never unselect.
  ToolbarConfig withOrder(Iterable<ToolbarAction> ordered) {
    final next = <ToolbarAction>[];
    for (final action in ordered) {
      if (!actions.contains(action) || next.contains(action)) continue;
      next.add(action);
    }
    for (final action in actions) {
      if (!next.contains(action)) next.add(action);
    }
    if (listEquals(next, actions)) return this;
    return ToolbarConfig(List<ToolbarAction>.unmodifiable(next));
  }

  /// Parses the stored JSON value. Any non-list value, malformed entry or
  /// unknown-only list is treated as corrupt and returns [defaults].
  static ToolbarConfig fromStorage(Object? decoded) {
    if (decoded is! List) return defaults;
    if (decoded.isEmpty) {
      return const ToolbarConfig(<ToolbarAction>[]);
    }
    final parsed = <ToolbarAction>[];
    for (final entry in decoded) {
      if (entry is! String) continue;
      for (final action in ToolbarAction.values) {
        if (action.name == entry && !parsed.contains(action)) {
          parsed.add(action);
        }
      }
    }
    if (parsed.isEmpty) return defaults;
    return ToolbarConfig(List<ToolbarAction>.unmodifiable(parsed));
  }

  /// Stable JSON list of the selected action names in display order.
  List<String> toJson() =>
      actions.map((ToolbarAction action) => action.name).toList();

  @override
  bool operator ==(Object other) =>
      other is ToolbarConfig && listEquals(actions, other.actions);

  @override
  int get hashCode => Object.hashAll(actions);

  @override
  String toString() => 'ToolbarConfig($actions)';
}
