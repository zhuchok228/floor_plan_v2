import '../../core/geometry/validation_service.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/project_document.dart';
import '../../domain/models/project_snapshot.dart';
import '../engineering/engineering_calculator.dart';
import 'estimate_calculator.dart';

class SnapshotMetrics {
  final double livingAreaSqM;
  final double budgetOptimalRub;
  final double storageVolumeCuM;
  final int collisionsCount;

  const SnapshotMetrics({
    required this.livingAreaSqM,
    required this.budgetOptimalRub,
    required this.storageVolumeCuM,
    required this.collisionsCount,
  });

  static SnapshotMetrics compute(ProjectDocument doc) {
    final estimate = EstimateCalculator.calculate(doc);
    final budget =
        estimate.budgetScenarios[BudgetTier.optimal]?.grandTotalRub ?? 0.0;

    double storageCuM = 0.0;
    for (final obj in doc.objects) {
      final lower = '${obj.category} ${obj.name}'.toLowerCase();
      if (lower.contains('хранен') ||
          lower.contains('шкаф') ||
          lower.contains('стеллаж') ||
          lower.contains('комод') ||
          lower.contains('тумб') ||
          lower.contains('гардероб') ||
          lower.contains('пенал')) {
        storageCuM += obj.widthMeters * obj.depthMeters * obj.heightMeters;
      }
    }

    final issues = ValidationService.validate(
      walls: doc.walls.map((w) => w.toGeo()).toList(),
      openings: doc.openings.map((o) => o.toGeo()).toList(),
      objects: doc.objects.map((o) => o.toGeo()).toList(),
      electrical: doc.electricalItems.map((e) => e.toGeo()).toList(),
      constructives: doc.constructiveElements.map((c) => c.toGeo()).toList(),
      zones: doc.zones.map((z) => z.toSeed()).toList(),
    );
    final engIssues = EngineeringCalculator.validateEngineering(doc);

    return SnapshotMetrics(
      livingAreaSqM: double.parse(estimate.netFloorAreaSqM.toStringAsFixed(2)),
      budgetOptimalRub: budget.roundToDouble(),
      storageVolumeCuM: double.parse(storageCuM.toStringAsFixed(2)),
      collisionsCount: issues.length + engIssues.length,
    );
  }

  static ProjectSnapshot createSnapshot(
    ProjectDocument doc, {
    required String name,
  }) {
    final m = compute(doc);
    return ProjectSnapshot(
      name: name,
      documentJson: doc.toJson(includeSnapshots: false),
      livingAreaSqM: m.livingAreaSqM,
      budgetOptimalRub: m.budgetOptimalRub,
      storageVolumeCuM: m.storageVolumeCuM,
      collisionsCount: m.collisionsCount,
    );
  }
}
