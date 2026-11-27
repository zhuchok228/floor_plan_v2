import 'dart:math' as math;

import '../../core/geometry/segment_ops.dart';
import '../../core/geometry/vec2.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/electrical_item.dart';
import '../../domain/models/project_document.dart';

class ElectricalCircuitPreset {
  final String code;
  final String labelRu;
  final int breakerAmps;
  final String cableGauge;
  final bool requiresRcd;
  final int colorArgb;

  const ElectricalCircuitPreset({
    required this.code,
    required this.labelRu,
    required this.breakerAmps,
    required this.cableGauge,
    required this.requiresRcd,
    required this.colorArgb,
  });
}

const List<ElectricalCircuitPreset> kElectricalCircuitPresets = [
  ElectricalCircuitPreset(
    code: 'ГР-1',
    labelRu: 'ГР-1 Свет (10А, 3×1.5)',
    breakerAmps: 10,
    cableGauge: '3×1.5',
    requiresRcd: false,
    colorArgb: 0xFFF59E0B,
  ),
  ElectricalCircuitPreset(
    code: 'ГР-2',
    labelRu: 'ГР-2 Розетки (16А, 3×2.5)',
    breakerAmps: 16,
    cableGauge: '3×2.5',
    requiresRcd: false,
    colorArgb: 0xFF0EA5E9,
  ),
  ElectricalCircuitPreset(
    code: 'ГР-3',
    labelRu: 'ГР-3 Мокрая зона (16А, 3×2.5 + УЗО)',
    breakerAmps: 16,
    cableGauge: '3×2.5',
    requiresRcd: true,
    colorArgb: 0xFF06B6D4,
  ),
  ElectricalCircuitPreset(
    code: 'ГР-4',
    labelRu: 'ГР-4 Силовая/Варочная (32А, 3×6)',
    breakerAmps: 32,
    cableGauge: '3×6',
    requiresRcd: true,
    colorArgb: 0xFFEF4444,
  ),
];

class ElectricalCableRoute {
  final String itemId;
  final String groupCode;
  final String cableGauge;
  final List<Vec2> points;
  final double ceilingRunM;
  final double dropM;
  final double chasingM;
  final double totalWithReserveM;
  final int colorArgb;

  const ElectricalCableRoute({
    required this.itemId,
    required this.groupCode,
    required this.cableGauge,
    required this.points,
    required this.ceilingRunM,
    required this.dropM,
    required this.chasingM,
    required this.totalWithReserveM,
    required this.colorArgb,
  });
}

class BackboxBom {
  final int totalBackboxes;
  final int frames1Gang;
  final int frames2Gang;
  final int frames3Gang;
  final int frames4Gang;
  final int frames5Gang;

  const BackboxBom({
    this.totalBackboxes = 0,
    this.frames1Gang = 0,
    this.frames2Gang = 0,
    this.frames3Gang = 0,
    this.frames4Gang = 0,
    this.frames5Gang = 0,
  });
}

class DinBreakerRow {
  final String code;
  final String title;
  final String spec;
  final int modules;

  const DinBreakerRow({
    required this.code,
    required this.title,
    required this.spec,
    required this.modules,
  });
}

class DinPanelSchedule {
  final int usedModules;
  final int enclosureModules;
  final int reserveModules;
  final List<DinBreakerRow> rows;

  const DinPanelSchedule({
    this.usedModules = 0,
    this.enclosureModules = 18,
    this.reserveModules = 18,
    this.rows = const [],
  });
}

class ElectricalProReport {
  final Vec2 panelOrigin;
  final bool hasExplicitPanel;
  final List<ElectricalCableRoute> routes;
  final double cable3x15M;
  final double cable3x25M;
  final double cable3x6M;
  final double chasingMeters;
  final BackboxBom backboxes;
  final DinPanelSchedule dinPanel;

