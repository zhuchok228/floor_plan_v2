import '../models/project_document.dart';
import 'cad_command.dart';

class CommandHistory {
  final int maxSteps;
  final List<CadCommand> _undoStack = [];
  final List<CadCommand> _redoStack = [];
  String? _activeTransactionKey;

  CommandHistory({this.maxSteps = 200});

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;
  int get undoCount => _undoStack.length;
  int get redoCount => _redoStack.length;
  List<CadCommand> get undoStack => List.unmodifiable(_undoStack);
  List<CadCommand> get redoStack => List.unmodifiable(_redoStack);
  String? get activeTransactionKey => _activeTransactionKey;

  void beginTransaction(String mergeKey) {
    _activeTransactionKey = mergeKey;
  }

  void commitTransaction() {
    _activeTransactionKey = null;
  }

  void execute(CadCommand cmd, ProjectDocument doc) {
    if (_undoStack.isNotEmpty &&
        cmd.mergeKey != null &&
        _undoStack.last.mergeKey == cmd.mergeKey &&
        (_activeTransactionKey == null ||
            _activeTransactionKey == cmd.mergeKey) &&
        _undoStack.last.replayFromBeforeOnMerge) {
      final merged = _undoStack.last.tryMerge(cmd);
      if (merged != null) {
        merged.undo(doc);
        merged.execute(doc);
        doc.touch();
        _redoStack.clear();
        _undoStack[_undoStack.length - 1] = merged;
        return;
      }
    }

    cmd.execute(doc);
    doc.touch();
    _redoStack.clear();

    if (_undoStack.isNotEmpty &&
        cmd.mergeKey != null &&
        _undoStack.last.mergeKey == cmd.mergeKey &&
        (_activeTransactionKey == null ||
            _activeTransactionKey == cmd.mergeKey)) {
      final merged = _undoStack.last.tryMerge(cmd);
      if (merged != null) {
        _undoStack[_undoStack.length - 1] = merged;
        return;
      }
    }

    _undoStack.add(cmd);
    while (_undoStack.length > maxSteps) {
      _undoStack.removeAt(0);
    }
  }

  bool undo(ProjectDocument doc) {
    if (_undoStack.isEmpty) return false;
    final cmd = _undoStack.removeLast();
    cmd.undo(doc);
    doc.touch();
    _redoStack.add(cmd);
    return true;
  }

  bool redo(ProjectDocument doc) {
    if (_redoStack.isEmpty) return false;
    final cmd = _redoStack.removeLast();
    cmd.execute(doc);
    doc.touch();
    _undoStack.add(cmd);
    if (_undoStack.length > maxSteps) {
      _undoStack.removeAt(0);
    }
    return true;
  }

  void clear() {
    _undoStack.clear();
    _redoStack.clear();
    _activeTransactionKey = null;
  }
}
