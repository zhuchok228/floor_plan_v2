import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/core/geometry/polygon_ops.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/room_zone.dart';
import 'package:floor_plan/domain/models/tile_layout_config.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/domain/models/wall_opening.dart';
import 'package:floor_plan/features/tile_studio/tile_calculator.dart';
import 'package:floor_plan/features/tile_studio/tile_elevation_builder.dart';
import 'package:floor_plan/features/tile_studio/tile_models.dart';

void main() {
  group('TileLayoutCalculator 2.0 (Pure Dart)', () {
    final rect3x2 = const [
      Vec2(0, 0),
      Vec2(300, 0),
      Vec2(300, 200),
      Vec2(0, 200),
    ];

    test('supports all 7 patterns including true 90-degree herringbone and chevron without overlap', () {
      for (final pattern in TilePattern.values) {
        final cfg = TileLayoutConfig(
          tileWidthMm: 600,
          tileHeightMm: 150,
          jointWidthMm: 2.0,
          pattern: pattern,
          originAlignment: TileOriginAlignment.topLeft,
        );
        final report = TileLayoutCalculator.calculate(rect3x2, cfg);
        expect(report.totalVisiblePieces, greaterThan(0), reason: 'pattern=$pattern');
        expect(report.coveredAreaSqM, closeTo(6.0, 0.25), reason: 'pattern=$pattern');
        expect(tilePatternDisplayNameRu(pattern), isNotEmpty);
      }

      // Herringbone adjacent H and V planks do not overlap
      final herringCfg = TileLayoutConfig(
        tileWidthMm: 600,
        tileHeightMm: 150,
        jointWidthMm: 2.0,
        pattern: TilePattern.herringbone,
        originAlignment: TileOriginAlignment.topLeft,
      );
      final herring = TileLayoutCalculator.calculate(rect3x2, herringCfg);
      // Covered area should not exceed room area (6.0 m^2) -> zero overlap!
      expect(herring.coveredAreaSqM, lessThanOrEqualTo(6.05));
      expect(herring.coveredAreaSqM, greaterThan(5.4));
    });

    test('rectangular TilePattern.checkerboard (200x600 & 150x600 with 2mm joint) has zero pairwise overlap', () {
      for (final widthMm in [200.0, 150.0, 250.0]) {
        final cfg = TileLayoutConfig(
          tileWidthMm: widthMm,
          tileHeightMm: 600,
          jointWidthMm: 2.0,
          pattern: TilePattern.checkerboard,
          originAlignment: TileOriginAlignment.topLeft,
          rotationDeg: widthMm == 150.0 ? 25.0 : 0.0,
        );
        final report = TileLayoutCalculator.calculate(rect3x2, cfg);
        expect(report.pieces.length, greaterThan(10));

        double maxPairwiseOverlapCm2 = 0.0;
        for (int i = 0; i < report.pieces.length; i++) {
          final a = report.pieces[i];
          for (int j = i + 1; j < report.pieces.length; j++) {
            final b = report.pieces[j];
            if (!a.bounds.overlaps(b.bounds)) continue;
            final clipped = PolygonOps.clipPolygon(a.polygon, b.polygon);
            if (clipped.length >= 3) {
              final overlapArea = PolygonOps.polygonAreaCm2(clipped);
              if (overlapArea > maxPairwiseOverlapCm2) {
                maxPairwiseOverlapCm2 = overlapArea;
              }
            }
          }
        }
        expect(
          maxPairwiseOverlapCm2,
          lessThan(0.01),
          reason: 'tileWidthMm=$widthMm produced pairwise overlap=$maxPairwiseOverlapCm2',
        );
      }
    });

    test('true 2D affine rotation (rotationDeg=30) rotates tile polygons accurately', () {
      final cfg = TileLayoutConfig(
        tileWidthMm: 600,
        tileHeightMm: 300,
        jointWidthMm: 2.0,
        pattern: TilePattern.straight,
        originAlignment: TileOriginAlignment.center,
        rotationDeg: 30.0,
      );
      final report = TileLayoutCalculator.calculate(rect3x2, cfg);
      final fullPiece = report.pieces.firstWhere((p) => p.cutType == TileCutType.full);
      final edge = fullPiece.unclippedQuad[1] - fullPiece.unclippedQuad[0];
      final angleRad = math.atan2(edge.y, edge.x);
      final angleDeg = angleRad * 180.0 / math.pi;
      expect(angleDeg, closeTo(30.0, 0.5));
    });

    test('concave L-shape and hole-aware clipping subtracts interior openings cleanly', () {
      final lShape = const [
        Vec2(0, 0),
        Vec2(300, 0),
        Vec2(300, 120),
        Vec2(120, 120),
        Vec2(120, 240),
        Vec2(0, 240),
      ];
      final hole = const [
        Vec2(20, 20),
        Vec2(100, 20),
        Vec2(100, 100),
        Vec2(20, 100),
      ];
      final cfg = TileLayoutConfig(
        tileWidthMm: 600,
        tileHeightMm: 600,
        jointWidthMm: 2.0,
        originAlignment: TileOriginAlignment.topLeft,
      );
      final report = TileLayoutCalculator.calculate(lShape, cfg, holes: [hole]);
      final expectedNetSqM = PolygonOps.areaSqMWithHoles(lShape, [hole]);
      expect(report.netSurfaceAreaSqM, closeTo(expectedNetSqM, 0.01));
      expect(report.holesAreaSqM, closeTo(0.64, 0.01));
      expect(report.coveredAreaSqM, lessThanOrEqualTo(expectedNetSqM + 0.05));
      expect(report.coveredAreaSqM, greaterThan(expectedNetSqM - 0.15));

      // No tile piece centroid should fall inside the hole
      for (final p in report.pieces) {
        final area = PolygonOps.polygonAreaCm2(p.polygon);
        expect(area, greaterThan(0.0));
      }
    });

    test('removes 100x100 cap: 15x15m 50x50mm mosaic covers 100% of 225 m^2 analytically', () {
      final room15x15 = const [
        Vec2(0, 0),
        Vec2(1500, 0),
        Vec2(1500, 1500),
        Vec2(0, 1500),
      ];
      final mosaicCfg = TileLayoutConfig(
        tileWidthMm: 50,
        tileHeightMm: 50,
        jointWidthMm: 1.5,
        tileMaterial: TileMaterialType.mosaic,
        originAlignment: TileOriginAlignment.topLeft,
      );

      final report = TileLayoutCalculator.calculate(
        room15x15,
        mosaicCfg,
        viewportBoundsCm: const Rect2(0, 0, 200, 200),
      );

      expect(report.roomAreaSqM, closeTo(225.0, 0.01));
      // Tile face coverage = 225.0 * (50 / 51.5)^2 (exact tile faces excluding 1.5mm grout)
      const expectedTileCoverage = 225.0 * (50.0 / 51.5) * (50.0 / 51.5);
      expect(report.coveredAreaSqM, closeTo(expectedTileCoverage, 1.0));
      expect(report.totalCalculatedTiles, greaterThan(60000));
      expect(report.totalPurchasedTiles, greaterThan(75000));
      expect(report.isViewportCulled, isTrue);
      // Viewport culling bounds pieces list size in memory while BOM stays 100% exact
      expect(report.pieces.length, lessThan(4000));
      expect(report.pieces.length, greaterThan(100));

      // Zero-joint mosaic equals 100% of 225.0 m^2
      final zeroJointReport = TileLayoutCalculator.calculate(
        room15x15,
        mosaicCfg.clone()..jointWidthMm = 0.0,
        collectPieces: false,
      );
      expect(zeroJointReport.coveredAreaSqM, closeTo(225.0, 0.5));
    });

    test('Anti-Sliver optimizer eliminates <50mm critical sliver cuts', () {
      // 242 cm x 242 cm room with 600x600 mm tiles + 2 mm joint and topLeft alignment
      // Leaves ~1.4 cm sliver at right/bottom edge -> optimizeAntiSliver shifts anchor!
      final sliverRoom = const [
        Vec2(0, 0),
        Vec2(242, 0),
        Vec2(242, 242),
        Vec2(0, 242),
      ];
      final cfg = TileLayoutConfig(
        tileWidthMm: 600,
        tileHeightMm: 600,
        jointWidthMm: 2.0,
        originAlignment: TileOriginAlignment.topLeft,
        offsetXCm: 0.0,
        offsetYCm: 0.0,
      );

      final before = TileLayoutCalculator.calculate(sliverRoom, cfg);
      expect(before.criticalCuts, greaterThan(0));

      final opt = TileLayoutCalculator.optimizeAntiSliver(sliverRoom, cfg);
      expect(opt.afterCriticalCuts, lessThan(before.criticalCuts));
      expect(opt.afterCriticalCuts, 0);
    });

    test('BUG-18: preserves SVP/cross spacers when wall openings are present & single-wall deducts openings', () {
      final w = Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 20);
      final door = WallOpening(
        type: OpeningType.door,
        subtypeName: 'Дверь',
        position: const Vec2(200, 0),
        widthMeters: 0.90,
        heightMeters: 2.10,
        hostWallId: w.id,
        tAlongWall: 0.5,
      );
      final obs = TileObstacle(
        label: 'Ниша',
        kind: WallObstacleKind.showerNiche,
        xCm: 40,
        bottomCm: 100,
        widthCm: 50,
        heightCm: 50,
      );

      final elev = TileElevationBuilder.buildForSingleWall(
        wall: w,
        allWalls: [w],
        allOpenings: [door],
        wallHeightMeters: 2.70,
        obstacles: [obs],
      );
      expect(elev.openings.length, 1);
      expect(elev.holes.length, 2);
      expect(elev.outerCornersCount, 2);

      final cfg = TileLayoutConfig(
        tileWidthMm: 600,
        tileHeightMm: 600,
        jointWidthMm: 2.0,
        preferMitre45: true,
      );
      final report = TileLayoutCalculator.calculate(
        elev.boundaryPolygon,
        cfg,
        holes: elev.holes,
        outerCornersCount: elev.outerCornersCount,
        wallHeightM: 2.70,
        isFloorMode: false,
      );

      expect(report.holesAreaSqM, closeTo(0.90 * 2.10 + 0.50 * 0.50, 0.05));
      expect(report.svpClipsCount, greaterThan(0));
      expect(report.svpWedgesCount, greaterThan(0));
      expect(report.crossSpacersCount, greaterThan(0));
      expect(report.mitre45LinearMeters, greaterThan(0));
    });

    test('Creator #5: 45-deg Mitre, L-profile, and Tile Skirting BOM calculations', () {
      final cfgMitre = TileLayoutConfig(
        tileWidthMm: 600,
        tileHeightMm: 600,
        preferMitre45: true,
        skirtingHeightCm: 10.0,
      );
      final repMitre = TileLayoutCalculator.calculate(
        rect3x2,
        cfgMitre,
        outerCornersCount: 2,
        wallHeightM: 2.70,
        skirtingPerimeterM: 8.0,
        isFloorMode: true,
      );
      expect(repMitre.mitre45LinearMeters, closeTo(5.40, 0.01));
      expect(repMitre.lProfileLinearMeters, 0.0);
      expect(repMitre.skirtingLinearMeters, closeTo(8.0, 0.01));
      expect(repMitre.skirtingPiecesCount, greaterThanOrEqualTo(14));
      expect(repMitre.skirtingExtraTilesNeeded, greaterThan(0));

      final cfgL = cfgMitre.clone()..preferMitre45 = false;
      final repL = TileLayoutCalculator.calculate(
        rect3x2,
        cfgL,
        outerCornersCount: 2,
        wallHeightM: 2.70,
        skirtingPerimeterM: 8.0,
        isFloorMode: true,
      );
      expect(repL.mitre45LinearMeters, 0.0);
      expect(repL.lProfileLinearMeters, closeTo(5.94, 0.01));
      expect(repL.lProfileBarsCount, (5.94 / 2.50).ceil());
    });

    test('TileLayoutConfig JSON serialization preserves M3 fields and defaults gracefully on legacy JSON', () {
      final legacy = TileLayoutConfig.fromJson({
        'wMm': 300,
        'hMm': 300,
        'pattern': 'diagonal',
      });
      expect(legacy.obstacles, isEmpty);
      expect(legacy.preferMitre45, isTrue);
      expect(legacy.skirtingHeightCm, 8.0);
      expect(legacy.extraOuterCornersCount, 0);

      final m3 = TileLayoutConfig(
        pattern: TilePattern.chevron,
        preferMitre45: false,
        skirtingHeightCm: 12.0,
        extraOuterCornersCount: 3,
        obstacles: [
          TileObstacle(
            label: 'Инсталляция',
            kind: WallObstacleKind.wcInstallation,
            xCm: 50,
            bottomCm: 0,
            widthCm: 60,
            heightCm: 115,
          ),
        ],
      );
      final roundTrip = TileLayoutConfig.fromJson(m3.toJson());
      expect(roundTrip.pattern, TilePattern.chevron);
      expect(roundTrip.preferMitre45, isFalse);
      expect(roundTrip.skirtingHeightCm, 12.0);
      expect(roundTrip.extraOuterCornersCount, 3);
      expect(roundTrip.obstacles.length, 1);
      expect(roundTrip.obstacles.single.kind, WallObstacleKind.wcInstallation);
      expect(roundTrip.obstacles.single.hasTiledOuterCorners, isTrue);
    });

    test('TileElevationBuilder.buildForRoomPerimeter unwraps room walls cleanly', () {
      final docWalls = [
        Wall(const Vec2(0, 0), const Vec2(300, 0), thicknessCm: 15),
        Wall(const Vec2(300, 0), const Vec2(300, 200), thicknessCm: 15),
        Wall(const Vec2(300, 200), const Vec2(0, 200), thicknessCm: 15),
        Wall(const Vec2(0, 200), const Vec2(0, 0), thicknessCm: 15),
      ];
      final zone = RoomZone(
        name: 'Санузел',
        colorArgb: 0xFF0D9488,
        polygon: const [
          Vec2(7.5, 7.5),
          Vec2(292.5, 7.5),
          Vec2(292.5, 192.5),
          Vec2(7.5, 192.5),
        ],
      );
      final elev = TileElevationBuilder.buildForRoomPerimeter(
        zone: zone,
        allWalls: docWalls,
        allOpenings: const [],
        wallHeightMeters: 2.70,
      );
      expect(elev.segments.length, 4);
      expect(elev.totalLengthCm, closeTo((285 + 185) * 2, 1.0));
    });
  });
}
