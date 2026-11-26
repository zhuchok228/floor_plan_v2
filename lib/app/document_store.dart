import 'package:flutter/foundation.dart';

import '../core/geometry/segment_ops.dart';
import '../core/geometry/validation_service.dart';
import '../domain/commands/cad_command.dart';
import '../domain/commands/command_history.dart';
import '../domain/models/editor_enums.dart';
import '../domain/models/project_document.dart';
import '../domain/models/wall.dart';
import '../features/estimate/estimate_calculator.dart';
import '../services/persistence/autosave_service.dart';

class DocumentStore extends ChangeNotifier {
  ProjectDocument _document;
  final CommandHistory history;
  final AutosaveService autosaveService;
  int _revision = 0;

  EstimateReport? _cachedEstimate;
  int _cachedEstimateRevision = -1;
  int _cachedLabelsHash = 0;
  bool _cachedUseClearInternalLength = false;

  List<ValidationIssue>? _cachedValidationIssues;
  int _cachedValidationRevision = -1;
  RenovationPhaseFilter _cachedValidationPhase = RenovationPhaseFilter.all;

  DocumentStore({
    ProjectDocument? initialDocument,
    CommandHistory? history,
    AutosaveService? autosaveService,
  })  : _document = initialDocument ?? ProjectDocument(),
        history = history ?? CommandHistory(maxSteps: 200),
        autosaveService = autosaveService ?? AutosaveService();

  ProjectDocument get document => _document;
  int get revision => _revision;
  bool get canUndo => history.canUndo;
  bool get canRedo => history.canRedo;
  String? get activeTransactionKey => history.activeTransactionKey;

  void execute(CadCommand cmd, {bool deferAutosave = false}) {
    history.execute(cmd, _document);
    _revision++;
    if (deferAutosave) {
      autosaveService.scheduleSave(_document);
    } else {
      try {
        autosaveService.saveNow(_document);
      } catch (_) {}
    }
    notifyListeners();
  }

  void beginTransaction(String mergeKey) {
    history.beginTransaction(mergeKey);
  }

  void commitTransaction({bool flushAutosave = true}) {
    final wasActive = history.activeTransactionKey != null;
    history.commitTransaction();
    if (flushAutosave && wasActive) {
      try {
        autosaveService.flush();
      } catch (_) {}
    }
  }

  bool undo() {
    if (!history.canUndo) return false;
    final ok = history.undo(_document);
    if (!ok) return false;
    _revision++;
    try {
      autosaveService.saveNow(_document);
    } catch (_) {}
    notifyListeners();
    return true;
  }

  bool redo() {
    if (!history.canRedo) return false;
    final ok = history.redo(_document);
    if (!ok) return false;
    _revision++;
    try {
      autosaveService.saveNow(_document);
    } catch (_) {}
    notifyListeners();
    return true;
  }

  void replaceDocument(
    ProjectDocument next, {
    bool clearHistory = false,
    bool persistNow = true,
  }) {
    _document = next;
    if (clearHistory) {
      history.clear();
    }
    _revision++;
    if (persistNow) {
      try {
        autosaveService.saveNow(_document);
      } catch (_) {}
    }
    notifyListeners();
  }

  void mutateAndBump({bool persistNow = true}) {
    _document.touch();
    _revision++;
    if (persistNow) {
      try {
        autosaveService.saveNow(_document);
      } catch (_) {}
    }
    notifyListeners();
  }

  void saveNow() {
    try {
      autosaveService.saveNow(_document);
    } catch (_) {}
  }

  void scheduleAutosave() {
    autosaveService.scheduleSave(_document);
  }

  EstimateReport computeEstimate({
    Map<String, String> textureLabels = const {},
    bool useClearInternalLength = false,
  }) {
    final labelsHash = textureLabels.isEmpty
        ? 0
        : Object.hashAllUnordered(
            textureLabels.entries.map((e) => Object.hash(e.key, e.value)),
          );
    if (_cachedEstimate != null &&
        _cachedEstimateRevision == _revision &&
        _cachedLabelsHash == labelsHash &&
        _cachedUseClearInternalLength == useClearInternalLength) {
      return _cachedEstimate!;
    }
    final report = EstimateCalculator.calculate(
      _document,
      textureLabels: textureLabels,
      useClearInternalLength: useClearInternalLength,
    );
    _cachedEstimate = report;
    _cachedEstimateRevision = _revision;
    _cachedLabelsHash = labelsHash;
    _cachedUseClearInternalLength = useClearInternalLength;
    return report;
  }

  List<ValidationIssue> computeValidationIssues({
    RenovationPhaseFilter phaseFilter = RenovationPhaseFilter.all,
  }) {
    if (_cachedValidationIssues != null &&
        _cachedValidationRevision == _revision &&
        _cachedValidationPhase == phaseFilter) {
      return _cachedValidationIssues!;
    }
    final wallById = {for (final w in _document.walls) w.id: w};
    final visibleWalls = _document.walls
        .where((w) => isStatusVisibleInPhase(w.status, phaseFilter))
        .toList();
    final visibleOpenings = _document.openings.where((op) {
      if (!isStatusVisibleInPhase(op.status, phaseFilter)) return false;
      Wall? host = op.hostWallId != null ? wallById[op.hostWallId!] : null;
      if (host == null) {
        for (final w in _document.walls) {
          final proj = SegmentOps.projectPointOnSegment(
            op.position,
            w.start,
            w.end,
          );
          if ((proj - op.position).length <= w.totalEffectiveThicknessCm) {
            host = w;
            break;
          }
        }
      }
      if (host != null && !isStatusVisibleInPhase(host.status, phaseFilter)) {
        return false;
      }
      return true;
    }).toList();
    final visibleConstructives = _document.constructiveElements
        .where((c) => isStatusVisibleInPhase(c.status, phaseFilter))
        .toList();

    final issues = ValidationService.validate(
      walls: visibleWalls.map((w) => w.toGeo()).toList(),
      openings: visibleOpenings.map((o) => o.toGeo()).toList(),
      objects: _document.objects.map((o) => o.toGeo()).toList(),
      electrical: _document.electricalItems.map((e) => e.toGeo()).toList(),
      constructives: visibleConstructives.map((c) => c.toGeo()).toList(),
      zones: _document.zones.map((z) => z.toSeed()).toList(),
    );
    _cachedValidationIssues = issues;
    _cachedValidationRevision = _revision;
    _cachedValidationPhase = phaseFilter;
    return issues;
  }

  @override
  void dispose() {
    autosaveService.dispose();
    super.dispose();
  }
}
