import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../app/ui_interop.dart';
import '../../../core/geometry/clearance_ops.dart';
import '../../../core/geometry/electrical_snap.dart';
import '../../../core/geometry/segment_ops.dart';
import '../../../core/geometry/vec2.dart';
import '../../../core/geometry/wall_deductions.dart';
import '../../../domain/commands/electrical_commands.dart';
import '../../../domain/commands/wall_commands.dart';
import '../../../domain/models/editor_enums.dart';
import '../../../domain/models/electrical_item.dart';
import '../../../domain/models/interior_object.dart';
import '../../../domain/models/wall.dart';
import '../../../domain/models/wall_opening.dart';
import '../../../domain/presets/wall_presets.dart';

const List<double> kGridStepsCm = [5.0, 10.0, 20.0, 25.0, 50.0];

List<Color> get kZonePaletteColors =>
    kZonePaletteArgb.map((c) => Color(c)).toList();

class ElectricalWallBinding {
  final Wall wall;
  final Offset proj;
  final double distCm;
  final bool fromStart;
  final Offset badgeCenter;
  final double wallLenCm;
  final Offset roomDir;
  final double side;

  const ElectricalWallBinding({
    required this.wall,
    required this.proj,
    required this.distCm,
    required this.fromStart,
    required this.badgeCenter,
    required this.wallLenCm,
    required this.roomDir,
    required this.side,
  });
}

ElectricalWallBinding? getElectricalWallBinding(
  ElectricalItem item,
  List<Wall> walls,
  double canvasScale,
) {
  final res = ElectricalSnap.getElectricalWallBinding(
    item.toGeo(),
    walls.map((w) => w.toGeo()).toList(),
    canvasScale,
  );
  if (res == null) return null;
  final matchedWall = walls.where((w) => w.id == res.wall.id).firstOrNull;
  if (matchedWall == null) return null;
  return ElectricalWallBinding(
    wall: matchedWall,
    proj: res.proj.toOffset,
    distCm: res.distCm,
    fromStart: res.fromStart,
    badgeCenter: res.badgeCenter.toOffset,
    wallLenCm: res.wallLenCm,
    roomDir: res.roomDir.toOffset,
    side: res.side,
  );
}

List<({Wall wall, Offset proj, double distCm})> findNearestWallsForLightOnWalls(
  Offset lightPos,
  List<Wall> walls,
) {
  final res = ElectricalSnap.findNearestWallsForLightOnWalls(
    lightPos.toVec2,
    walls.map((w) => w.toGeo()).toList(),
  );
  final out = <({Wall wall, Offset proj, double distCm})>[];
  for (final r in res) {
    final w = walls.where((e) => e.id == r.wall.id).firstOrNull;
    if (w != null) {
      out.add((wall: w, proj: r.proj.toOffset, distCm: r.distCm));
    }
  }
  return out;
}

Offset projectPointOnSegment(Offset p, Offset v, Offset w) =>
    SegmentOps.projectPointOnSegment(p.toVec2, v.toVec2, w.toVec2).toOffset;

(double, double) calcWallDeductions(Wall wall, List<Wall> allWalls) =>
    WallDeductions.calcWallDeductions(
      wall.toGeo(),
      allWalls.map((w) => w.toGeo()).toList(),
    );

double calcWallInternalLength(Wall wall, List<Wall> allWalls) =>
    WallDeductions.calcWallInternalLength(
      wall.toGeo(),
      allWalls.map((w) => w.toGeo()).toList(),
    );

FurnitureWallDistances computeFurnitureWallDistances(
  InteriorObject obj,
  List<Wall> walls,
) =>
    ClearanceOps.computeFurnitureWallDistances(
      obj.toGeo(),
      walls.map((w) => w.toGeo()).toList(),
    );

