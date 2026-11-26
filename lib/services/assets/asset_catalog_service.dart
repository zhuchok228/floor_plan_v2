import 'dart:collection';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart'
    show AssetManifest, StandardMessageCodec, rootBundle;

import '../../domain/models/project_document.dart';
import 'catalog_metadata.dart';

typedef ManifestLister = Future<List<String>> Function();
typedef AssetByteLoader = Future<Uint8List> Function(String path);
typedef AssetImageDecoder = Future<ui.Image> Function(
  Uint8List bytes,
  int targetWidth,
);

class AssetCatalogService extends ChangeNotifier {
  static const int defaultThumbnailWidth = 160;
  static const int defaultFullResWidth = 512;
  static const int largeFullResWidth = 1024;
  static const int defaultMaxFullResEntries = 24;

  final int thumbnailWidth;
  final int fullResTargetWidth;
  final int maxFullResEntries;
  final ManifestLister _manifestLister;
  final AssetByteLoader _byteLoader;
  final AssetImageDecoder _imageDecoder;

  final List<CatalogTextureMeta> _textures = [];
  final List<Catalog3DModelMeta> _models = [];
  final Map<String, String> _aliasMap = {};
  final Set<String> _knownImageIds = {};

  final Map<String, ui.Image> _thumbnails = {};
  final LinkedHashMap<String, ui.Image> _fullResLru =
      LinkedHashMap<String, ui.Image>();
  final Map<String, Future<ui.Image?>> _inFlightThumb = {};
  final Map<String, Future<ui.Image?>> _inFlightFull = {};

  int _fullResEpoch = 0;
  bool _initialized = false;
  bool _disposed = false;

  AssetCatalogService({
    this.thumbnailWidth = defaultThumbnailWidth,
    this.fullResTargetWidth = defaultFullResWidth,
    this.maxFullResEntries = defaultMaxFullResEntries,
    ManifestLister? manifestLister,
    AssetByteLoader? byteLoader,
    AssetImageDecoder? imageDecoder,
  })  : _manifestLister = manifestLister ?? _defaultManifestLister,
        _byteLoader = byteLoader ?? _defaultByteLoader,
        _imageDecoder = imageDecoder ?? _defaultImageDecoder;

  List<CatalogTextureMeta> get textures => List.unmodifiable(_textures);
  List<Catalog3DModelMeta> get models => List.unmodifiable(_models);
  int get thumbnailCount => _thumbnails.length;
  int get fullResCount => _fullResLru.length;
  int get fullResEpoch => _fullResEpoch;
  bool get isInitialized => _initialized;

  /// Read-only view of currently loaded full-res images (plus loaded thumbnails
  /// for preview paths when requested).
  Map<String, ui.Image> get fullResImages => Map.unmodifiable(_fullResLru);

  static Future<List<String>> _defaultManifestLister() async {
    final paths = <String>{};
    try {
      final AssetManifest manifest =
          await AssetManifest.loadFromAssetBundle(rootBundle);
      paths.addAll(manifest.listAssets());
    } catch (_) {}

    if (paths.isEmpty) {
      try {
        final String binJsonStr =
            await rootBundle.loadString('AssetManifest.bin.json');
        final dynamic decodedJson = jsonDecode(binJsonStr);
        if (decodedJson is String) {
          final bytes = base64Decode(decodedJson);
          final dynamic map = const StandardMessageCodec()
              .decodeMessage(bytes.buffer.asByteData());
          if (map is Map) {
            paths.addAll(map.keys.map((k) => k.toString()));
          }
        }
      } catch (_) {}
    }
    return paths.toList();
  }

  static Future<Uint8List> _defaultByteLoader(String path) async {
    final data = await rootBundle.load(path);
    return data.buffer.asUint8List();
  }

