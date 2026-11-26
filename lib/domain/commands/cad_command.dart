import '../models/project_document.dart';

/// Base contract for reversible delta commands on [ProjectDocument].
abstract class CadCommand {
  String get description;

  /// Optional coalescing key for continuous gestures/sliders.
  String? get mergeKey => null;

  /// When true, merging replays the combined command from its pre-gesture
  /// snapshot (`undo` -> `execute`) instead of running [next] on top of
  /// intermediate clamped state.
  bool get replayFromBeforeOnMerge => false;

  void execute(ProjectDocument doc);
  void undo(ProjectDocument doc);

  /// Merges [next] (which shares the same [mergeKey]) into a single combined
  /// command preserving this command's original pre-gesture state.
  CadCommand? tryMerge(CadCommand next) => null;
}

class CompositeCommand extends CadCommand {
  @override
  final String description;
  @override
  final String? mergeKey;
  final List<CadCommand> commands;

  CompositeCommand(
    this.commands, {
    required this.description,
    this.mergeKey,
  });

  @override
  void execute(ProjectDocument doc) {
    for (final cmd in commands) {
      cmd.execute(doc);
    }
  }

  @override
  void undo(ProjectDocument doc) {
    for (int i = commands.length - 1; i >= 0; i--) {
      commands[i].undo(doc);
    }
  }
}
