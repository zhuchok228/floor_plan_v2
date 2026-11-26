import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/models/dimension_line.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/electrical_item.dart';
import 'package:floor_plan/domain/models/interior_object.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/room_zone.dart';
import 'package:floor_plan/domain/models/snap_settings.dart';
import 'package:floor_plan/domain/models/tile_layout_config.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/domain/models/wall_layer.dart';
import 'package:floor_plan/domain/models/wall_opening.dart';
import 'package:floor_plan/domain/presets/furniture_presets.dart';
import 'package:floor_plan/domain/presets/wall_presets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Domain models & presets', () {
    test('models assign unique UUIDs by default', () {
      final w1 = Wall(const Vec2(0, 0), const Vec2(100, 0));
      final w2 = Wall(const Vec2(0, 0), const Vec2(100, 0));
      final o1 = WallOpening(type: OpeningType.door, subtypeName: 'Door', position: const Vec2(50, 0), widthMeters: 0.8);
      final o2 = WallOpening(type: OpeningType.door, subtypeName: 'Door', position: const Vec2(50, 0), widthMeters: 0.8);
      final e1 = ElectricalItem(type: ElectricalType.socket, subType: 'socket_1', name: 'S1', position: const Vec2(20, 20));
      final e2 = ElectricalItem(type: ElectricalType.socket, subType: 'socket_1', name: 'S2', position: const Vec2(20, 20));
      final obj1 = InteriorObject(category: 'living_room', name: 'Sofa', position: const Vec2(10, 10), widthMeters: 2.0, depthMeters: 0.9);
      final obj2 = InteriorObject(category: 'living_room', name: 'Sofa', position: const Vec2(10, 10), widthMeters: 2.0, depthMeters: 0.9);
      final dim1 = CustomDimensionLine(const Vec2(0, 0), const Vec2(100, 0));
      final dim2 = CustomDimensionLine(const Vec2(0, 0), const Vec2(100, 0));

      expect(w1.id, isNotEmpty);
      expect(w1.id, isNot(equals(w2.id)));
      expect(o1.id, isNot(equals(o2.id)));
      expect(e1.id, isNot(equals(e2.id)));
      expect(obj1.id, isNot(equals(obj2.id)));
      expect(dim1.id, isNot(equals(dim2.id)));
    });

    test('Wall effective thickness sums core plus enabled layers on both sides', () {
      final layersA = Wall.createStandardLayers();
      layersA[0].enabled = true; // plaster 1.5 cm = 15mm
      final layersB = Wall.createStandardLayers();
      layersB[0].enabled = false;
      layersB[4].enabled = true; // drywall 1.25 cm = 12.5mm

      final w = Wall(
        const Vec2(0, 0),
        const Vec2(300, 0),
        thicknessCm: 15.0,
        layersSideA: layersA,
        layersSideB: layersB,
        status: RenovationStatus.newBuild,
        bulgeFactor: 0.25,
      );

      expect(w.layersThicknessSideACm, closeTo(1.5, 0.001));
      expect(w.layersThicknessSideBCm, closeTo(1.25, 0.001));
      expect(w.totalEffectiveThicknessCm, closeTo(17.75, 0.001));
      expect(w.lengthInMeters, closeTo(3.0, 0.001));

      final restored = Wall.fromJson(w.toJson());
      expect(restored.id, w.id);
      expect(restored.status, RenovationStatus.newBuild);
      expect(restored.bulgeFactor, closeTo(0.25, 0.001));
      expect(restored.layersThicknessSideACm, closeTo(1.5, 0.001));
      expect(restored.layersThicknessSideBCm, closeTo(1.25, 0.001));
    });

    test('WallLayer clone and JSON round-trip preserve colorArgb and mm units', () {
      final layer = WallLayer(
        id: 'plaster',
        name: 'Штукатурка',
        thicknessMm: 25.0,
        colorArgb: 0xFF94A3B8,
        enabled: true,
        materialCode: 'gypsum_plaster',
      );
      final clone = layer.clone();
      clone.thicknessMm = 30.0;
      expect(layer.thicknessMm, 25.0);

      final rt = WallLayer.fromJson(layer.toJson());
      expect(rt.id, 'plaster');
      expect(rt.thicknessMm, 25.0);
      expect(rt.colorArgb, 0xFF94A3B8);
      expect(rt.materialCode, 'gypsum_plaster');
      expect(rt.enabled, isTrue);
    });

    test('TileLayoutConfig JSON round-trip preserves jointColorArgb and layout pattern', () {
      final cfg = TileLayoutConfig(
        tileWidthMm: 600,
        tileHeightMm: 300,
        jointWidthMm: 2.5,
        pattern: TilePattern.herringbone,
        jointColorArgb: 0xFF334155,
        reservePercent: 15.0,
        showCutColors: false,
      );
      final rt = TileLayoutConfig.fromJson(cfg.toJson());
      expect(rt.tileWidthMm, 600);
      expect(rt.tileHeightMm, 300);
      expect(rt.pattern, TilePattern.herringbone);
      expect(rt.jointColorArgb, 0xFF334155);
      expect(rt.reservePercent, 15.0);
      expect(rt.showCutColors, isFalse);
    });

    test('WallOpening.reprojectFromWall updates position, rotation and depth when wall moves', () {
      final wall = Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 20);
      final door = WallOpening(
        type: OpeningType.door,
        subtypeName: 'Door',
        position: const Vec2(200, 0),
        widthMeters: 0.9,
        hostWallId: wall.id,
        tAlongWall: 0.5,
        status: RenovationStatus.demolish,
      );
      wall.start = const Vec2(0, 0);
      wall.end = const Vec2(0, 600);
      wall.thicknessCm = 25;

      door.reprojectFromWall(wall);
      expect(door.position.x, closeTo(0.0, 0.01));
      expect(door.position.y, closeTo(300.0, 0.01));
      expect(door.depthCm, closeTo(25.0, 0.01));
      expect(door.rotation.abs(), closeTo(1.570796, 0.01));
    });

    test('ElectricalItem.reprojectFromWall preserves wall face offset and handles JSON round-trip', () {
      final wall = Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 20);
      final socket = ElectricalItem(
        type: ElectricalType.socket,
        subType: 'socket_2',
        name: 'Double socket',
        position: const Vec2(100, 18.5),
        hostWallId: wall.id,
        tAlongWall: 0.25,
        sideSign: 1,
        circuitGroupId: 'grp_kitchen',
        linkedSwitchIds: ['sw_1'],
      );
      wall.end = const Vec2(800, 0);
      socket.reprojectFromWall(wall);
      expect(socket.position.x, closeTo(200.0, 0.01));
      expect(socket.position.y, closeTo(18.5, 0.01));

      final rt = ElectricalItem.fromJson(socket.toJson());
      expect(rt.id, socket.id);
      expect(rt.hostWallId, wall.id);
      expect(rt.tAlongWall, closeTo(0.25, 1e-4));
      expect(rt.sideSign, 1);
      expect(rt.circuitGroupId, 'grp_kitchen');
      expect(rt.linkedSwitchIds, ['sw_1']);
    });

    test('RoomZone netFloorPolygon & holes govern areaSqM and containsPoint', () {
      final zone = RoomZone(
        id: 'z1',
        name: 'Hall',
        polygon: const [Vec2(0, 0), Vec2(400, 0), Vec2(400, 400), Vec2(0, 400)],
        netFloorPolygon: const [Vec2(10, 10), Vec2(390, 10), Vec2(390, 390), Vec2(10, 390)],
        holes: const [
          [Vec2(150, 150), Vec2(250, 150), Vec2(250, 250), Vec2(150, 250)],
        ],
        colorArgb: 0xFF93C5FD,
      );
      expect(zone.grossAreaSqM, closeTo(16.0, 0.01));
      // 3.8 * 3.8 - 1.0 * 1.0 = 14.44 - 1.0 = 13.44
      expect(zone.areaSqM, closeTo(13.44, 0.01));
      expect(zone.containsPoint(const Vec2(50, 50)), isTrue);
      expect(zone.containsPoint(const Vec2(200, 200)), isFalse); // inside column hole
    });

    test('CadSnapSettings, LayerVisibilitySettings, and ProjectDocument clone cleanly', () {
      final doc = ProjectDocument(
        wallHeightMeters: 3.10,
        snapSettings: CadSnapSettings(gridStepCm: 20.0, snapToWallFaces: false),
        layerSettings: LayerVisibilitySettings(showElectricalLayer: false),
      );
      doc.walls.add(Wall(const Vec2(0, 0), const Vec2(300, 0)));
      final copy = doc.clone();
      copy.walls.first.end = const Vec2(500, 0);
      copy.snapSettings.gridStepCm = 5.0;

      expect(doc.walls.first.end.x, 300.0);
      expect(doc.snapSettings.gridStepCm, 20.0);
      expect(doc.wallHeightMeters, 3.10);
      expect(doc.schemaVersion, 6);
    });

    test('Presets contain valid non-empty CAD furniture and wall finish templates', () {
      expect(kBuiltInFurniturePresets, isNotEmpty);
      expect(kModelCategoryNamesRu.keys, containsAll(['living_room', 'kitchen', 'plumbing']));
      expect(kDefaultModelDimensions['kitchen'], isNotNull);
      expect(kWallFinishPresets.length, greaterThanOrEqualTo(4));
      expect(kWallThicknessPresetsCm, contains(15.0));
      expect(kGridStepsCm, containsAll([5.0, 10.0, 20.0]));
      expect(kZonePaletteArgb, isNotEmpty);
    });
  });
}