  static Future<ui.Image> _defaultImageDecoder(
    Uint8List bytes,
    int targetWidth,
  ) async {
    final ui.Codec codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: targetWidth,
    );
    try {
      final ui.FrameInfo frame = await codec.getNextFrame();
      return frame.image;
    } finally {
      codec.dispose();
    }
  }

  Future<void> initializeManifest() async {
    if (_disposed) return;
    final rawPaths = await _manifestLister();
    if (_disposed) return;

    final allPathSet = rawPaths.toSet();
    final nextTextures = <CatalogTextureMeta>[];
    final nextModels = <Catalog3DModelMeta>[];
    final nextAliases = <String, String>{};
    final nextKnownImages = <String>{};

    void registerAliases(String canonicalId) {
      nextKnownImages.add(canonicalId);
      nextAliases[canonicalId] = canonicalId;
      nextAliases[canonicalId.toLowerCase()] = canonicalId;
      final fileName = canonicalId.split('/').last.toLowerCase();
      nextAliases.putIfAbsent(fileName, () => canonicalId);
      final dot = fileName.lastIndexOf('.');
      if (dot > 0) {
        final stem = fileName.substring(0, dot);
        nextAliases.putIfAbsent(stem, () => canonicalId);
      }
    }

    for (final rawPath in rawPaths) {
      if (CatalogMetadata.isIgnoredAsset(rawPath)) continue;
      final lower = rawPath.toLowerCase();
      if (lower.contains('assets/textures/') &&
          CatalogMetadata.isImagePath(rawPath)) {
        final meta = CatalogMetadata.parseTextureEntry(rawPath);
        if (meta != null) {
          nextTextures.add(meta);
          registerAliases(meta.id);
        }
      } else if (lower.contains('assets/models/')) {
        if (CatalogMetadata.isImagePath(rawPath)) {
          registerAliases(rawPath);
        }
        final modelMeta = CatalogMetadata.parseModelEntry(rawPath, allPathSet);
        if (modelMeta != null) {
          nextModels.add(modelMeta);
        }
      }
    }

    _textures
      ..clear()
      ..addAll(nextTextures);
    _models
      ..clear()
      ..addAll(nextModels);
    _aliasMap
      ..clear()
      ..addAll(nextAliases);
    _knownImageIds
      ..clear()
      ..addAll(nextKnownImages);

    _initialized = true;
    notifyListeners();
  }

  String? resolveTextureId(String? rawId) {
    if (rawId == null || rawId.isEmpty) return null;
    if (_knownImageIds.contains(rawId)) return rawId;
    final exact = _aliasMap[rawId] ?? _aliasMap[rawId.toLowerCase()];
    if (exact != null) return exact;
    final fileName = rawId.split('/').last.toLowerCase();
    final byFile = _aliasMap[fileName];
    if (byFile != null) return byFile;
    final dot = fileName.lastIndexOf('.');
    if (dot > 0) {
      return _aliasMap[fileName.substring(0, dot)];
    }
    return null;
  }

  ui.Image? getThumbnailIfLoaded(String? id) {
    final resolved = resolveTextureId(id);
    if (resolved == null) return null;
    return _thumbnails[resolved];
  }

  ui.Image? getFullResIfLoaded(String? rawId) {
    final resolved = resolveTextureId(rawId);
    if (resolved == null) return null;
    final existing = _fullResLru.remove(resolved);
    if (existing != null) {
      _fullResLru[resolved] = existing;
    }
    return existing;
  }

  Future<ui.Image?> ensureThumbnailLoaded(String id) {
    if (_disposed) return Future.value(null);
    final resolved = resolveTextureId(id);
    if (resolved == null) return Future.value(null);
    final cached = _thumbnails[resolved];
    if (cached != null) return Future.value(cached);

    final existingFlight = _inFlightThumb[resolved];
    if (existingFlight != null) return existingFlight;

    final future = _decodeThumbnail(resolved);
    _inFlightThumb[resolved] = future;
    return future;
  }

  Future<ui.Image?> _decodeThumbnail(String resolvedId) async {
    try {
      final bytes = await _byteLoader(resolvedId);
      if (_disposed) return null;
      final img = await _imageDecoder(bytes, thumbnailWidth);
      if (_disposed) {
        img.dispose();
        return null;
      }
      final prev = _thumbnails[resolvedId];
      if (prev != null && !identical(prev, img)) {
        prev.dispose();
      }
      _thumbnails[resolvedId] = img;
      notifyListeners();
      return img;
    } catch (e) {
      debugPrint('AssetCatalogService thumbnail skip $resolvedId: $e');
      return null;
    } finally {
      _inFlightThumb.remove(resolvedId);
    }
  }

  Future<void> ensureThumbnailsLoaded(Iterable<String> ids) async {
    if (_disposed) return;
    final futures = <Future<ui.Image?>>[];
    for (final id in ids) {
      final resolved = resolveTextureId(id);
      if (resolved != null && !_thumbnails.containsKey(resolved)) {
        futures.add(ensureThumbnailLoaded(resolved));
      }
    }
    if (futures.isNotEmpty) {
      await Future.wait(futures);
    }
  }

  Future<ui.Image?> ensureFullResLoaded(
    String rawId, {
    bool highRes = false,
  }) {
    if (_disposed) return Future.value(null);
    final resolved = resolveTextureId(rawId);
    if (resolved == null) return Future.value(null);

    final cached = getFullResIfLoaded(resolved);
    if (cached != null) return Future.value(cached);

    final existingFlight = _inFlightFull[resolved];
    if (existingFlight != null) return existingFlight;

    final targetW = highRes ? largeFullResWidth : fullResTargetWidth;
    final future = _decodeFullRes(resolved, targetW);
    _inFlightFull[resolved] = future;
    return future;
  }

  Future<ui.Image?> _decodeFullRes(String resolvedId, int targetWidth) async {
    try {
      final bytes = await _byteLoader(resolvedId);
      if (_disposed) return null;
      final img = await _imageDecoder(bytes, targetWidth);
      if (_disposed) {
        img.dispose();
        return null;
      }
      _insertFullResLru(resolvedId, img);
      notifyListeners();
      return img;
    } catch (e) {
      debugPrint('AssetCatalogService fullRes skip $resolvedId: $e');
      return null;
    } finally {
      _inFlightFull.remove(resolvedId);
    }
  }

  void _insertFullResLru(String key, ui.Image image) {
    final old = _fullResLru.remove(key);
    if (old != null && !identical(old, image)) {
      old.dispose();
      _fullResEpoch++;
    }
    _fullResLru[key] = image;
    while (_fullResLru.length > maxFullResEntries) {
      final oldestKey = _fullResLru.keys.first;
      final evicted = _fullResLru.remove(oldestKey);
      evicted?.dispose();
      _fullResEpoch++;
    }
  }

  Future<void> preloadFullResForDocument(ProjectDocument doc) async {
    if (_disposed) return;
    final neededIds = <String>{};
    for (final z in doc.zones) {
      if (z.textureId != null) neededIds.add(z.textureId!);
      if (z.tileConfig?.tileTextureId != null) {
        neededIds.add(z.tileConfig!.tileTextureId!);
      }
      if (z.wallTileConfig?.tileTextureId != null) {
        neededIds.add(z.wallTileConfig!.tileTextureId!);
      }
    }
    for (final w in doc.walls) {
      if (w.textureSideA != null) neededIds.add(w.textureSideA!);
      if (w.textureSideB != null) neededIds.add(w.textureSideB!);
      if (w.tileConfig?.tileTextureId != null) {
        neededIds.add(w.tileConfig!.tileTextureId!);
      }
    }
    for (final op in doc.openings) {
      if (op.textureId != null) neededIds.add(op.textureId!);
    }
    for (final obj in doc.objects) {
      if (obj.textureId != null) neededIds.add(obj.textureId!);
      if (obj.previewImagePath != null) neededIds.add(obj.previewImagePath!);
    }

    if (neededIds.isEmpty) return;
    await Future.wait(
      neededIds.map((id) => ensureFullResLoaded(id)),
    );
  }

  String displayNameForTexture(String? rawId) {
    if (rawId == null || rawId.isEmpty) return 'Базовый цвет';
    final resolved = resolveTextureId(rawId);
    if (resolved != null) {
      for (final t in _textures) {
        if (t.id == resolved) return '${t.category}: ${t.name}';
      }
    }
    return CatalogMetadata.displayNameForTexture(rawId);
  }

  Map<String, String> buildTextureLabelsMap() => {
        for (final t in _textures) t.id: '${t.category}: ${t.name}',
      };

  void _clearAndDisposeImages() {
    for (final img in _thumbnails.values) {
      img.dispose();
    }
    _thumbnails.clear();

    if (_fullResLru.isNotEmpty) {
      for (final img in _fullResLru.values) {
        img.dispose();
      }
      _fullResLru.clear();
      _fullResEpoch++;
    }
  }

  Future<void> reload() async {
    if (_disposed) return;
    _clearAndDisposeImages();
    _initialized = false;
    await initializeManifest();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _clearAndDisposeImages();
    _inFlightThumb.clear();
    _inFlightFull.clear();
    super.dispose();
  }
}
