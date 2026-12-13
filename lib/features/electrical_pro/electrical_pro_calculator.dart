import 'dart:math' as math;

import '../../core/geometry/polygon_ops.dart';
import '../../core/geometry/segment_ops.dart';
import '../../core/geometry/vec2.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/electrical_item.dart';
import '../../domain/models/electrical_panel_config.dart';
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

  // ── Detailed 1-Phase 230V Load & Visual DIN Panel Calculator ───────────────

  static int maxBreakerForGauge(String gauge) => switch (gauge) {
        '3×1.5' => 10,
        '3×2.5' => 16,
        '3×4' => 25,
        '3×6' => 32,
        '3×10' => 40,
        _ => 16,
      };

  static double sectionMm2ForGauge(String gauge) => switch (gauge) {
        '3×1.5' => 1.5,
        '3×2.5' => 2.5,
        '3×4' => 4.0,
        '3×6' => 6.0,
        '3×10' => 10.0,
        _ => 2.5,
      };

  static ({int breakerAmps, String cableGauge}) recommendSpecForWatts(
    double watts, {
    bool isLighting = false,
  }) {
    if (isLighting && watts <= 2000.0) {
      return (breakerAmps: 10, cableGauge: '3×1.5');
    }
    if (watts <= 3520.0) {
      return (breakerAmps: 16, cableGauge: '3×2.5');
    }
    if (watts <= 5500.0) {
      return (breakerAmps: 25, cableGauge: '3×4');
    }
    if (watts <= 7360.0) {
      return (breakerAmps: 32, cableGauge: '3×6');
    }
    return (breakerAmps: 40, cableGauge: '3×10');
  }

  static ElectricalLoadReport calculateDetailedLoad(ProjectDocument doc) {
    const double voltageV = 230.0;
    const double rhoCopper = 0.0175;

    final panel = findPanelOrigin(doc);
    final cfg = doc.electricalPanelConfig;
    final activeItems = doc.electricalItems
        .where((e) => e.subType != 'electrical_panel')
        .toList();
    final sockets = activeItems
        .where((e) => e.type == ElectricalType.socket)
        .toList();
    final lights = activeItems
        .where((e) => e.type == ElectricalType.light)
        .toList();

    final wallH = doc.wallHeightMeters.clamp(1.8, 6.0);
    final panelRiseM = math.max(0.0, wallH - panelHeightMm / 1000.0);

    double itemRunMeters(ElectricalItem item) {
      final ceilingRunM =
          ((item.position.x - panel.origin.x).abs() +
                  (item.position.y - panel.origin.y).abs()) /
              100.0;
      final dropM = math.max(0.0, wallH - item.heightFromFloorMm / 1000.0);
      return ceilingRunM + dropM;
    }

    final claimedIds = <String>{};
    final rawGroups = <({
      String id,
      String code,
      String name,
      bool isCustom,
      bool isLighting,
      bool isUninterruptible,
      bool isWetZone,
      bool isRcbo,
      int rcdMa,
      int breakerAmps,
      String breakerCurve,
      String cableGauge,
      double manualWatts,
      List<ElectricalItem> items,
    })>[];

    // 1. Custom / user-edited groups claim assigned items first
    for (final cg in cfg.customGroups) {
      final matched = activeItems
          .where(
            (e) =>
                cg.assignedItemIds.contains(e.id) ||
                (e.circuitGroupId?.trim() == cg.code && cg.code.isNotEmpty),
          )
          .toList();
      for (final m in matched) {
        claimedIds.add(m.id);
      }
      rawGroups.add((
        id: cg.id,
        code: cg.code,
        name: cg.name,
        isCustom: true,
        isLighting: cg.cableGauge == '3×1.5' &&
            matched.every((e) => e.type != ElectricalType.socket),
        isUninterruptible: cg.isUninterruptible,
        isWetZone: cg.isWetZone,
        isRcbo: cg.isRcbo,
        rcdMa: cg.rcdMa,
        breakerAmps: cg.breakerAmps,
        breakerCurve: cg.breakerCurve,
        cableGauge: cg.cableGauge,
        manualWatts: cg.manualPowerWatts,
        items: matched,
      ));
    }

    int nextAutoIdx = 1;
    String nextAutoCode() => 'Л${nextAutoIdx++}';

    // 2. Remaining sockets -> dedicated lines, uninterruptible 24/7, wet zone, or room groups
    final regularByRoom = <String, List<ElectricalItem>>{};
    final uninterruptibleSockets = <ElectricalItem>[];
    final wetSockets = <ElectricalItem>[];

    for (final s in sockets) {
      if (claimedIds.contains(s.id)) continue;
      final w = s.totalPowerWatts;
      final isDedicated = w >= 2000.0 ||
          s.consumers.any((c) => c.requiresDedicatedLine) ||
          s.subType == 'socket_power';

      if (isDedicated) {
        final primaryName = s.consumers.isNotEmpty
            ? s.consumers.map((c) => c.name).join(' + ')
            : (s.groupLabel.isNotEmpty ? s.groupLabel : s.name);
        final effW = w > 0
            ? w
            : (s.subType == 'socket_power' ? 5000.0 : 2200.0);
        final spec = recommendSpecForWatts(effW);
        final isWet = s.subType == 'socket_ip44' || s.hasWetConsumer;
        final isUnint = cfg.hasMasterSwitch && s.hasUninterruptibleConsumer;
        rawGroups.add((
          id: 'auto_${s.id}',
          code: nextAutoCode(),
          name: primaryName,
          isCustom: false,
          isLighting: false,
          isUninterruptible: isUnint,
          isWetZone: isWet,
          isRcbo: isWet || effW >= 3500.0,
          rcdMa: isWet ? 10 : 30,
          breakerAmps: spec.breakerAmps,
          breakerCurve: 'C',
          cableGauge: spec.cableGauge,
          manualWatts: w > 0 ? 0.0 : effW,
          items: [s],
        ));
        claimedIds.add(s.id);
      } else if (cfg.hasMasterSwitch && s.hasUninterruptibleConsumer) {
        uninterruptibleSockets.add(s);
        claimedIds.add(s.id);
      } else if (s.subType == 'socket_ip44' || s.hasWetConsumer) {
        wetSockets.add(s);
        claimedIds.add(s.id);
      } else {
        String roomName = 'Общие';
        for (final z in doc.zones) {
          if (z.effectiveFloorPolygon.length >= 3 &&
              PolygonOps.pointInPolygon(s.position, z.effectiveFloorPolygon)) {
            roomName = z.name;
            break;
          }
        }
        regularByRoom.putIfAbsent(roomName, () => []).add(s);
        claimedIds.add(s.id);
      }
    }

    if (uninterruptibleSockets.isNotEmpty) {
      final sumW = uninterruptibleSockets.fold(
        0.0,
        (acc, e) => acc + (e.totalPowerWatts > 0 ? e.totalPowerWatts : 150.0),
      );
      final spec = recommendSpecForWatts(sumW);
      rawGroups.add((
        id: 'auto_unint_247',
        code: nextAutoCode(),
        name: 'Неотключаемая линия (24/7)',
        isCustom: false,
        isLighting: false,
        isUninterruptible: true,
        isWetZone: uninterruptibleSockets.any((e) => e.hasWetConsumer),
        isRcbo: true,
        rcdMa: 30,
        breakerAmps: spec.breakerAmps,
        breakerCurve: 'C',
        cableGauge: spec.cableGauge,
        manualWatts: 0.0,
        items: uninterruptibleSockets,
      ));
    }

    if (wetSockets.isNotEmpty) {
      final sumW = wetSockets.fold(
        0.0,
        (acc, e) => acc + (e.totalPowerWatts > 0 ? e.totalPowerWatts : 500.0),
      );
      final spec = recommendSpecForWatts(sumW);
      rawGroups.add((
        id: 'auto_wet',
        code: nextAutoCode(),
        name: 'Розетки — Влажная зона',
        isCustom: false,
        isLighting: false,
        isUninterruptible: false,
        isWetZone: true,
        isRcbo: true,
        rcdMa: 10,
        breakerAmps: spec.breakerAmps,
        breakerCurve: 'C',
        cableGauge: spec.cableGauge,
        manualWatts: 0.0,
        items: wetSockets,
      ));
    }

    // Pack regular sockets per room into <= 3500W lines
    for (final entry in regularByRoom.entries) {
      final room = entry.key;
      final roomSockets = entry.value;
      final chunks = <List<ElectricalItem>>[];
      var currentChunk = <ElectricalItem>[];
      double currentW = 0.0;

      for (final s in roomSockets) {
        final w = s.totalPowerWatts > 0 ? s.totalPowerWatts : 300.0;
        if (currentChunk.isNotEmpty && currentW + w > 3500.0) {
          chunks.add(currentChunk);
          currentChunk = [s];
          currentW = w;
        } else {
          currentChunk.add(s);
          currentW += w;
        }
      }
      if (currentChunk.isNotEmpty) chunks.add(currentChunk);

      for (int i = 0; i < chunks.length; i++) {
        final chunk = chunks[i];
        final suffix = chunks.length > 1 ? ' (${i + 1})' : '';
        rawGroups.add((
          id: 'auto_room_${room}_$i',
          code: nextAutoCode(),
          name: 'Розетки — $room$suffix',
          isCustom: false,
          isLighting: false,
          isUninterruptible: false,
          isWetZone: false,
          isRcbo: false,
          rcdMa: 30,
          breakerAmps: 16,
          breakerCurve: 'C',
          cableGauge: '3×2.5',
          manualWatts: 0.0,
          items: chunk,
        ));
      }
    }

    // 3. Remaining lights -> 1 or 2 lighting lines
    final remainingLights =
        lights.where((l) => !claimedIds.contains(l.id)).toList();
    if (remainingLights.isNotEmpty) {
      if (remainingLights.length >= 6) {
        final mid = (remainingLights.length / 2).ceil();
        final g1 = remainingLights.sublist(0, mid);
        final g2 = remainingLights.sublist(mid);
        rawGroups.add((
          id: 'auto_light_1',
          code: nextAutoCode(),
          name: 'Освещение — Группа 1',
          isCustom: false,
          isLighting: true,
          isUninterruptible: false,
          isWetZone: false,
          isRcbo: false,
          rcdMa: 30,
          breakerAmps: 10,
          breakerCurve: 'B',
          cableGauge: '3×1.5',
          manualWatts: 0.0,
          items: g1,
        ));
        rawGroups.add((
          id: 'auto_light_2',
          code: nextAutoCode(),
          name: 'Освещение — Группа 2',
          isCustom: false,
          isLighting: true,
          isUninterruptible: false,
          isWetZone: false,
          isRcbo: false,
          rcdMa: 30,
          breakerAmps: 10,
          breakerCurve: 'B',
          cableGauge: '3×1.5',
          manualWatts: 0.0,
          items: g2,
        ));
      } else {
        rawGroups.add((
          id: 'auto_light_1',
          code: nextAutoCode(),
          name: 'Освещение',
          isCustom: false,
          isLighting: true,
          isUninterruptible: false,
          isWetZone: false,
          isRcbo: false,
          rcdMa: 30,
          breakerAmps: 10,
          breakerCurve: 'B',
          cableGauge: '3×1.5',
          manualWatts: 0.0,
          items: remainingLights,
        ));
      }
    }

    // 4. Compute electrical metrics & cable lengths per line
    final lines = <ElectricalCircuitLineReport>[];
    final alerts = <ElectricalValidationAlert>[];

    double c15 = 0.0, c25 = 0.0, c4 = 0.0, c6 = 0.0, c10 = 0.0;
    double chasingM = 0.0;
    double totalInstalledW = 0.0;

    if (!panel.explicit && activeItems.isNotEmpty) {
      alerts.add(const ElectricalValidationAlert(
        level: ElectricalAlertLevel.info,
        title: 'Щиток не размещён на плане',
        message:
            'Длины кабелей и падение напряжения ΔU% рассчитаны от входной двери. Установите «Электрощиток (DIN)» на план для точной трассировки.',
      ));
    }

    // Per-socket > 3520W check on standard 16A sockets
    for (final s in sockets) {
      if (s.subType != 'socket_power' && s.totalPowerWatts > 3520.0) {
        alerts.add(ElectricalValidationAlert(
          level: ElectricalAlertLevel.danger,
          title: 'Перегруз розетки «${s.name}»',
          message:
              'Подключено ${s.totalPowerWatts.round()} Вт (> 3520 Вт / 16 А для бытовой розетки). Разделите приборы по разным точкам или смените на силовую.',
        ));
      }
    }

    for (final g in rawGroups) {
      double lineWatts = g.manualWatts;
      double weightedCosPhiSum = g.manualWatts * 0.95;
      final consumerLabels = <String>[];
      double lineLengthRaw = g.items.isNotEmpty ? panelRiseM : 0.0;
      double maxSingleRun = 0.0;

      for (final item in g.items) {
        final run = itemRunMeters(item);
        lineLengthRaw += run;
        if (run > maxSingleRun) maxSingleRun = run;
        if (item.type != ElectricalType.light) {
          chasingM += math.max(0.0, wallH - item.heightFromFloorMm / 1000.0);
        }

        if (item.consumers.isNotEmpty) {
          for (final c in item.consumers) {
            lineWatts += c.powerWatts;
            weightedCosPhiSum += c.powerWatts * c.cosPhi;
            consumerLabels.add('${c.name} (${c.powerWatts.round()} Вт)');
          }
        } else if (g.manualWatts <= 0) {
          final fallbackW = item.type == ElectricalType.light
              ? 60.0
              : (item.subType == 'socket_power' ? 5000.0 : 300.0);
          lineWatts += fallbackW;
          weightedCosPhiSum += fallbackW * 0.95;
          consumerLabels.add(
            item.type == ElectricalType.light
                ? '${item.name} (~60 Вт)'
                : '${item.name} (резерв ~${fallbackW.round()} Вт)',
          );
        } else {
          consumerLabels.add(item.name);
        }
      }

      if (g.items.isEmpty && g.manualWatts > 0) {
        consumerLabels.add('Ручная нагрузка (${g.manualWatts.round()} Вт)');
      }
      if (g.items.isNotEmpty) {
        chasingM += panelRiseM;
      }

      final avgCosPhi =
          lineWatts > 0 ? (weightedCosPhiSum / lineWatts).clamp(0.7, 1.0) : 0.95;
      final designCurrentA = lineWatts / (voltageV * avgCosPhi);
      final lineLengthWithReserve = lineLengthRaw * reserveMultiplier;

      switch (g.cableGauge) {
        case '3×1.5':
          c15 += lineLengthWithReserve;
          break;
        case '3×4':
          c4 += lineLengthWithReserve;
          break;
        case '3×6':
          c6 += lineLengthWithReserve;
          break;
        case '3×10':
          c10 += lineLengthWithReserve;
          break;
        default:
          c25 += lineLengthWithReserve;
          break;
      }

      final sectionMm2 = sectionMm2ForGauge(g.cableGauge);
      final deltaUV =
          (2.0 * rhoCopper * maxSingleRun * designCurrentA) / sectionMm2;
      final dropPct = (deltaUV / voltageV) * 100.0;

      final isOverloaded = designCurrentA > g.breakerAmps + 0.05;
      final hasCableMismatch = g.breakerAmps > maxBreakerForGauge(g.cableGauge);
      final hasDropWarn = dropPct > 3.0 && dropPct <= 5.0;
      final hasDropDanger = dropPct > 5.0;

      if (isOverloaded) {
        alerts.add(ElectricalValidationAlert(
          level: ElectricalAlertLevel.danger,
          title: 'Перегрузка линии ${g.code} «${g.name}»',
          message:
              'Расчётный ток ${designCurrentA.toStringAsFixed(1)} А превышает номинал автомата ${g.breakerAmps} А. Разделите линию или увеличьте кабель и автомат.',
        ));
      }
      if (hasCableMismatch) {
        alerts.add(ElectricalValidationAlert(
          level: ElectricalAlertLevel.danger,
          title: 'Нарушение ПУЭ на линии ${g.code}',
          message:
              'Автомат ${g.breakerAmps} А не защищает кабель ${g.cableGauge} (максимум ${maxBreakerForGauge(g.cableGauge)} А).',
        ));
      }
      if (g.isWetZone && g.rcdMa == 0) {
        alerts.add(ElectricalValidationAlert(
          level: ElectricalAlertLevel.danger,
          title: 'Нет УЗО во влажной зоне (${g.code})',
          message:
              'По ПУЭ / СП 256 для влажных зон обязательно УЗО или дифавтомат (10 или 30 мА).',
        ));
      }
      if (hasDropDanger) {
        alerts.add(ElectricalValidationAlert(
          level: ElectricalAlertLevel.danger,
          title: 'Большое падение напряжения на ${g.code} (${dropPct.toStringAsFixed(1)}%)',
          message:
              'При длине трассы ${maxSingleRun.toStringAsFixed(1)} м потеря > 5%. Увеличьте сечение кабеля.',
        ));
      } else if (hasDropWarn) {
        alerts.add(ElectricalValidationAlert(
          level: ElectricalAlertLevel.warning,
          title: 'Падение напряжения на ${g.code}: ${dropPct.toStringAsFixed(1)}%',
          message:
              'Рекомендуемая потеря для освещения/розеток — до 3%. Рассмотрите кабель на ступень толще.',
        ));
      }

      totalInstalledW += lineWatts;

      lines.add(ElectricalCircuitLineReport(
        id: g.id,
        code: g.code,
        name: g.name,
        isCustom: g.isCustom,
        isLighting: g.isLighting,
        isUninterruptible: g.isUninterruptible,
        isWetZone: g.isWetZone,
        isRcbo: g.isRcbo,
        rcdMa: g.rcdMa,
        itemIds: g.items.map((e) => e.id).toList(),
        consumerSummary: consumerLabels,
        totalWatts: lineWatts,
        designCurrentA: designCurrentA,
        breakerAmps: g.breakerAmps,
        breakerCurve: g.breakerCurve,
        cableGauge: g.cableGauge,
        cableLengthM: lineLengthWithReserve,
        voltageDropPercent: dropPct,
        isOverloaded: isOverloaded,
        hasCableMismatch: hasCableMismatch,
        hasVoltageDropWarning: hasDropWarn,
        hasVoltageDropDanger: hasDropDanger,
      ));
    }

    final installedKw = totalInstalledW / 1000.0;
    final demandK = cfg.demandFactor.clamp(0.4, 1.0);
    final calculatedKw = installedKw * demandK;
    final calculatedCurrentA = (calculatedKw * 1000.0) / voltageV;
    final inputLimitKw = (cfg.inputBreakerAmps * voltageV) / 1000.0;

    if (calculatedKw > inputLimitKw + 0.05) {
      alerts.add(ElectricalValidationAlert(
        level: ElectricalAlertLevel.danger,
        title: 'Превышена мощность вводного автомата',
        message:
            'Расчётная нагрузка ${calculatedKw.toStringAsFixed(1)} кВт (с Кс=${demandK.toStringAsFixed(2)}) больше лимита ввода ${inputLimitKw.toStringAsFixed(1)} кВт (${cfg.inputBreakerAmps} А).',
      ));
    }

    // 5. Build visual DIN rail module list
    final modules = <DinModuleTile>[
      DinModuleTile(
        code: 'QF0',
        shortLabel: 'Ввод',
        subLabel: '2P C${cfg.inputBreakerAmps}',
        modules: 2,
        colorArgb: 0xFFDC2626,
      ),
    ];

    if (cfg.hasVoltageRelay) {
      final rnAmps = cfg.inputBreakerAmps >= 50 ? 63 : 50;
      modules.add(DinModuleTile(
        code: 'РН',
        shortLabel: 'Реле U',
        subLabel: '$rnAmps А',
        modules: 2,
        colorArgb: 0xFFF59E0B,
      ));
    }

    final unintLines = lines.where((l) => l.isUninterruptible).toList();
    final normalLines = lines.where((l) => !l.isUninterruptible).toList();

    // Uninterruptible 24/7 section goes BEFORE Master Switch!
    if (cfg.hasMasterSwitch && unintLines.isNotEmpty) {
      final unintNonRcbo = unintLines.where((l) => !l.isRcbo && l.rcdMa > 0).toList();
      if (unintNonRcbo.isNotEmpty) {
        modules.add(const DinModuleTile(
          code: 'УЗО-24',
          shortLabel: 'УЗО 24/7',
          subLabel: '40А/30мА',
          modules: 2,
          colorArgb: 0xFF10B981,
          isUninterruptible: true,
        ));
      }
      for (final l in unintLines) {
        if (l.isRcbo) {
          modules.add(DinModuleTile(
            code: l.code,
            shortLabel: 'Диф 24/7',
            subLabel: '${l.breakerCurve}${l.breakerAmps}/${l.rcdMa}',
            modules: 2,
            colorArgb: 0xFF059669,
            isUninterruptible: true,
          ));
        } else {
          modules.add(DinModuleTile(
            code: l.code,
            shortLabel: '24/7',
            subLabel: '${l.breakerCurve}${l.breakerAmps}',
            modules: 1,
            colorArgb: 0xFF10B981,
            isUninterruptible: true,
          ));
        }
      }
    }

    if (cfg.hasMasterSwitch) {
      modules.add(DinModuleTile(
        code: 'QS',
        shortLabel: 'Мастер',
        subLabel: 'ВН ${math.max(40, cfg.inputBreakerAmps)}А',
        modules: 2,
        colorArgb: 0xFF6366F1,
      ));
    }

    // Disconnectable lines (RCBOs + group RCDs with <=5 breakers per RCD)
    final discLines = cfg.hasMasterSwitch ? normalLines : lines;
    final rcboLines = discLines.where((l) => l.isRcbo).toList();
    final standardRcdLines =
        discLines.where((l) => !l.isRcbo && l.rcdMa > 0).toList();
    final directLines =
        discLines.where((l) => !l.isRcbo && l.rcdMa == 0).toList();

    for (final l in rcboLines) {
      modules.add(DinModuleTile(
        code: l.code,
        shortLabel: l.isWetZone ? 'Диф влаж' : 'Дифавт',
        subLabel: '${l.breakerCurve}${l.breakerAmps}/${l.rcdMa}',
        modules: 2,
        colorArgb: l.isWetZone ? 0xFF06B6D4 : 0xFFEA580C,
      ));
    }

    const int maxBreakersPerRcd = 5;
    int rcdGroupIdx = 1;
    for (int i = 0; i < standardRcdLines.length; i += maxBreakersPerRcd) {
      final chunk = standardRcdLines.sublist(
        i,
        math.min(i + maxBreakersPerRcd, standardRcdLines.length),
      );
      modules.add(DinModuleTile(
        code: 'УЗО$rcdGroupIdx',
        shortLabel: 'УЗО гр.$rcdGroupIdx',
        subLabel: '40А/30мА',
        modules: 2,
        colorArgb: 0xFF0EA5E9,
      ));
      rcdGroupIdx++;
      for (final l in chunk) {
        modules.add(DinModuleTile(
          code: l.code,
          shortLabel: l.isLighting ? 'Свет' : 'Роз.',
          subLabel: '${l.breakerCurve}${l.breakerAmps}',
          modules: 1,
          colorArgb: l.isLighting ? 0xFFF59E0B : 0xFF3B82F6,
        ));
      }
    }

    for (final l in directLines) {
      modules.add(DinModuleTile(
        code: l.code,
        shortLabel: l.isLighting ? 'Свет' : 'Линия',
        subLabel: '${l.breakerCurve}${l.breakerAmps}',
        modules: 1,
        colorArgb: l.isLighting ? 0xFFF59E0B : 0xFF64748B,
      ));
    }

    final usedModules = modules.fold(0, (sum, m) => sum + m.modules);
    final minWithReserve = (usedModules * 1.25).ceil();
    const tiers = [12, 18, 24, 36, 48, 54, 72];
    int enclosureModules = 72;
    for (final t in tiers) {
      if (t >= minWithReserve) {
        enclosureModules = t;
        break;
      }
    }
    final reserveModules = math.max(0, enclosureModules - usedModules);

    // Slice modules into visual DIN rails of cfg.modulesPerRow (12 or 18)
    final rowCap = cfg.modulesPerRow == 18 ? 18 : 12;
    final rails = <DinRailVisualRow>[];
    var curRowTiles = <DinModuleTile>[];
    var curRowUsed = 0;
    int railNumber = 1;

    for (final m in modules) {
      if (curRowUsed + m.modules > rowCap && curRowTiles.isNotEmpty) {
        while (curRowUsed < rowCap) {
          curRowTiles.add(const DinModuleTile(
            code: '',
            shortLabel: 'Резерв',
            subLabel: '1 мод',
            modules: 1,
            colorArgb: 0xFF475569,
            isReserve: true,
          ));
          curRowUsed++;
        }
        rails.add(DinRailVisualRow(
          railIndex: railNumber++,
          capacityModules: rowCap,
          tiles: curRowTiles,
        ));
        curRowTiles = [];
        curRowUsed = 0;
      }
      curRowTiles.add(m);
      curRowUsed += m.modules;
    }

    // Pad current rail & add remaining reserve rails up to enclosureModules
    final totalRailsNeeded = math.max(1, (enclosureModules / rowCap).ceil());
    while (rails.length < totalRailsNeeded) {
      while (curRowUsed < rowCap) {
        curRowTiles.add(const DinModuleTile(
          code: '',
          shortLabel: 'Резерв',
          subLabel: '1 мод',
          modules: 1,
          colorArgb: 0xFF475569,
          isReserve: true,
        ));
        curRowUsed++;
      }
      rails.add(DinRailVisualRow(
        railIndex: railNumber++,
        capacityModules: rowCap,
        tiles: curRowTiles,
      ));
      curRowTiles = [];
      curRowUsed = 0;
    }

    // 6. Build aggregated BOM
    final bom = <ElectricalBomItem>[
      ElectricalBomItem(
        category: 'Щит и шины',
        title: 'Корпус электрощита (встраиваемый / накладной)',
        spec: '$enclosureModules модулей (ряд по $rowCap мод.)',
        quantity: 1,
        unit: 'шт.',
      ),
      const ElectricalBomItem(
        category: 'Щит и шины',
        title: 'Шины N и PE на DIN-изоляторах',
        spec: 'Комплект нулевой и заземляющей шин',
        quantity: 1,
        unit: 'компл.',
      ),
    ];

    final moduleCounts = <String, ({String title, String spec, int count})>{};
    for (final m in modules) {
      if (m.isReserve) continue;
      final key = '${m.shortLabel}|${m.subLabel}|${m.modules}';
      final prev = moduleCounts[key];
      moduleCounts[key] = (
        title: m.code == 'QF0'
            ? 'Вводной автоматический выключатель'
            : (m.code == 'РН'
                ? 'Реле контроля напряжения'
                : (m.code == 'QS'
                    ? 'Мастер-выключатель нагрузки (2P)'
                    : (m.shortLabel.startsWith('УЗО')
                        ? 'УЗО (тип A)'
                        : (m.shortLabel.startsWith('Диф')
                            ? 'Дифавтомат (тип A)'
                            : 'Автоматический выключатель 1P')))),
        spec: m.subLabel,
        count: (prev?.count ?? 0) + 1,
      );
    }
    for (final entry in moduleCounts.values) {
      bom.add(ElectricalBomItem(
        category: 'Модульная автоматика',
        title: entry.title,
        spec: entry.spec,
        quantity: entry.count,
        unit: 'шт.',
      ));
    }

    var overall = ElectricalAlertLevel.info;
    for (final a in alerts) {
      if (a.level == ElectricalAlertLevel.danger) {
        overall = ElectricalAlertLevel.danger;
        break;
      }
      if (a.level == ElectricalAlertLevel.warning) {
        overall = ElectricalAlertLevel.warning;
      }
    }

    return ElectricalLoadReport(
      panelConfig: cfg,
      hasExplicitPanel: panel.explicit,
      voltageV: voltageV,
      installedPowerKw: installedKw,
      calculatedPowerKw: calculatedKw,
      calculatedCurrentA: calculatedCurrentA,
      inputLimitKw: inputLimitKw,
      lines: lines,
      alerts: alerts,
      overallLevel: overall,
      dinRails: rails,
      usedModules: usedModules,
      enclosureModules: enclosureModules,
      reserveModules: reserveModules,
      cable3x15M: double.parse(c15.toStringAsFixed(1)),
      cable3x25M: double.parse(c25.toStringAsFixed(1)),
      cable3x4M: double.parse(c4.toStringAsFixed(1)),
      cable3x6M: double.parse(c6.toStringAsFixed(1)),
      cable3x10M: double.parse(c10.toStringAsFixed(1)),
      chasingM: double.parse(chasingM.toStringAsFixed(1)),
      backboxes: _computeBackboxBom(doc, activeItems),
      bom: bom,
    );
  }
}

