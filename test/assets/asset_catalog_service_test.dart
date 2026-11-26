import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/room_zone.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/services/assets/asset_catalog_service.dart';

Future<ui.Image> _makeTestImage(int width, int height) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = const Color(0xFF0D99FF),
  );
  final pic = recorder.endRecording();
  final img = await pic.toImage(width, height);
  pic.dispose();
  return img;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AssetCatalogService lazy & LRU', () {
    test('manifest-only boot decodes 0 images and skips non-image metadata files', () async {
      int decodeCalls = 0;
      final fakeManifest = <String>[
        'assets/textures/tile/tile_ceramic_classic.jpg',
        'assets/textures/tile/.gitkeep',
        'assets/textures/wood/wood_oak_countertop.png',
        'assets/models/living_room/sofa_220x95x85.obj',
        'assets/models/living_room/sofa.mtl',
        'assets/fonts/roboto.ttf',
        'assets/scripts/helper.js',
        'assets/data/meta.json',
      ];

      final service = AssetCatalogService(
        manifestLister: () async => fakeManifest,
        byteLoader: (path) async => Uint8List.fromList([1, 2, 3, 4]),
        imageDecoder: (bytes, targetW) async {
          decodeCalls++;
          return _makeTestImage(targetW, targetW);
        },
      );

      await service.initializeManifest();

      expect(decodeCalls, 0);
      expect(service.thumbnailCount, 0);
      expect(service.fullResCount, 0);
      expect(service.textures.length, 2);
      expect(service.models.length, 1);
      expect(service.models.single.defaultWidthM, closeTo(2.20, 0.01));
      expect(service.models.single.defaultDepthM, closeTo(0.95, 0.01));
      expect(service.models.single.defaultHeightM, closeTo(0.85, 0.01));

      service.dispose();
    });

    test('lazy 160px thumbnail decoding deduplicates concurrent requests', () async {
      final decodedWidths = <int>[];
      final service = AssetCatalogService(
        manifestLister: () async => [
          'assets/textures/tile/tile_ceramic_classic.jpg',
        ],
        byteLoader: (_) async => Uint8List.fromList([1, 2, 3]),
        imageDecoder: (_, targetW) async {
          decodedWidths.add(targetW);
          return _makeTestImage(targetW, targetW);
        },
      );
      await service.initializeManifest();

      final f1 = service.ensureThumbnailLoaded('tile_ceramic_classic');
      final f2 = service.ensureThumbnailLoaded('assets/textures/tile/tile_ceramic_classic.jpg');
      final results = await Future.wait([f1, f2]);

      expect(decodedWidths, [AssetCatalogService.defaultThumbnailWidth]);
      expect(results[0], isNotNull);
      expect(identical(results[0], results[1]), isTrue);
      expect(service.thumbnailCount, 1);

      service.dispose();
    });

    test('LRU fullRes cache evicts oldest above 24, disposes evicted images, and bumps fullResEpoch', () async {
      final paths = [
        for (int i = 0; i < 28; i++) 'assets/textures/tile/tile_$i.jpg',
      ];
      final decodedImages = <String, ui.Image>{};
      int byteIndex = 0;

      final service = AssetCatalogService(
        manifestLister: () async => paths,
        byteLoader: (path) async => Uint8List.fromList([byteIndex++ % 250]),
        imageDecoder: (_, targetW) async => _makeTestImage(targetW, targetW),
      );
      await service.initializeManifest();

      final initialEpoch = service.fullResEpoch;

      // Load 24 textures -> no eviction yet
      for (int i = 0; i < 24; i++) {
        final img = await service.ensureFullResLoaded(paths[i]);
        expect(img, isNotNull);
        decodedImages[paths[i]] = img!;
      }
      expect(service.fullResCount, 24);
      expect(service.fullResEpoch, initialEpoch);

      // Touch tile_0 to make it MRU; tile_1 becomes LRU
      expect(service.getFullResIfLoaded(paths[0]), isNotNull);

      // Load 25th -> evicts tile_1 and disposes it + increments fullResEpoch
      final img24 = await service.ensureFullResLoaded(paths[24]);
      expect(img24, isNotNull);
      decodedImages[paths[24]] = img24!;

      expect(service.fullResCount, 24);
      expect(service.fullResEpoch, initialEpoch + 1);
      expect(service.getFullResIfLoaded(paths[1]), isNull);
      expect(service.getFullResIfLoaded(paths[0]), isNotNull);
      expect(decodedImages[paths[1]]!.debugDisposed, isTrue);
      expect(decodedImages[paths[0]]!.debugDisposed, isFalse);

      service.dispose();
      expect(decodedImages[paths[0]]!.debugDisposed, isTrue);
      expect(decodedImages[paths[24]]!.debugDisposed, isTrue);
    });

    test('preloadFullResForDocument loads only document-referenced textures', () async {
      final paths = [
        'assets/textures/tile/t1.jpg',
        'assets/textures/wood/w1.jpg',
        'assets/textures/paint/unused.jpg',
      ];
      final loaded = <String>[];
      final service = AssetCatalogService(
        manifestLister: () async => paths,
        byteLoader: (p) async {
          loaded.add(p);
          return Uint8List.fromList([1]);
        },
        imageDecoder: (_, targetW) async => _makeTestImage(targetW, targetW),
      );
      await service.initializeManifest();

      final doc = ProjectDocument();
      doc.walls.add(
        Wall(
          const Vec2(0, 0),
          const Vec2(300, 0),
          textureSideA: 'assets/textures/tile/t1.jpg',
        ),
      );
      doc.zones.add(
        RoomZone(
          name: 'Room',
          colorArgb: 0xFF34D399,
          polygon: const [
            Vec2(0, 0),
            Vec2(300, 0),
            Vec2(300, 300),
            Vec2(0, 300),
          ],
          textureId: 'assets/textures/wood/w1.jpg',
        ),
      );

      await service.preloadFullResForDocument(doc);
      expect(loaded, unorderedEquals([
        'assets/textures/tile/t1.jpg',
        'assets/textures/wood/w1.jpg',
      ]));
      expect(service.getFullResIfLoaded('assets/textures/tile/t1.jpg'), isNotNull);
      expect(service.getFullResIfLoaded('assets/textures/wood/w1.jpg'), isNotNull);
      expect(service.getFullResIfLoaded('assets/textures/paint/unused.jpg'), isNull);

      service.dispose();
    });
  });
}