  const ElectricalProReport({
    required this.panelOrigin,
    required this.hasExplicitPanel,
    this.routes = const [],
    this.cable3x15M = 0.0,
    this.cable3x25M = 0.0,
    this.cable3x6M = 0.0,
    this.chasingMeters = 0.0,
    this.backboxes = const BackboxBom(),
    this.dinPanel = const DinPanelSchedule(),
  });

  double get totalCableM => cable3x15M + cable3x25M + cable3x6M;
}

abstract final class ElectricalProCalculator {
  static const double panelHeightMm = 1500.0;
  static const double reserveMultiplier = 1.15;

  static ElectricalCircuitPreset presetForCode(
    String? code, {
    List<ElectricalItem>? items,
  }) {
    final trimmed = code?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      for (final p in kElectricalCircuitPresets) {
        if (p.code == trimmed ||
            trimmed.startsWith('${p.code} ') ||
            trimmed.startsWith('${p.code}(')) {
          return p;
        }
      }
      final hasPower = items != null &&
          items.any((e) => e.subType.toLowerCase().contains('power'));
      if (hasPower) {
        return ElectricalCircuitPreset(
          code: trimmed,
          labelRu: '$trimmed Силовая (32А, 3×6 + УЗО)',
          breakerAmps: 32,
          cableGauge: '3×6',
          requiresRcd: true,
          colorArgb: 0xFFEF4444,
        );
      }
      final hasWet = items != null &&
          items.any((e) {
            final sub = e.subType.toLowerCase();
            return sub.contains('ip44') || sub.contains('kitchen');
          });
      if (hasWet) {
        return ElectricalCircuitPreset(
          code: trimmed,
          labelRu: '$trimmed Мокрая зона (16А, 3×2.5 + УЗО)',
          breakerAmps: 16,
          cableGauge: '3×2.5',
          requiresRcd: true,
          colorArgb: 0xFF06B6D4,
        );
      }
      final onlyLighting = items != null &&
          items.isNotEmpty &&
          items.every(
            (e) =>
                e.type == ElectricalType.light ||
                e.type == ElectricalType.switchItem,
          );
      if (onlyLighting) {
        return ElectricalCircuitPreset(
          code: trimmed,
          labelRu: '$trimmed Свет (10А, 3×1.5)',
          breakerAmps: 10,
          cableGauge: '3×1.5',
          requiresRcd: false,
          colorArgb: 0xFFF59E0B,
        );
      }
      return ElectricalCircuitPreset(
        code: trimmed,
        labelRu: '$trimmed Розетки (16А, 3×2.5)',
        breakerAmps: 16,
        cableGauge: '3×2.5',
        requiresRcd: false,
        colorArgb: 0xFF0EA5E9,
      );
    }
    return kElectricalCircuitPresets[1];
  }

  static String inferCircuitGroupCode(ElectricalItem item) {
    final explicit = item.circuitGroupId?.trim();
    if (explicit != null && explicit.isNotEmpty) {
      for (final p in kElectricalCircuitPresets) {
        if (p.code == explicit ||
            explicit.startsWith('${p.code} ') ||
            explicit.startsWith('${p.code}(')) {
          return p.code;
        }
      }
      return explicit;
    }
    if (item.type == ElectricalType.light ||
        item.type == ElectricalType.switchItem) {
      return 'ГР-1';
    }
    final sub = item.subType.toLowerCase();
    if (sub.contains('power')) return 'ГР-4';
    if (sub.contains('ip44') || sub.contains('kitchen')) return 'ГР-3';
    return 'ГР-2';
  }

  static List<ElectricalItem> resolveLinkedLightsForSwitch(
    ProjectDocument doc,
    ElectricalItem sw,
  ) {
    if (sw.type != ElectricalType.switchItem) return const [];
    final out = <ElectricalItem>[];
    for (final item in doc.electricalItems) {
      if (item.type != ElectricalType.light) continue;
      if (sw.linkedSwitchIds.contains(item.id) ||
          item.linkedSwitchIds.contains(sw.id)) {
        out.add(item);
      }
    }
    return out;
  }

  static List<ElectricalItem> resolveLinkedSwitchesForLight(
    ProjectDocument doc,
    ElectricalItem light,
  ) {
    if (light.type != ElectricalType.light) return const [];
    final out = <ElectricalItem>[];
    for (final item in doc.electricalItems) {
      if (item.type != ElectricalType.switchItem) continue;
      if (light.linkedSwitchIds.contains(item.id) ||
          item.linkedSwitchIds.contains(light.id)) {
        out.add(item);
      }
    }
    return out;
  }

  static ({Vec2 origin, bool explicit}) findPanelOrigin(ProjectDocument doc) {
    for (final o in doc.objects) {
      final lower = o.name.toLowerCase();
      if (lower.contains('электрощит') || lower.contains('щиток')) {
        return (origin: o.position, explicit: true);
      }
    }
    for (final e in doc.electricalItems) {
      if (e.subType == 'electrical_panel' ||
          e.name.toLowerCase().contains('электрощит')) {
        return (origin: e.position, explicit: true);
      }
    }
    for (final op in doc.openings) {
      if (op.type == OpeningType.door) {
        return (origin: op.position, explicit: false);
      }
    }
    if (doc.walls.isNotEmpty) {
      return (origin: doc.walls.first.start, explicit: false);
    }
    if (doc.electricalItems.isNotEmpty) {
      return (origin: doc.electricalItems.first.position, explicit: false);
    }
    return (origin: Vec2.zero, explicit: false);
  }

  static ElectricalProReport calculate(ProjectDocument doc) {
    final panel = findPanelOrigin(doc);
    final activeItems = doc.electricalItems
        .where((e) => e.subType != 'electrical_panel')
        .toList();

    if (activeItems.isEmpty) {
      return ElectricalProReport(
        panelOrigin: panel.origin,
        hasExplicitPanel: panel.explicit,
      );
    }

    final wallH = doc.wallHeightMeters.clamp(1.8, 6.0);
    final routes = <ElectricalCableRoute>[];
    double raw3x15 = 0.0;
    double raw3x25 = 0.0;
    double raw3x6 = 0.0;
    double chasingTotal = 0.0;

    final activeGroups = <String>{};
    final itemsByGroup = <String, List<ElectricalItem>>{};
    for (final item in activeItems) {
      final grp = inferCircuitGroupCode(item);
      activeGroups.add(grp);
      itemsByGroup.putIfAbsent(grp, () => <ElectricalItem>[]).add(item);
    }

    // One vertical panel trunk rise per active circuit group
    final panelRiseM = math.max(0.0, wallH - panelHeightMm / 1000.0);
    for (final grp in activeGroups) {
      final preset = presetForCode(grp, items: itemsByGroup[grp]);
      if (preset.cableGauge == '3×1.5') {
        raw3x15 += panelRiseM;
      } else if (preset.cableGauge == '3×6') {
        raw3x6 += panelRiseM;
      } else {
        raw3x25 += panelRiseM;
      }
      chasingTotal += panelRiseM;
    }

    for (final item in activeItems) {
      final grp = inferCircuitGroupCode(item);
      final preset = presetForCode(grp, items: itemsByGroup[grp]);
      final corner = Vec2(item.position.x, panel.origin.y);
      final pts = <Vec2>[
        panel.origin,
        if ((corner - panel.origin).length > 1.0 &&
            (item.position - corner).length > 1.0)
          corner,
        item.position,
      ];

      final ceilingRunM =
          ((item.position.x - panel.origin.x).abs() +
                  (item.position.y - panel.origin.y).abs()) /
              100.0;

      final double dropM = item.type == ElectricalType.light
          ? math.max(0.0, wallH - item.heightFromFloorMm / 1000.0)
          : math.max(0.0, wallH - item.heightFromFloorMm / 1000.0);
      final double itemChaseM = item.type == ElectricalType.light ? 0.0 : dropM;
      final double runTotalRaw = ceilingRunM + dropM;

      if (preset.cableGauge == '3×1.5') {
        raw3x15 += runTotalRaw;
      } else if (preset.cableGauge == '3×6') {
        raw3x6 += runTotalRaw;
      } else {
        raw3x25 += runTotalRaw;
      }
      chasingTotal += itemChaseM;

      routes.add(
        ElectricalCableRoute(
          itemId: item.id,
          groupCode: grp,
          cableGauge: preset.cableGauge,
          points: pts,
          ceilingRunM: ceilingRunM,
          dropM: dropM,
          chasingM: itemChaseM,
          totalWithReserveM: runTotalRaw * reserveMultiplier,
          colorArgb: preset.colorArgb,
        ),
      );
    }

    final backboxes = _computeBackboxBom(doc, activeItems);
    final dinPanel = _buildDinPanelSchedule(activeGroups, itemsByGroup);

    return ElectricalProReport(
      panelOrigin: panel.origin,
      hasExplicitPanel: panel.explicit,
      routes: routes,
      cable3x15M: double.parse((raw3x15 * reserveMultiplier).toStringAsFixed(2)),
      cable3x25M: double.parse((raw3x25 * reserveMultiplier).toStringAsFixed(2)),
      cable3x6M: double.parse((raw3x6 * reserveMultiplier).toStringAsFixed(2)),
      chasingMeters: double.parse(chasingTotal.toStringAsFixed(2)),
      backboxes: backboxes,
      dinPanel: dinPanel,
    );
  }

  static BackboxBom _computeBackboxBom(
    ProjectDocument doc,
    List<ElectricalItem> activeItems,
  ) {
    final wallMounted =
        activeItems.where((e) => e.type != ElectricalType.light).toList();
    if (wallMounted.isEmpty) return const BackboxBom();

    int totalBoxes = wallMounted.length;
    for (final e in wallMounted) {
      if (e.subType == 'socket_double') {
        // Double socket in a single standard backbox stays 1 post unless paired.
        totalBoxes += 0;
      }
    }

    int f1 = 0, f2 = 0, f3 = 0, f4 = 0, f5 = 0;
    final byWallSide = <String, List<({ElectricalItem item, double distCm})>>{};
    final ungrouped = <ElectricalItem>[];

    for (final e in wallMounted) {
      var wall = e.hostWallId != null ? doc.wallById(e.hostWallId!) : null;
      if (wall == null) {
        double bestDist = 25.0;
        for (final w in doc.walls) {
          final d = SegmentOps.distanceToSegment(e.position, w.start, w.end);
          if (d <= bestDist) {
            bestDist = d;
            wall = w;
          }
        }
      }
      if (wall == null) {
        ungrouped.add(e);
        continue;
      }
      final wallVec = wall.end - wall.start;
      final wallLen = wallVec.length;
      if (wallLen < 1e-4) {
        ungrouped.add(e);
        continue;
      }
      final bool isBoundToWall = e.hostWallId == wall.id;
      final t = (isBoundToWall && e.tAlongWall != null)
          ? e.tAlongWall!
          : SegmentOps.projectTOnSegment(e.position, wall.start, wall.end);
      final int sideSign;
      if (isBoundToWall) {
        sideSign = e.sideSign >= 0 ? 1 : -1;
      } else {
        final proj = SegmentOps.projectPointOnSegment(
          e.position,
          wall.start,
          wall.end,
        );
        final norm = Vec2(-wallVec.y / wallLen, wallVec.x / wallLen);
        sideSign = (e.position - proj).dot(norm) >= 0 ? 1 : -1;
      }
      final key = '${wall.id}|$sideSign';
      byWallSide
          .putIfAbsent(key, () => [])
          .add((item: e, distCm: t * wallLen));
    }

    f1 += ungrouped.length;

    void recordFrame(int gangCount) {
      int remaining = gangCount;
      while (remaining > 5) {
        f5++;
        remaining -= 5;
      }
      switch (remaining) {
        case 1:
          f1++;
          break;
        case 2:
          f2++;
          break;
        case 3:
          f3++;
          break;
        case 4:
          f4++;
          break;
        case 5:
          f5++;
          break;
      }
    }

    for (final list in byWallSide.values) {
      list.sort((a, b) => a.distCm.compareTo(b.distCm));
      int run = 1;
      for (int i = 1; i < list.length; i++) {
        final prev = list[i - 1];
        final curr = list[i];
        final sameHeight =
            (curr.item.heightFromFloorMm - prev.item.heightFromFloorMm).abs() <=
                50.0;
        final closeEnough = (curr.distCm - prev.distCm).abs() <= 8.5;
        if (sameHeight && closeEnough) {
          run++;
        } else {
          recordFrame(run);
          run = 1;
        }
      }
      recordFrame(run);
    }

    return BackboxBom(
      totalBackboxes: totalBoxes,
      frames1Gang: f1,
      frames2Gang: f2,
      frames3Gang: f3,
      frames4Gang: f4,
      frames5Gang: f5,
    );
  }

  static DinPanelSchedule _buildDinPanelSchedule(
    Set<String> activeGroups,
    Map<String, List<ElectricalItem>> itemsByGroup,
  ) {
    final rows = <DinBreakerRow>[
      const DinBreakerRow(
        code: 'QF-0',
        title: 'Вводной автомат 2P 40А (C40)',
        spec: '2P 40А',
        modules: 2,
      ),
      const DinBreakerRow(
        code: 'KV-1',
        title: 'Реле напряжения (УЗМ-51М / РН-260)',
        spec: '1P+N 63А',
        modules: 2,
      ),
    ];

    int used = 4;
    final presetCodes = <String>{};
    for (final preset in kElectricalCircuitPresets) {
      presetCodes.add(preset.code);
      if (!activeGroups.contains(preset.code)) continue;
      final count = itemsByGroup[preset.code]?.length ?? 0;
      if (preset.requiresRcd) {
        rows.add(
          DinBreakerRow(
            code: 'QD-${preset.code}',
            title: 'УЗО / Дифавтомат ${preset.code} (30мА)',
            spec: '2P ${preset.breakerAmps}А / 30мА',
            modules: 2,
          ),
        );
        used += 2;
      }
      rows.add(
        DinBreakerRow(
          code: preset.code,
          title: '${preset.labelRu} ($count т.)',
          spec: '1P C${preset.breakerAmps}А',
          modules: 1,
        ),
      );
      used += 1;
    }

    final customGroups =
        activeGroups.where((g) => !presetCodes.contains(g)).toList()..sort();
    for (final grp in customGroups) {
      final groupItems = itemsByGroup[grp] ?? const <ElectricalItem>[];
      final preset = presetForCode(grp, items: groupItems);
      if (preset.requiresRcd) {
        rows.add(
          DinBreakerRow(
            code: 'QD-$grp',
            title: 'УЗО / Дифавтомат $grp (30мА)',
            spec: '2P ${preset.breakerAmps}А / 30мА',
            modules: 2,
          ),
        );
        used += 2;
      }
      rows.add(
        DinBreakerRow(
          code: grp,
          title: '${preset.labelRu} (${groupItems.length} т.)',
          spec: '1P C${preset.breakerAmps}А',
          modules: 1,
        ),
      );
      used += 1;
    }

    final int enclosure = used <= 16 ? 18 : (used <= 22 ? 24 : 36);
    return DinPanelSchedule(
      usedModules: used,
      enclosureModules: enclosure,
      reserveModules: math.max(0, enclosure - used),
      rows: rows,
    );
  }
}
