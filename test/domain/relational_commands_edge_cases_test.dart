import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/commands/command_history.dart';
import 'package:floor_plan/domain/commands/document_commands.dart';
import 'package:floor_plan/domain/commands/electrical_commands.dart';
import 'package:floor_plan/domain/commands/object_commands.dart';
import 'package:floor_plan/domain/commands/opening_commands.dart';
import 'package:floor_plan/domain/commands/wall_commands.dart';
import 'package:floor_plan/domain/commands/zone_commands.dart';
import 'package:floor_plan/domain/models/dimension_line.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/electrical_item.dart';
import 'package:floor_plan/domain/models/interior_object.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/room_zone.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/domain/models/wall_opening.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Relational Commands Edge Cases', () {
    test('DeleteWallsCommand removes wall, rebuilds zones, and restores on undo', () {
      final doc = ProjectDocument();
      final history = CommandHistory();
      final box = AddRoomBoxCommand.fromInteriorRect(
        Rect2.fromLTWH(0, 0, 300, 300),
        thicknessCm: 15,
      );
      history.execute(box, doc);
      expect(doc.walls.length, 4);
      expect(doc.zones.length, 1);

      history.execute(DeleteWallsCommand({doc.walls.first.id}), doc);
      expect(doc.walls.length, 3);

      history.undo(doc);
      expect(doc.walls.length, 4);
      expect(doc.zones.length, 1);
    });

    test('ParametricResizeWallCommand mode=0 extends symmetrically on both ends', () {
      final doc = ProjectDocument();
      final history = CommandHistory();
      final w = Wall(const Vec2(100, 100), const Vec2(300, 100), thicknessCm: 15);
      doc.walls.add(w);

      history.execute(
        ParametricResizeWallCommand(wallId: w.id, deltaLenPx: 100.0, mode: 0),
        doc,
      );
      expect(doc.walls.single.start.x, closeTo(50.0, 0.01));
      expect(doc.walls.single.end.x, closeTo(350.0, 0.01));

      history.undo(doc);
      expect(doc.walls.single.start.x, closeTo(100.0, 0.01));
      expect(doc.walls.single.end.x, closeTo(300.0, 0.01));
    });

    test('ParametricResizeWallCommand mode=-1 shifts start endpoint and perpendicular left wall', () {
      final doc = ProjectDocument();
      final history = CommandHistory();
      final top = Wall(const Vec2(100, 100), const Vec2(400, 100), thicknessCm: 20);
      final left = Wall(const Vec2(100, 100), const Vec2(100, 300), thicknessCm: 20);
      doc.walls.addAll([top, left]);

      history.execute(
        ParametricResizeWallCommand(wallId: top.id, deltaLenPx: 50.0, mode: -1),
        doc,
      );
      expect(doc.wallById(top.id)!.start.x, closeTo(50.0, 0.01));
      expect(doc.wallById(left.id)!.start.x, closeTo(50.0, 0.01));
      expect(doc.wallById(left.id)!.end.x, closeTo(50.0, 0.01));
    });

    test('MoveCornerCommand coalesces continuous gesture updates via mergeKey', () {
      final doc = ProjectDocument();
      final history = CommandHistory();
      final w1 = Wall(const Vec2(0, 0), const Vec2(300, 0));
      final w2 = Wall(const Vec2(300, 0), const Vec2(300, 200));
      doc.walls.addAll([w1, w2]);

      history.beginTransaction('corner_move');
      history.execute(
        MoveCornerCommand(
          oldCorner: const Vec2(300, 0),
          newCorner: const Vec2(320, 10),
          mergeKey: 'corner_move',
        ),
        doc,
      );
      history.execute(
        MoveCornerCommand(
          oldCorner: const Vec2(320, 10),
          newCorner: const Vec2(360, 40),
          mergeKey: 'corner_move',
        ),
        doc,
      );
      history.commitTransaction();

      expect(history.undoCount, 1);
      expect(doc.walls[0].end, equals(const Vec2(360, 40)));
      history.undo(doc);
      expect(doc.walls[0].end, equals(const Vec2(300, 0)));
    });

    test('UpdateOpeningCommand updates width, height, sill, status and undoes cleanly', () {
      final doc = ProjectDocument();
      final history = CommandHistory();
      final op = WallOpening(
        type: OpeningType.window,
        subtypeName: 'Window',
        position: const Vec2(150, 0),
        widthMeters: 1.2,
        heightMeters: 1.4,
        sillHeightMeters: 0.9,
      );
      history.execute(AddOpeningCommand(op), doc);
      history.execute(
        UpdateOpeningCommand(
          openingId: op.id,
          widthMeters: 1.8,
          sillHeightMeters: 0.5,
          status: RenovationStatus.newBuild,
        ),
        doc,
      );
      expect(doc.openings.single.widthMeters, 1.8);
      expect(doc.openings.single.sillHeightMeters, 0.5);
      expect(doc.openings.single.status, RenovationStatus.newBuild);

      history.undo(doc);
      expect(doc.openings.single.widthMeters, 1.2);
      expect(doc.openings.single.status, RenovationStatus.existing);
    });

    test('MoveElectricalCommand coalesces drag via mergeKey and preserves host binding', () {
      final doc = ProjectDocument();
      final history = CommandHistory();
      final el = ElectricalItem(
        type: ElectricalType.socket,
        subType: 's1',
        name: 'Socket',
        position: const Vec2(50, 18.5),
      );
      history.execute(AddElectricalCommand(el), doc);

      history.beginTransaction('move_el');
      history.execute(
        MoveElectricalCommand(
          itemId: el.id,
          newPosition: const Vec2(100, 18.5),
          newRotationDeg: 0,
          newHostWallId: 'w1',
          newTAlongWall: 0.25,
          mergeKey: 'move_el',
        ),
        doc,
      );
      history.execute(
        MoveElectricalCommand(
          itemId: el.id,
          newPosition: const Vec2(200, 18.5),
          newRotationDeg: 0,
          newHostWallId: 'w1',
          newTAlongWall: 0.50,
          mergeKey: 'move_el',
        ),
        doc,
      );
      history.commitTransaction();

      expect(history.undoCount, 2);
      expect(doc.electricalItems.single.tAlongWall, 0.50);
      history.undo(doc);
      expect(doc.electricalItems.single.position, equals(const Vec2(50, 18.5)));
    });

    test('UpdateObjectCommand supports mergeKey and model3dPath updates with undo', () {
      final doc = ProjectDocument();
      final history = CommandHistory();
      final obj = InteriorObject(
        category: 'living_room',
        name: 'Sofa',
        position: const Vec2(100, 100),
        widthMeters: 2.0,
        depthMeters: 0.9,
      );
      history.execute(AddObjectCommand(obj), doc);
      history.execute(
        UpdateObjectCommand(
          objectId: obj.id,
          widthMeters: 2.4,
          model3dPath: 'assets/models/sofa.obj',
          updateModel3dPath: true,
        ),
        doc,
      );
      expect(doc.objects.single.widthMeters, 2.4);
      expect(doc.objects.single.model3dPath, 'assets/models/sofa.obj');

      history.undo(doc);
      expect(doc.objects.single.widthMeters, 2.0);
      expect(doc.objects.single.model3dPath, isNull);
    });

    test('LoadTemplateCommand replaces state cleanly and restores original on undo', () {
      final doc = ProjectDocument(wallHeightMeters: 2.7);
      final history = CommandHistory();
      doc.walls.add(Wall(Vec2.zero, const Vec2(200, 0)));

      final template = ProjectDocument(wallHeightMeters: 3.0);
      template.walls.addAll([
        Wall(Vec2.zero, const Vec2(400, 0)),
        Wall(const Vec2(400, 0), const Vec2(400, 300)),
        Wall(const Vec2(400, 300), const Vec2(0, 300)),
        Wall(const Vec2(0, 300), Vec2.zero),
      ]);

      history.execute(LoadTemplateCommand(template), doc);
      expect(doc.walls.length, 4);
      expect(doc.wallHeightMeters, 3.0);
      expect(doc.zones.length, 1);

      history.undo(doc);
      expect(doc.walls.length, 1);
      expect(doc.wallHeightMeters, 2.7);
    });

    test('AddDimensionCommand adds and undoes custom dimension line', () {
      final doc = ProjectDocument();
      final history = CommandHistory();
      final dim = CustomDimensionLine(Vec2.zero, const Vec2(300, 0));
      history.execute(AddDimensionCommand(dim), doc);
      expect(doc.customDimensions.length, 1);
      expect(dim.lengthInMeters, closeTo(3.0, 1e-6));

      history.undo(doc);
      expect(doc.customDimensions, isEmpty);
    });

    test('ResetZoneToAutoCommand clears manual adjustment flag and rebuilds zones', () {
      final doc = ProjectDocument();
      final history = CommandHistory();
      history.execute(
        AddRoomBoxCommand.fromInteriorRect(Rect2.fromLTWH(0, 0, 400, 300), thicknessCm: 15),
        doc,
      );
      final zId = doc.zones.single.id;
      history.execute(
        UpdateZoneCommand(zoneId: zId, name: 'Custom', isManuallyAdjusted: true),
        doc,
      );
      expect(doc.zones.single.isManuallyAdjusted, isTrue);

      history.execute(ResetZoneToAutoCommand(zId), doc);
      expect(doc.zones.single.isManuallyAdjusted, isFalse);

      history.undo(doc);
      expect(doc.zones.single.isManuallyAdjusted, isTrue);
      expect(doc.zones.single.name, 'Custom');
    });

    test('RoomZone effectiveFloorPolygon falls back to polygon when netFloorPolygon is empty', () {
      final z = RoomZone(
        id: 'z',
        name: 'Test',
        polygon: const [Vec2(0, 0), Vec2(200, 0), Vec2(200, 200), Vec2(0, 200)],
        colorArgb: 0xFF93C5FD,
      );
      expect(z.effectiveFloorPolygon, equals(z.polygon));
      expect(z.areaSqM, closeTo(4.0, 0.01));
    });

    test('ProjectDocument.rebuildAutoZones preserves manually adjusted zone holes, netFloorPolygon, and metadata untouched', () {
      final doc = ProjectDocument();
      final manualHole = [
        const Vec2(120, 120),
        const Vec2(160, 120),
        const Vec2(160, 160),
        const Vec2(120, 160),
      ];
      final customNetPoly = [
        const Vec2(15, 15),
        const Vec2(385, 15),
        const Vec2(385, 285),
        const Vec2(15, 285),
      ];
      final manualZone = RoomZone(
        id: 'man_1',
        name: 'Ручная зона',
        boundaryWallIds: ['w_custom'],
        polygon: const [
          Vec2(0, 0),
          Vec2(400, 0),
          Vec2(400, 300),
          Vec2(0, 300),
        ],
        netFloorPolygon: customNetPoly,
        holes: [manualHole],
        colorArgb: 0xFF86EFAC,
        textureId: 'tile_oak',
        isManuallyAdjusted: true,
      );
      doc.zones.add(manualZone);
      doc.walls.addAll([
        Wall(const Vec2(0, 0), const Vec2(400, 0)),
        Wall(const Vec2(400, 0), const Vec2(400, 300)),
        Wall(const Vec2(400, 300), const Vec2(0, 300)),
        Wall(const Vec2(0, 300), const Vec2(0, 0)),
      ]);

      doc.rebuildAutoZones();

      expect(doc.zones.length, 1);
      final preserved = doc.zones.single;
      expect(preserved.id, 'man_1');
      expect(preserved.isManuallyAdjusted, isTrue);
      expect(preserved.name, 'Ручная зона');
      expect(preserved.textureId, 'tile_oak');
      expect(preserved.boundaryWallIds, equals(['w_custom']));
      expect(preserved.netFloorPolygon, equals(customNetPoly));
      expect(preserved.holes.length, 1);
      expect(preserved.holes.single, equals(manualHole));
    });

    test('MoveCornerCommand.tryMerge preserves original tAlongWall=0.25 across transient shrink 400->80->400', () {
      final doc = ProjectDocument();
      final history = CommandHistory();
      final wall = Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 20);
      final door = WallOpening(
        type: OpeningType.door,
        subtypeName: 'Door',
        position: const Vec2(100, 0),
        widthMeters: 1.0,
        hostWallId: wall.id,
        tAlongWall: 0.25,
      );
      final socket = ElectricalItem(
        type: ElectricalType.socket,
        subType: 's1',
        name: 'Socket',
        position: const Vec2(100, 18.5),
        hostWallId: wall.id,
        tAlongWall: 0.25,
        sideSign: 1,
      );
      doc.walls.add(wall);
      doc.openings.add(door);
      doc.electricalItems.add(socket);

      history.beginTransaction('drag');
      history.execute(
        MoveCornerCommand(
          oldCorner: const Vec2(400, 0),
          newCorner: const Vec2(80, 0),
          mergeKey: 'drag',
        ),
        doc,
      );
      // Mid-drag wall shrunk to 80 cm -> door transiently clamped to 0.5
      expect(doc.openings.single.tAlongWall, closeTo(0.5, 1e-4));

      history.execute(
        MoveCornerCommand(
          oldCorner: const Vec2(80, 0),
          newCorner: const Vec2(400, 0),
          mergeKey: 'drag',
        ),
        doc,
      );
      history.commitTransaction();

      expect(history.undoCount, 1);
      expect(doc.walls.single.end, equals(const Vec2(400, 0)));
      expect(doc.openings.single.tAlongWall, closeTo(0.25, 1e-4));
      expect(doc.openings.single.position.x, closeTo(100.0, 0.01));
      expect(doc.electricalItems.single.tAlongWall, closeTo(0.25, 1e-4));
      expect(doc.electricalItems.single.position.x, closeTo(100.0, 0.01));

      history.undo(doc);
      expect(doc.openings.single.tAlongWall, closeTo(0.25, 1e-4));
      expect(doc.openings.single.position.x, closeTo(100.0, 0.01));
    });

    test('ParametricResizeWallCommand re-projects mid-wall CustomDimensionLine anchors via hostWallId + startT/endT', () {
      final doc = ProjectDocument();
      final history = CommandHistory();
      final wall = Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 20);
      final dim = CustomDimensionLine(
        const Vec2(100, 0),
        const Vec2(300, 0),
        hostWallId: wall.id,
        startT: 0.25,
        endT: 0.75,
      );
      doc.walls.add(wall);
      doc.customDimensions.add(dim);

      history.execute(
        ParametricResizeWallCommand(
          wallId: wall.id,
          deltaLenPx: 200.0,
          mode: 1,
        ),
        doc,
      );
      expect(wall.end.x, closeTo(600.0, 0.01));
      expect(dim.start.x, closeTo(150.0, 0.01));
      expect(dim.end.x, closeTo(450.0, 0.01));

      history.undo(doc);
      expect(doc.walls.single.end.x, closeTo(400.0, 0.01));
      expect(doc.customDimensions.single.start.x, closeTo(100.0, 0.01));
      expect(doc.customDimensions.single.end.x, closeTo(300.0, 0.01));
    });
  });
}
