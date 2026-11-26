import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/app/app_controller.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/electrical_item.dart';
import 'package:floor_plan/domain/models/interior_object.dart';
import 'package:floor_plan/domain/models/room_zone.dart';
import 'package:floor_plan/domain/models/tile_layout_config.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/domain/models/wall_opening.dart';
import 'package:floor_plan/engine/cad_2d/cad_2d_painter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('2D CAD steady-state pan/zoom paint stays well under 16ms/frame on 40+ walls + mosaic', () {
    final ctrl = AppController();
    final doc = ctrl.docStore.document;

    // Build 12 rooms (48 walls + openings + furniture + electrical + 2 mosaic zones)
    for (int r = 0; r < 12; r++) {
      final ox = (r % 4) * 420.0;
      final oy = (r ~/ 4) * 320.0;
      final wTop = Wall(Vec2(ox, oy), Vec2(ox + 400, oy), thicknessCm: 15);
      final wRight = Wall(Vec2(ox + 400, oy), Vec2(ox + 400, oy + 300), thicknessCm: 15);
      final wBottom = Wall(Vec2(ox + 400, oy + 300), Vec2(ox, oy + 300), thicknessCm: 15);
      final wLeft = Wall(Vec2(ox, oy + 300), Vec2(ox, oy), thicknessCm: 15);
      doc.walls.addAll([wTop, wRight, wBottom, wLeft]);

      doc.openings.addAll([
        WallOpening(
          type: OpeningType.door,
          subtypeName: 'Дверь',
          position: Vec2(ox + 120, oy),
          widthMeters: 0.90,
          heightMeters: 2.10,
          hostWallId: wTop.id,
          tAlongWall: 0.3,
        ),
        WallOpening(
          type: OpeningType.window,
          subtypeName: 'Окно',
          position: Vec2(ox + 260, oy + 300),
          widthMeters: 1.50,
          heightMeters: 1.40,
          hostWallId: wBottom.id,
          tAlongWall: 0.35,
        ),
      ]);

      doc.objects.add(
        InteriorObject(
          category: 'Мебель',
          name: 'Шкаф $r',
          position: Vec2(ox + 200, oy + 150),
          widthMeters: 1.6,
          depthMeters: 0.6,
        ),
      );
      doc.electricalItems.add(
        ElectricalItem(
          type: ElectricalType.socket,
          subType: 's1',
          name: 'R$r',
          position: Vec2(ox + 80, oy + 20),
          hostWallId: wTop.id,
          tAlongWall: 0.2,
        ),
      );

      final zone = RoomZone(
        name: 'Комната ${r + 1}',
        colorArgb: 0xFF34D399,
        polygon: [
          Vec2(ox + 7.5, oy + 7.5),
          Vec2(ox + 392.5, oy + 7.5),
          Vec2(ox + 392.5, oy + 292.5),
          Vec2(ox + 7.5, oy + 292.5),
        ],
      );
      if (r < 2) {
        zone.tileConfig = TileLayoutConfig(
          tileWidthMm: 50,
          tileHeightMm: 50,
          jointWidthMm: 1.5,
          tileMaterial: TileMaterialType.mosaic,
        );
      } else if (r < 5) {
        zone.tileConfig = TileLayoutConfig(
          tileWidthMm: 600,
          tileHeightMm: 600,
          jointWidthMm: 2.0,
        );
      }
      doc.zones.add(zone);
    }
    ctrl.docStore.mutateAndBump();

    final cache = Cad2DRenderCache();
    final painter = Cad2DPainter(
      documentStore: ctrl.docStore,
      viewportStore: ctrl.viewportStore,
      selectionStore: ctrl.selectionStore,
      uiChromeStore: ctrl.uiStore,
      assetListenable: ctrl.assetCatalog,
      resolveImage: (_) => null,
      assetEpochProvider: () => 0,
      renderCache: cache,
    );

    // Warm-up frame (records static Picture + derived cache)
    {
      final rec = ui.PictureRecorder();
      painter.paint(Canvas(rec), const Size(1280, 720));
      rec.endRecording().dispose();
    }

    const int frames = 60;
    final sw = Stopwatch()..start();
    for (int i = 0; i < frames; i++) {
      ctrl.viewportStore.pan2DBy(const Offset(4, 2));
      final rec = ui.PictureRecorder();
      painter.paint(Canvas(rec), const Size(1280, 720));
      rec.endRecording().dispose();
    }
    sw.stop();

    final avgMs = sw.elapsedMicroseconds / 1000.0 / frames;
    expect(cache.staticPictureRecordCount, 1);
    expect(cache.derivedCache.recomputeCount, 1);
    expect(avgMs, lessThan(16.0), reason: 'avg steady-state frame paint was ${avgMs.toStringAsFixed(2)} ms');

    cache.dispose();
    ctrl.dispose();
  });
}