void snapOpeningToNearestWall(
  AppController controller,
  WallOpening opening,
  Offset rawWorldPos,
) {
  final doc = controller.docStore.document;
  final double snapDistance = 35.0 / controller.viewportStore.canvasScale;
  Wall? bestWall;
  Offset? bestProjection;
  double minDist = snapDistance;

  for (final wall in doc.walls) {
    final proj =
        projectPointOnSegment(rawWorldPos, wall.start.toOffset, wall.end.toOffset);
    final dist = (rawWorldPos - proj).distance;
    if (dist < minDist) {
      minDist = dist;
      bestWall = wall;
      bestProjection = proj;
    }
  }

  if (bestWall != null && bestProjection != null) {
    opening.hostWallId = bestWall.id;
    opening.tAlongWall = SegmentOps.projectTOnSegment(
      bestProjection.toVec2,
      bestWall.start,
      bestWall.end,
    );
    opening.position = bestProjection.toVec2;
    final dir = bestWall.end - bestWall.start;
    opening.rotation = math.atan2(dir.dy, dir.dx);
    opening.depthCm = bestWall.thicknessCm;
  } else {
    opening.hostWallId = null;
    opening.tAlongWall = null;
    if (doc.snapSettings.snapToGrid) {
      final step = doc.snapSettings.gridStepCm;
      opening.position = Vec2(
        (rawWorldPos.dx / step).round() * step,
        (rawWorldPos.dy / step).round() * step,
      );
    } else {
      opening.position = rawWorldPos.toVec2;
    }
  }
}

void parametricResizeWall(
  AppController controller,
  Wall wall,
  double deltaLenPx,
  int mode,
) {
  if (deltaLenPx.abs() < 0.1) return;
  controller.docStore.execute(
    ParametricResizeWallCommand(
      wallId: wall.id,
      deltaLenPx: deltaLenPx,
      mode: mode,
    ),
  );
}

void setElectricalItemDistanceAlongWall(
  AppController controller,
  ElectricalItem item,
  double newDistCm, {
  bool? fromStart,
}) {
  if (item.type == ElectricalType.light) return;
  final doc = controller.docStore.document;
  final binding = getElectricalWallBinding(
    item,
    doc.walls,
    controller.viewportStore.canvasScale,
  );
  if (binding == null) return;

  final wall = binding.wall;
  final wallLen = binding.wallLenCm;
  if (wallLen < 0.1) return;
  final sideSign = binding.side >= 0 ? 1 : -1;

  const minMargin = 6.0;
  final maxMargin = math.max(minMargin, wallLen - minMargin);
  final clampedDist = newDistCm.clamp(minMargin, maxMargin);

  final bool useFromStart = fromStart ?? binding.fromStart;
  final targetDistCm = useFromStart ? clampedDist : (wallLen - clampedDist);
  final targetT = (targetDistCm / wallLen).clamp(0.0, 1.0);

  final reprojected = item.clone()
    ..hostWallId = wall.id
    ..tAlongWall = targetT
    ..sideSign = sideSign;
  reprojected.reprojectFromWall(wall);

  controller.docStore.execute(
    UpdateElectricalCommand(
      itemId: item.id,
      hostWallId: reprojected.hostWallId,
      tAlongWall: reprojected.tAlongWall,
      sideSign: reprojected.sideSign,
      position: reprojected.position,
      rotationDeg: reprojected.rotationDeg,
    ),
  );
}

void showFloatingSnackBar(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 92),
        backgroundColor: isError ? const Color(0xFFDC2626) : null,
        duration: const Duration(seconds: 3),
        content: Text(message),
      ),
    );
}

bool isCompactScreen(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 640.0;

EdgeInsets adaptiveDialogInsetPadding(BuildContext context) =>
    isCompactScreen(context)
        ? const EdgeInsets.symmetric(horizontal: 10, vertical: 14)
        : const EdgeInsets.symmetric(horizontal: 32, vertical: 24);

double adaptiveDialogWidth(BuildContext context, double desktopWidth) {
  final w = MediaQuery.sizeOf(context).width;
  return math.min(desktopWidth, math.max(240.0, w - 28.0));
}

Widget buildAdaptiveKvRow({
  required String label,
  required String value,
  Color? labelColor,
  Color? valueColor,
  double labelFontSize = 12.0,
  double valueFontSize = 12.5,
  bool boldValue = true,
}) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: Text(
            label,
            style: TextStyle(fontSize: labelFontSize, color: labelColor),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          flex: 2,
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: valueFontSize,
                fontWeight: boldValue ? FontWeight.bold : FontWeight.w500,
                color: valueColor,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