enum ElectricalAlertLevel { info, warning, danger }

class ElectricalValidationAlert {
  final ElectricalAlertLevel level;
  final String title;
  final String message;

  const ElectricalValidationAlert({
    required this.level,
    required this.title,
    required this.message,
  });
}

class ElectricalCircuitLineReport {
  final String id;
  final String code;
  final String name;
  final bool isCustom;
  final bool isLighting;
  final bool isUninterruptible;
  final bool isWetZone;
  final bool isRcbo;
  final int rcdMa;
  final List<String> itemIds;
  final List<String> consumerSummary;
  final double totalWatts;
  final double designCurrentA;
  final int breakerAmps;
  final String breakerCurve;
  final String cableGauge;
  final double cableLengthM;
  final double voltageDropPercent;
  final bool isOverloaded;
  final bool hasCableMismatch;
  final bool hasVoltageDropWarning;
  final bool hasVoltageDropDanger;

  const ElectricalCircuitLineReport({
    required this.id,
    required this.code,
    required this.name,
    required this.isCustom,
    required this.isLighting,
    required this.isUninterruptible,
    required this.isWetZone,
    required this.isRcbo,
    required this.rcdMa,
    required this.itemIds,
    required this.consumerSummary,
    required this.totalWatts,
    required this.designCurrentA,
    required this.breakerAmps,
    required this.breakerCurve,
    required this.cableGauge,
    required this.cableLengthM,
    required this.voltageDropPercent,
    required this.isOverloaded,
    required this.hasCableMismatch,
    required this.hasVoltageDropWarning,
    required this.hasVoltageDropDanger,
  });
}

