import 'package:material_ui/material_ui.dart';

/// The guided first-run steps. Persisted progress is a stage, independent of
/// whether a radio is currently saved or connected (issue #138 / #134).
enum OnboardingStage { connect, radio, nodeName, channel, finish }

/// Persisted onboarding progress/skip/completion.
///
/// Stored in the `meta` table under `onboarding` as a small stable string, so
/// it survives restarts and is never derived from `model.device`.
@immutable
class OnboardingState {
  const OnboardingState({
    this.stage = OnboardingStage.connect,
    this.completed = false,
    this.skipped = false,
  });

  static const OnboardingState initial = OnboardingState();
  static const OnboardingState completedState = OnboardingState(
    stage: OnboardingStage.finish,
    completed: true,
  );

  final OnboardingStage stage;
  final bool completed;
  final bool skipped;

  bool get isDone => completed || skipped;

  OnboardingState atStage(OnboardingStage stage) =>
      OnboardingState(stage: stage, completed: completed, skipped: skipped);

  OnboardingState skip() =>
      OnboardingState(stage: stage, completed: completed, skipped: true);

  String toStorage() {
    if (completed) return 'completed';
    if (skipped) return 'skipped';
    return 'stage:${stage.name}';
  }

  /// Returns null for a missing, unknown or corrupt value so the caller can
  /// apply its first-run decision instead of guessing a stage.
  static OnboardingState? tryParse(String? value) {
    if (value == 'completed') return completedState;
    if (value == 'skipped') return const OnboardingState(skipped: true);
    if (value != null && value.startsWith('stage:')) {
      final name = value.substring('stage:'.length);
      for (final stage in OnboardingStage.values) {
        if (stage.name == name) return OnboardingState(stage: stage);
      }
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is OnboardingState &&
      other.stage == stage &&
      other.completed == completed &&
      other.skipped == skipped;

  @override
  int get hashCode => Object.hash(stage, completed, skipped);

  @override
  String toString() =>
      'OnboardingState(stage: ${stage.name}, completed: $completed, '
      'skipped: $skipped)';
}
