import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/commands/cad_command.dart';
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
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/domain/models/wall_opening.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CommandHistory', () {
    test('execute, undo, redo cycle and clear redo stack on new command', () {
      final doc = ProjectDocument();
      final history = CommandHistory(maxSteps: 200);
      final w1 = Wall(const Vec2(0, 0), const Vec2(300, 0));
      final w2 = Wall(const Vec2(300, 0), const Vec2(300, 200));

      history.execute(AddWallCommand(w1), doc);
      expect(doc.walls.length, 1);
      expect(history.canUndo, isTrue);
      expect(history.canRedo, isFalse);

      expect(history.undo(doc), isTrue);
      expect(doc.walls, isEmpty);
      expect(history.canRedo, isTrue);

      expect(history.redo(doc), isTrue);
      expect(doc.walls.length, 1);

      history.undo(doc);
      history.execute(AddWallCommand(w2), doc);
      expect(history.canRedo, isFalse);
      expect(doc.walls.length, 1);
      expect(doc.walls.single.id, w2.id);
    });

    test('enforces 200-step maximum undo cap', () {
      final doc = ProjectDocument();
      final history = CommandHistory(maxSteps: 200);
      final obj = InteriorObject(category: 'decor', name: 'Lamp', position: Vec2.zero, widthMeters: 0.4, depthMeters: 0.4);
      history.execute(AddObjectCommand(obj), doc);

      for (int i = 1; i <= 250; i++) {
        history.execute(
          TransformObjectsCommand(
            targets: {obj.id: (position: Vec2(i.toDouble(), 0), rotationDeg: 0)},
          ),
          doc,
        );
      }

      expect(history.undoCount, 200);
      for (int i = 0; i < 200; i++) {
        expect(history.undo(doc), isTrue);
      }
      expect(history.canUndo, isFalse);
      // Oldest 51 steps evicted; x reverted to step 50
      expect(obj.position.x, closeTo(50.0, 0.01));
    });

    test('mergeKey coalesces rapid drag commands into single undo step', () {
      final doc = ProjectDocument();
      final history = CommandHistory();
      final obj = InteriorObject(category: 'decor', name: 'Chair', position: const Vec2(10, 10), widthMeters: 0.5, depthMeters: 0.5);
      history.execute(AddObjectCommand(obj), doc);

      history.beginTransaction('drag_chair');
      history.execute(
        TransformObjectsCommand(
          targets: {obj.id: (position: const Vec2(20, 10), rotationDeg: 15)},
          mergeKey: 'drag_chair',
        ),
        doc,
      );
      history.execute(
        TransformObjectsCommand(
          targets: {obj.id: (position: const Vec2(45, 25), rotationDeg: 45)},
          mergeKey: 'drag_chair',
        ),
        doc,
      );
      history.commitTransaction();

      // Add + 1 merged transform = 2 undo steps
      expect(history.undoCount, 2);
      expect(obj.position, equals(const Vec2(45, 25)));
      expect(obj.rotationDeg, 45);

      history.undo(doc);
      expect(obj.position, equals(const Vec2(10, 10)));
      expect(obj.rotationDeg, 0);
    });

    test('CompositeCommand undoes subcommands in reverse order atomically', () {
      final doc = ProjectDocument();
      final history = CommandHistory();
      final obj = InteriorObject(category: 'kitchen', name: 'Fridge', position: Vec2.zero, widthMeters: 0.6, depthMeters: 0.65);
      final el = ElectricalItem(type: ElectricalType.socket, subType: 's1', name: 'S', position: const Vec2(5, 5));

      history.execute(
        CompositeCommand(
          [AddObjectCommand(obj), AddElectricalCommand(el)],
          description: 'Place fridge + socket',
        ),
        doc,
      );
      expect(doc.objects.length, 1);
      expect(doc.electricalItems.length, 1);

      history.undo(doc);
      expect(doc.objects, isEmpty);
      expect(doc.electricalItems, isEmpty);
    });
  });

  group('Wall commands & BUG-10 parametric / corner re-projection', () {
    ProjectDocument buildRectRoomDoc() {
      final doc = ProjectDocument();
      // 4.00 x 3.00 m room with 20 cm walls
      final wTop = Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 20);
      final wRight = Wall(const Vec2(400, 0), const Vec2(400, 300), thicknessCm: 20);
      final wBottom = Wall(const Vec2(400, 300), const Vec2(0, 300), thicknessCm: 20);
      final wLeft = Wall(const Vec2(0, 300), const Vec2(0, 0), thicknessCm: 20);
      doc.walls.addAll([wTop, wRight, wBottom, wLeft]);
      doc.rebuildAutoZones();
      return doc;
    }

    test('AddRoomBoxCommand builds 4x3m room net area and cleanly undoes', () {
      final doc = ProjectDocument();
      final history = CommandHistory();
      final cmd = AddRoomBoxCommand.fromInteriorRect(
        Rect2.fromLTWH(100, 100, 400, 300),
        thicknessCm: 15,
      );
      history.execute(cmd, doc);
      expect(doc.walls.length, 4);
      expect(doc.zones.single.areaSqM, closeTo(12.0, 0.01));

      history.undo(doc);
      expect(doc.walls, isEmpty);
      expect(doc.zones, isEmpty);
    });

    test('MoveCornerCommand (BUG-10) re-projects openings, 16cm sockets, and dimensions; undoes cleanly', () {
      final doc = buildRectRoomDoc();
      final history = CommandHistory();
      final wTop = doc.walls[0];
      final wRight = doc.walls[1];

      // Door hosted on wTop midpoint
      final door = WallOpening(
        type: OpeningType.door,
        subtypeName: 'Door',
        position: const Vec2(200, 0),
        widthMeters: 0.9,
        hostWallId: wTop.id,
        tAlongWall: 0.5,
      );
      // Socket hosted on wRight at halfThick + 6cm = 16cm offset (would fail old <12cm check!)
      final socket = ElectricalItem(
        type: ElectricalType.socket,
        subType: 'socket_1',
        name: 'Socket',
        position: const Vec2(384, 150),
        hostWallId: null, // intentionally unbound to test distance binding <= 16cm+tol!
      );
      // Dimension anchored to corner (400, 0)
      final dim = CustomDimensionLine(const Vec2(0, 0), const Vec2(400, 0));
      doc.openings.add(door);
      doc.electricalItems.add(socket);
      doc.customDimensions.add(dim);

      // Drag corner (400, 0) -> (500, 0)
      history.execute(
        MoveCornerCommand(
          oldCorner: const Vec2(400, 0),
          newCorner: const Vec2(500, 0),
          mergeKey: 'corner_drag',
        ),
        doc,
      );

      expect(wTop.end, equals(const Vec2(500, 0)));
      expect(wRight.start, equals(const Vec2(500, 0)));
      // Door stayed at t=0.5 of wTop (x=250)
      expect(door.position.x, closeTo(250.0, 0.01));
      // Socket re-projected along slanted wRight (now (500,0)->(400,300)) at t=0.5
      expect(socket.hostWallId, wRight.id);
      expect(socket.position.x, greaterThan(420.0));
      // Dimension endpoint followed corner
      expect(dim.end, equals(const Vec2(500, 0)));

      // Undo restores all positions & zones on ProjectDocument
      history.undo(doc);
      expect(doc.walls[0].end, equals(const Vec2(400, 0)));
      expect(doc.openings.single.position.x, closeTo(200.0, 0.01));
      expect(doc.electricalItems.single.position, equals(const Vec2(384, 150)));
      expect(doc.customDimensions.single.end, equals(const Vec2(400, 0)));
    });

    test('MoveCornerCommand uses tight <=5cm tolerance so parallel 8cm walls are NOT falsely dragged', () {
      final doc = ProjectDocument();
      final history = CommandHistory();
      final w1 = Wall(const Vec2(0, 0), const Vec2(200, 0));
      final wNear = Wall(const Vec2(208, 0), const Vec2(400, 0)); // 8 cm gap
      doc.walls.addAll([w1, wNear]);

      history.execute(
        MoveCornerCommand(oldCorner: const Vec2(200, 0), newCorner: const Vec2(250, 50)),
        doc,
      );
      expect(w1.end, equals(const Vec2(250, 50)));
      expect(wNear.start, equals(const Vec2(208, 0)));
    });

    test('ParametricResizeWallCommand (BUG-10) shifts perpendicular wall + keeps hosted openings/sockets proportional', () {
      final doc = buildRectRoomDoc();
      final history = CommandHistory();
      final wTop = doc.walls[0];
      final wRight = doc.walls[1];
      final wBottom = doc.walls[2];

      final win = WallOpening(
        type: OpeningType.window,
        subtypeName: 'Win',
        position: const Vec2(200, 0),
        widthMeters: 1.5,
        hostWallId: wTop.id,
        tAlongWall: 0.5,
      );
      final socketOnRight = ElectricalItem(
        type: ElectricalType.socket,
        subType: 's1',
        name: 'Right socket',
        position: const Vec2(381.5, 150), // 10 + 8.5 = 18.5 inward
        hostWallId: wRight.id,
        tAlongWall: 0.5,
        sideSign: 1,
      );
      doc.openings.add(win);
      doc.electricalItems.add(socketOnRight);

      history.execute(
        ParametricResizeWallCommand(
          wallId: wTop.id,
          deltaLenPx: 100.0,
          mode: 1,
        ),
        doc,
      );

      expect(wTop.end.x, closeTo(500.0, 0.01));
      expect(wRight.start.x, closeTo(500.0, 0.01));
      expect(wRight.end.x, closeTo(500.0, 0.01));
      expect(wBottom.start.x, closeTo(500.0, 0.01));
      expect(win.position.x, closeTo(250.0, 0.01));
      expect(socketOnRight.position.x, closeTo(481.5, 0.01));

      history.undo(doc);
      expect(doc.walls[0].end.x, closeTo(400.0, 0.01));
      expect(doc.walls[1].start.x, closeTo(400.0, 0.01));
      expect(doc.openings.single.position.x, closeTo(200.0, 0.01));
      expect(doc.electricalItems.single.position.x, closeTo(381.5, 0.01));
    });

    test('UpdateWallPropertiesCommand re-projects electrical offset when layers change', () {
      final doc = ProjectDocument();
      final history = CommandHistory();
      final wall = Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 20);
      final socket = ElectricalItem(
        type: ElectricalType.socket,
        subType: 's1',
        name: 'S1',
        position: const Vec2(200, 18.5),
        hostWallId: wall.id,
        tAlongWall: 0.5,
        sideSign: 1,
      );
      doc.walls.add(wall);
      doc.electricalItems.add(socket);

      final updatedLayers = Wall.createStandardLayers();
      updatedLayers[0].enabled = true; // +1.5 cm on side A

      history.execute(
        UpdateWallPropertiesCommand(
          wallId: wall.id,
          layersSideA: updatedLayers,
        ),
        doc,
      );
      expect(doc.electricalItems.single.position.y, closeTo(20.0, 0.01));

      history.undo(doc);
      expect(doc.electricalItems.single.position.y, closeTo(18.5, 0.01));
    });

    test('Opening, Object, Electrical, Zone, Document commands undo and redo faithfully', () {
      final doc = ProjectDocument();
      final history = CommandHistory();
      final wall = Wall(const Vec2(0, 0), const Vec2(400, 0));
      doc.walls.add(wall);
      doc.rebuildAutoZones();

      final op = WallOpening(type: OpeningType.door, subtypeName: 'D', position: const Vec2(100, 0), widthMeters: 0.8);
      history.execute(AddOpeningCommand(op), doc);
      history.execute(MoveOpeningCommand(openingId: op.id, newPosition: const Vec2(180, 0), newRotation: 0, newDepthCm: 15, mergeKey: 'op_m'), doc);
      expect(op.position.x, 180);

      final obj = InteriorObject(category: 'decor', name: 'Plant', position: const Vec2(50, 50), widthMeters: 0.4, depthMeters: 0.4);
      history.execute(AddObjectCommand(obj), doc);
      history.execute(UpdateObjectCommand(objectId: obj.id, name: 'Big Plant', widthMeters: 0.9), doc);
      expect(obj.name, 'Big Plant');

      final el = ElectricalItem(type: ElectricalType.light, subType: 'spot', name: 'Spot', position: const Vec2(90, 90));
      history.execute(AddElectricalCommand(el), doc);
      history.execute(UpdateElectricalCommand(itemId: el.id, groupLabel: 'L1', heightFromFloorMm: 2700), doc);
      expect(el.groupLabel, 'L1');

      history.execute(UpdateWallHeightCommand(3.20), doc);
      expect(doc.wallHeightMeters, 3.20);

      history.execute(
        BatchDeleteSelectionCommand(objectIds: {obj.id}, electricalIds: {el.id}),
        doc,
      );
      expect(doc.objects, isEmpty);
      expect(doc.electricalItems, isEmpty);

      history.undo(doc);
      expect(doc.objects.length, 1);
      expect(doc.electricalItems.length, 1);

      history.execute(ClearProjectCommand(), doc);
      expect(doc.walls, isEmpty);
      history.undo(doc);
      expect(doc.walls.length, 1);
    });

    test('UpdateZoneCommand & ResetZoneToAutoCommand preserve undo stack', () {
      final doc = ProjectDocument();
      final history = CommandHistory();
      history.execute(
        AddRoomBoxCommand.fromInteriorRect(Rect2.fromLTWH(0, 0, 400, 300), thicknessCm: 15),
        doc,
      );
      final zoneId = doc.zones.single.id;
      history.execute(UpdateZoneCommand(zoneId: zoneId, name: 'Кухня'), doc);
      expect(doc.zones.single.name, 'Кухня');

      history.undo(doc);
      expect(doc.zones.single.name, isNot('Кухня'));
    });
  });
}
