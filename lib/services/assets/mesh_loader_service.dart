import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../core/async/compute_off_thread.dart';
import '../../domain/models/project_document.dart';
import '../../engine/render_3d/mesh_3d.dart';

typedef MeshByteLoader = Future<Uint8List> Function(String path);

class MeshLoaderService extends ChangeNotifier {
  final MeshByteLoader _byteLoader;
  final Map<String, Parsed3DMesh> _cache = {};
  final Map<String, Future<Parsed3DMesh?>> _inFlight = {};
  bool _disposed = false;

  MeshLoaderService({MeshByteLoader? byteLoader})
      : _byteLoader = byteLoader ?? _defaultByteLoader;

  static Future<Uint8List> _defaultByteLoader(String path) async {
    final data = await rootBundle.load(path);
    return data.buffer.asUint8List();
  }

  Map<String, Parsed3DMesh> get loadedMeshes => Map.unmodifiable(_cache);
  int get loadedCount => _cache.length;

  Parsed3DMesh? getMeshIfLoaded(String? modelPath) {
    if (modelPath == null || modelPath.isEmpty) return null;
    return _cache[modelPath];
  }

  Future<Parsed3DMesh?> getOrLoadMesh(String modelPath) {
    if (_disposed || modelPath.isEmpty) return Future.value(null);
    final cached = _cache[modelPath];
    if (cached != null) return Future.value(cached);

    final lower = modelPath.toLowerCase();
    if (!lower.endsWith('.obj') && !lower.endsWith('.glb')) {
      return Future.value(null);
    }

    final existing = _inFlight[modelPath];
    if (existing != null) return existing;

    final future = _loadAndParse(modelPath, lower);
    _inFlight[modelPath] = future;
    return future;
  }

  Future<Parsed3DMesh?> _loadAndParse(String modelPath, String lower) async {
    try {
      final bytes = await _byteLoader(modelPath);
      if (_disposed) return null;

      Parsed3DMesh? parsed;
      if (lower.endsWith('.obj')) {
        final objText = utf8.decode(bytes, allowMalformed: true);
        parsed = await computeChunked<String, Parsed3DMesh?>(
          param: objText,
          ioTask: MeshParser3D.parseObj,
          webChunkedTask: MeshParser3D.parseObjChunked,
        );
      } else if (lower.endsWith('.glb')) {
        parsed = await computeOffThread<Uint8List, Parsed3DMesh?>(
          MeshParser3D.parseGlb,
          bytes,
        );
      }

      if (_disposed) return null;
      if (parsed != null) {
        _cache[modelPath] = parsed;
        notifyListeners();
      }
      return parsed;
    } catch (e) {
      debugPrint('MeshLoaderService skip $modelPath: $e');
      return null;
    } finally {
      _inFlight.remove(modelPath);
    }
  }

  Future<void> preloadForDocument(ProjectDocument doc) async {
    if (_disposed) return;
    final paths = <String>{};
    for (final obj in doc.objects) {
      final p = obj.model3dPath;
      if (p != null && p.isNotEmpty) {
        paths.add(p);
      }
    }
    if (paths.isEmpty) return;
    await Future.wait(paths.map(getOrLoadMesh));
  }

  void clear() {
    _cache.clear();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _cache.clear();
    _inFlight.clear();
    super.dispose();
  }
}