class DinModuleTile {
  final String code;
  final String shortLabel;
  final String subLabel;
  final int modules;
  final int colorArgb;
  final bool isReserve;
  final bool isUninterruptible;

  const DinModuleTile({
    required this.code,
    required this.shortLabel,
    required this.subLabel,
    required this.modules,
    required this.colorArgb,
    this.isReserve = false,
    this.isUninterruptible = false,
  });
}

class DinRailVisualRow {
  final int railIndex;
  final int capacityModules;
  final List<DinModuleTile> tiles;

  const DinRailVisualRow({
    required this.railIndex,
    required this.capacityModules,
    required this.tiles,
  });
}

class ElectricalBomItem {
  final String category;
  final String title;
  final String spec;
  final int quantity;
  final String unit;

  const ElectricalBomItem({
    required this.category,
    required this.title,
    required this.spec,
    required this.quantity,
    required this.unit,
  });
}

class ElectricalLoadReport {
  final ElectricalPanelConfig panelConfig;
  final bool hasExplicitPanel;
  final double voltageV;
  final double installedPowerKw;
  final double calculatedPowerKw;
  final double calculatedCurrentA;
  final double inputLimitKw;
  final List<ElectricalCircuitLineReport> lines;
  final List<ElectricalValidationAlert> alerts;
  final ElectricalAlertLevel overallLevel;
  final List<DinRailVisualRow> dinRails;
  final int usedModules;
  final int enclosureModules;
  final int reserveModules;
  final double cable3x15M;
  final double cable3x25M;
  final double cable3x4M;
  final double cable3x6M;
  final double cable3x10M;
  final double chasingM;
  final BackboxBom backboxes;
  final List<ElectricalBomItem> bom;

  const ElectricalLoadReport({
    required this.panelConfig,
    required this.hasExplicitPanel,
    required this.voltageV,
    required this.installedPowerKw,
    required this.calculatedPowerKw,
    required this.calculatedCurrentA,
    required this.inputLimitKw,
    required this.lines,
    required this.alerts,
    required this.overallLevel,
    required this.dinRails,
    required this.usedModules,
    required this.enclosureModules,
    required this.reserveModules,
    required this.cable3x15M,
    required this.cable3x25M,
    required this.cable3x4M,
    required this.cable3x6M,
    required this.cable3x10M,
    required this.chasingM,
    required this.backboxes,
    required this.bom,
  });
}
