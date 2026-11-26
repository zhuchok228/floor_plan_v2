import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/core/geometry/electrical_snap.dart';
import 'package:floor_plan/core/geometry/topology_ops.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/commands/topology_commands.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/electrical_item.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/domain/models/wall_opening.dart';

void main() {
  group('TopologyOps & Topology Commands (M5-5)', () {
    test('splitWall migrates openings and electrical items and supports undo/redo', () {
      final w = Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 15);
      final op1 = WallOpening(
        hostWallId: w.id,
        tAlongWall: 0.25,
        type: OpeningType.door,
        subtypeName: 'Дверь',
        position: const Vec2(100, 0),
        widthMeters: 0.8,
      );
      final el1 = ElectricalItem(
        hostWallId: w.id,
        tAlongWall: 0.75,
        sideSign: 1,
        name: 'Розетка',
        type: ElectricalType.socket,
        subType: 'socket_single',
        position: const Vec2(300, 9.5),
      );

      final doc = ProjectDocument(
        walls: [w],
        openings: [op1],
        electricalItems: [el1],
      );

      final res = TopologyOps.tryPlanWallSplit(
        wall: w.toGeo(),
        tapWorld: const Vec2(200, 0),
        openings: [op1.toGeo()],
        electrical: [el1.toGeo()],
      );
      expect(res.plan, isNotNull);
      expect(res.error, isNull);

      final cmd = SplitWallCommand(wallId: w.id, plan: res.plan!);
      cmd.execute(doc);

      expect(doc.walls.length, 2);
      expect((w.end - const Vec2(200, 0)).length, lessThan(1e-3));
      expect((doc.walls[1].start - const Vec2(200, 0)).length, lessThan(1e-3));
      expect((doc.walls[1].end - const Vec2(400, 0)).length, lessThan(1e-3));

      expect(op1.hostWallId, w.id);
      expect(op1.tAlongWall, closeTo(0.5, 1e-3));
      expect(el1.hostWallId, doc.walls[1].id);
      expect(el1.tAlongWall, closeTo(0.5, 1e-3));

      cmd.undo(doc);
      expect(doc.walls.length, 1);
      expect(doc.walls.first.end, const Vec2(400, 0));
      expect(doc.openings.first.hostWallId, w.id);
      expect(doc.openings.first.tAlongWall, closeTo(0.25, 1e-3));
      expect(doc.electricalItems.first.hostWallId, w.id);
      expect(doc.electricalItems.first.tAlongWall, closeTo(0.75, 1e-3));
    });

    test('splitWall rejects splitting directly through an opening', () {
      final w = Wall(const Vec2(0, 0), const Vec2(400, 0));
      final op = WallOpening(
        hostWallId: w.id,
        tAlongWall: 0.5,
        type: OpeningType.window,
        subtypeName: 'Окно',
        position: const Vec2(200, 0),
        widthMeters: 1.4,
      );

      final res = TopologyOps.tryPlanWallSplit(
        wall: w.toGeo(),
        tapWorld: const Vec2(205, 0),
        openings: [op.toGeo()],
        electrical: const [],
      );
      expect(res.plan, isNull);
      expect(res.error, isNotNull);
    });

    test('computeParallelOffset offsets straight and arc walls accurately', () {
      final straight = Wall(const Vec2(0, 0), const Vec2(300, 0));
      final offStraight = TopologyOps.computeParallelOffset(
        wall: straight.toGeo(),
        signedOffsetCm: 100.0,
      );
      expect(offStraight, isNotNull);
      expect(offStraight!.start.y, closeTo(100.0, 1e-3));
      expect(offStraight.end.y, closeTo(100.0, 1e-3));

      final arc = Wall(const Vec2(0, 0), const Vec2(400, 0), bulgeFactor: 0.25);
      final offArc = TopologyOps.computeParallelOffset(
        wall: arc.toGeo(),
        signedOffsetCm: 50.0,
      );
      expect(offArc, isNotNull);
      expect(offArc!.bulgeFactor, closeTo(0.25, 1e-3));
      expect((offArc.end - offArc.start).length, greaterThan(400.0));
    });

    test('computeExtendOrTrim trims overhanging tail and extends short wall to target', () {
      final targetWall = Wall(const Vec2(300, -100), const Vec2(300, 300));
      final overhang = Wall(const Vec2(0, 100), const Vec2(420, 100));

      final trimRes = TopologyOps.computeExtendOrTrim(
        target: overhang.toGeo(),
        tapWorld: const Vec2(380, 100),
        allWalls: [overhang.toGeo(), targetWall.toGeo()],
      );
      expect(trimRes, isNotNull);
      expect(trimRes!.isTrim, isTrue);
      expect(trimRes.newEnd.x, closeTo(300.0, 1e-3));

      final shortWall = Wall(const Vec2(0, 100), const Vec2(180, 100));
      final extRes = TopologyOps.computeExtendOrTrim(
        target: shortWall.toGeo(),
        tapWorld: const Vec2(170, 100),
        allWalls: [shortWall.toGeo(), targetWall.toGeo()],
      );
      expect(extRes, isNotNull);
      expect(extRes!.isTrim, isFalse);
      expect(extRes.newEnd.x, closeTo(300.0, 1e-3));
    });

    test('arc wall length exceeds chord length and tessellates smoothly', () {
      const a = Vec2(0, 0);
      const b = Vec2(200, 0);
      final arcLen = TopologyOps.arcLengthCm(a, b, 1.0);
      // bulge = 1.0 is a semicircle of radius 100 cm => pi * 100
      expect(arcLen, closeTo(math.pi * 100.0, 1.0));
      final pts = TopologyOps.tessellateArcPoints(a, b, 0.4);
      expect(pts.length, greaterThanOrEqualTo(9));
      expect(pts.first, a);
      expect(pts.last, b);
    });

    test('tryPlanWallSplit preserves ElectricalSnap.defaultFaceOffsetCm (16.0 cm on 15 cm wall)', () {
      final w = Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 15);
      final socket = ElectricalItem(
        hostWallId: w.id,
        tAlongWall: 0.85,
        sideSign: 1,
        name: 'Розетка',
        type: ElectricalType.socket,
        subType: 'socket_single',
        position: Vec2(
          340,
          7.5 + ElectricalSnap.defaultFaceOffsetCm,
        ),
      );
      final res = TopologyOps.tryPlanWallSplit(
        wall: w.toGeo(),
        tapWorld: const Vec2(150, 0),
        openings: const [],
        electrical: [socket.toGeo()],
      );
      expect(res.plan, isNotNull);
      expect(res.plan!.electricalMigrations.length, 1);
      final mig = res.plan!.electricalMigrations.single;
      expect(mig.toSecond, isTrue);
      expect(mig.newPos.y, closeTo(16.0, 0.1));
    });
  });
}
