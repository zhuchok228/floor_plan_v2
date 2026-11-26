import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../core/async/compute_off_thread.dart' show YieldCallback;

/// Pure-Dart 3D vector (zero Flutter / dart:ui imports).
class Vec3 {
  final double x;
  final double y;
  final double z;

  const Vec3(this.x, this.y, this.z);

  static const Vec3 zero = Vec3(0.0, 0.0, 0.0);

  Vec3 operator +(Vec3 o) => Vec3(x + o.x, y + o.y, z + o.z);
  Vec3 operator -(Vec3 o) => Vec3(x - o.x, y - o.y, z - o.z);
  Vec3 operator *(double s) => Vec3(x * s, y * s, z * s);

  double dot(Vec3 o) => x * o.x + y * o.y + z * o.z;

  Vec3 cross(Vec3 o) => Vec3(
        y * o.z - z * o.y,
        z * o.x - x * o.z,
        x * o.y - y * o.x,
      );

  double get length => math.sqrt(x * x + y * y + z * z);

  Vec3 get normalized {
    final len = length;
    if (len < 1e-10) return const Vec3(0.0, 0.0, 1.0);
    return Vec3(x / len, y / len, z / len);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Vec3 &&
          runtimeType == other.runtimeType &&
          x == other.x &&
          y == other.y &&
          z == other.z;

  @override
  int get hashCode => Object.hash(x, y, z);
}

class Parsed3DMesh {
  final List<Vec3> vertices;
  final List<(int, int, int)> faces;
  final List<Vec3> faceNormals;

  Parsed3DMesh({
    required this.vertices,
    required this.faces,
    List<Vec3>? faceNormals,
  }) : faceNormals = faceNormals ?? computeFaceNormals(vertices, faces);

  static List<Vec3> computeFaceNormals(
    List<Vec3> vertices,
    List<(int, int, int)> faces,
  ) {
    final normals = List<Vec3>.filled(faces.length, const Vec3(0.0, 0.0, 1.0));
    for (int i = 0; i < faces.length; i++) {
      final f = faces[i];
      final v0 = vertices[f.$1];
      final v1 = vertices[f.$2];
      final v2 = vertices[f.$3];
      final ux = v1.x - v0.x;
      final uy = v1.y - v0.y;
      final uz = v1.z - v0.z;
      final vx = v2.x - v0.x;
      final vy = v2.y - v0.y;
      final vz = v2.z - v0.z;
      final nx = uy * vz - uz * vy;
      final ny = uz * vx - ux * vz;
      final nz = ux * vy - uy * vx;
      final len = math.sqrt(nx * nx + ny * ny + nz * nz);
      if (len > 1e-8) {
        normals[i] = Vec3(nx / len, ny / len, nz / len);
      }
    }
    return normals;
  }
}

abstract final class MeshParser3D {
  static Parsed3DMesh? parseObj(String objText) {
    final rawCoords = <(double, double, double)>[];
    final rawFaces = <(int, int, int)>[];

    final len = objText.length;
    int pos = 0;
    while (pos < len) {
      int nl = objText.indexOf('\n', pos);
      if (nl == -1) nl = len;
      _parseObjLine(objText, pos, nl, rawCoords, rawFaces);
      pos = nl + 1;
    }

    return _finalizeObjCoords(rawCoords, rawFaces);
  }

  static Future<Parsed3DMesh?> parseObjChunked(
    String objText,
    YieldCallback maybeYield,
  ) async {
    final rawCoords = <(double, double, double)>[];
    final rawFaces = <(int, int, int)>[];

    final len = objText.length;
    int pos = 0;
    int linesProcessed = 0;
    while (pos < len) {
      int nl = objText.indexOf('\n', pos);
      if (nl == -1) nl = len;
      _parseObjLine(objText, pos, nl, rawCoords, rawFaces);
      pos = nl + 1;
      linesProcessed++;
      if ((linesProcessed & 1023) == 0) {
        await maybeYield();
      }
    }

    return _finalizeObjCoords(rawCoords, rawFaces);
  }

  static void _parseObjLine(
    String text,
    int start,
    int end,
    List<(double, double, double)> rawCoords,
    List<(int, int, int)> rawFaces,
  ) {
    while (start < end && _isSpace(text.codeUnitAt(start))) {
      start++;
    }
    while (end > start && _isSpace(text.codeUnitAt(end - 1))) {
      end--;
    }
    if (start >= end) return;

    final first = text.codeUnitAt(start);
    if (first == 35 /* # */) return;
    if (start + 1 >= end) return;
    final second = text.codeUnitAt(start + 1);
    if (!_isSpace(second)) return;

    if (first == 118 /* v */) {
      int idx = start + 2;
      final coords = <double>[];
      while (idx < end && coords.length < 3) {
        while (idx < end && _isSpace(text.codeUnitAt(idx))) {
          idx++;
        }
        if (idx >= end) break;
        final tokStart = idx;
        while (idx < end && !_isSpace(text.codeUnitAt(idx))) {
          idx++;
        }
        final tok = text.substring(tokStart, idx);
        final v = _parseDoubleFast(tok);
        coords.add(v);
      }
      if (coords.length >= 3) {
        rawCoords.add((coords[0], coords[1], coords[2]));
      }
    } else if (first == 102 /* f */) {
      int idx = start + 2;
      final idxList = <int>[];
      final vCount = rawCoords.length;
      while (idx < end) {
        while (idx < end && _isSpace(text.codeUnitAt(idx))) {
          idx++;
        }
        if (idx >= end) break;
        final tokStart = idx;
        while (idx < end && !_isSpace(text.codeUnitAt(idx))) {
          idx++;
        }
        int slash = tokStart;
        while (slash < idx && text.codeUnitAt(slash) != 47 /* / */) {
          slash++;
        }
        final vi = int.tryParse(text.substring(tokStart, slash));
        if (vi != null) {
          final resolved = vi > 0 ? vi - 1 : vCount + vi;
          if (resolved >= 0 && resolved < vCount) {
            idxList.add(resolved);
          }
        }
      }
      for (int i = 1; i < idxList.length - 1; i++) {
        rawFaces.add((idxList[0], idxList[i], idxList[i + 1]));
      }
    }
  }

  static bool _isSpace(int cu) =>
      cu == 32 || cu == 9 || cu == 13 || cu == 11 || cu == 12;

  static double _parseDoubleFast(String s) {
    final direct = double.tryParse(s);
    if (direct != null) return direct;
    return double.tryParse(s.replaceAll(',', '.')) ?? 0.0;
  }

  static Parsed3DMesh? _finalizeObjCoords(
    List<(double, double, double)> rawCoords,
    List<(int, int, int)> rawFaces,
  ) {
    if (rawCoords.isEmpty || rawFaces.isEmpty) return null;

    double minY = double.infinity;
    double maxY = -double.infinity;
    double minZ = double.infinity;
    double maxZ = -double.infinity;
    for (final c in rawCoords) {
      if (c.$2 < minY) minY = c.$2;
      if (c.$2 > maxY) maxY = c.$2;
      if (c.$3 < minZ) minZ = c.$3;
      if (c.$3 > maxZ) maxZ = c.$3;
    }

    final spanY = maxY - minY;
    final spanZ = maxZ - minZ;
    final bool zIsUp = spanZ > spanY * 1.35;
    final converted = List<Vec3>.generate(rawCoords.length, (i) {
      final c = rawCoords[i];
      return zIsUp ? Vec3(c.$1, c.$2, c.$3) : Vec3(c.$1, c.$3, c.$2);
    });

    return normalizeMeshPreservingGeometry(converted, rawFaces);
  }

  static Parsed3DMesh? parseGlb(Uint8List bytes) {
    try {
      if (bytes.length < 20) return null;
      final bd = ByteData.sublistView(bytes);
      final magic = bd.getUint32(0, Endian.little);
      if (magic != 0x46546C67) return null;

      final jsonChunkLen = bd.getUint32(12, Endian.little);
      final jsonChunkType = bd.getUint32(16, Endian.little);
      if (jsonChunkType != 0x4E4F534A) return null;
      if (20 + jsonChunkLen > bytes.length) return null;

      final jsonStr = utf8.decode(bytes.sublist(20, 20 + jsonChunkLen));
      final Map<String, dynamic> gltf =
          Map<String, dynamic>.from(jsonDecode(jsonStr) as Map);

      final int binChunkStart = 20 + jsonChunkLen;
      if (bytes.length < binChunkStart + 8) return null;
      final int binDataStart = binChunkStart + 8;

      final List accessors = (gltf['accessors'] as List?) ?? const [];
      final List bufferViews = (gltf['bufferViews'] as List?) ?? const [];
      final List meshes = (gltf['meshes'] as List?) ?? const [];
      if (meshes.isEmpty) return null;

      final rawVerts = <Vec3>[];
      final rawFaces = <(int, int, int)>[];

      for (final mesh in meshes) {
        final List primitives = ((mesh as Map)['primitives'] as List?) ?? const [];
        for (final prim in primitives) {
          final primMap = prim as Map;
          final attrs = primMap['attributes'] as Map?;
          if (attrs == null || !attrs.containsKey('POSITION')) continue;

          final int posAccIdx = attrs['POSITION'] as int;
          final posAcc = accessors[posAccIdx] as Map;
          final int posBvIdx = posAcc['bufferView'] as int;
          final posBv = bufferViews[posBvIdx] as Map;

          final int count = posAcc['count'] as int;
          final int byteOffset =
              ((posBv['byteOffset'] as int?) ?? 0) +
                  ((posAcc['byteOffset'] as int?) ?? 0);
          final int byteStride = (posBv['byteStride'] as int?) ?? 12;

          final int baseVertexOffset = rawVerts.length;
          int addedVerts = 0;
          for (int i = 0; i < count; i++) {
            final int off = binDataStart + byteOffset + i * byteStride;
            if (off + 12 > bytes.length) break;
            final x = bd.getFloat32(off, Endian.little);
            final y = bd.getFloat32(off + 4, Endian.little);
            final z = bd.getFloat32(off + 8, Endian.little);
            rawVerts.add(Vec3(x, z, y));
            addedVerts++;
          }

          if (primMap.containsKey('indices') && primMap['indices'] != null) {
            final int indAccIdx = primMap['indices'] as int;
            final indAcc = accessors[indAccIdx] as Map;
            final int indBvIdx = indAcc['bufferView'] as int;
            final indBv = bufferViews[indBvIdx] as Map;
            final int indCount = indAcc['count'] as int;
            final int compType = indAcc['componentType'] as int;
            final int indOffset =
                ((indBv['byteOffset'] as int?) ?? 0) +
                    ((indAcc['byteOffset'] as int?) ?? 0);

            int readIndex(int k) {
              if (compType == 5123) {
                return bd.getUint16(binDataStart + indOffset + k * 2, Endian.little);
              } else if (compType == 5125) {
                return bd.getUint32(binDataStart + indOffset + k * 4, Endian.little);
              } else {
                return bd.getUint8(binDataStart + indOffset + k);
              }
            }

            for (int k = 0; k + 2 < indCount; k += 3) {
              final i0 = baseVertexOffset + readIndex(k);
              final i1 = baseVertexOffset + readIndex(k + 1);
              final i2 = baseVertexOffset + readIndex(k + 2);
              if (i0 < rawVerts.length &&
                  i1 < rawVerts.length &&
                  i2 < rawVerts.length) {
                rawFaces.add((i0, i1, i2));
              }
            }
          } else {
            // Non-indexed TRIANGLES primitive
            for (int k = 0; k + 2 < addedVerts; k += 3) {
              rawFaces.add((
                baseVertexOffset + k,
                baseVertexOffset + k + 1,
                baseVertexOffset + k + 2,
              ));
            }
          }
        }
      }

      return normalizeMeshPreservingGeometry(rawVerts, rawFaces);
    } catch (_) {
      return null;
    }
  }

  /// Normalizes geometry to x in [-0.5, 0.5], y in [-0.5, 0.5], z in [0.0, 1.0]
  /// WITHOUT destructive spatial grid welding (preserves thin shelves/bevels).
  /// Deduplicates only exact/sub-epsilon (1e-6) vertices and filters zero-area faces.
  static Parsed3DMesh? normalizeMeshPreservingGeometry(
    List<Vec3> rawVerts,
    List<(int, int, int)> rawFaces,
  ) {
    if (rawVerts.isEmpty || rawFaces.isEmpty) return null;

    double minX = double.infinity;
    double minY = double.infinity;
    double minZ = double.infinity;
    double maxX = -double.infinity;
    double maxY = -double.infinity;
    double maxZ = -double.infinity;

    for (final v in rawVerts) {
      if (v.x < minX) minX = v.x;
      if (v.y < minY) minY = v.y;
      if (v.z < minZ) minZ = v.z;
      if (v.x > maxX) maxX = v.x;
      if (v.y > maxY) maxY = v.y;
      if (v.z > maxZ) maxZ = v.z;
    }

    final spanX = math.max(1e-5, maxX - minX);
    final spanY = math.max(1e-5, maxY - minY);
    final spanZ = math.max(1e-5, maxZ - minZ);
    final cx = (minX + maxX) / 2.0;
    final cy = (minY + maxY) / 2.0;

    // Deduplicate only exact / sub-epsilon (1e-6) coinciding coordinates.
    const double quantScale = 1e6;
    final exactMap = <(int, int, int), int>{};
    final cleanVerts = <Vec3>[];
    final remap = List<int>.filled(rawVerts.length, 0);

    for (int i = 0; i < rawVerts.length; i++) {
      final v = rawVerts[i];
      final nv = Vec3(
        (v.x - cx) / spanX,
        (v.y - cy) / spanY,
        (v.z - minZ) / spanZ,
      );
      final qKey = (
        (nv.x * quantScale).round(),
        (nv.y * quantScale).round(),
        (nv.z * quantScale).round(),
      );
      final existing = exactMap[qKey];
      if (existing != null) {
        remap[i] = existing;
      } else {
        final newIdx = cleanVerts.length;
        exactMap[qKey] = newIdx;
        cleanVerts.add(nv);
        remap[i] = newIdx;
      }
    }

    final cleanFaces = <(int, int, int)>[];
    for (final f in rawFaces) {
      if (f.$1 < 0 ||
          f.$2 < 0 ||
          f.$3 < 0 ||
          f.$1 >= remap.length ||
          f.$2 >= remap.length ||
          f.$3 >= remap.length) {
        continue;
      }
      final i0 = remap[f.$1];
      final i1 = remap[f.$2];
      final i2 = remap[f.$3];
      if (i0 == i1 || i1 == i2 || i2 == i0) continue;

      final v0 = cleanVerts[i0];
      final v1 = cleanVerts[i1];
      final v2 = cleanVerts[i2];
      final cross = (v1 - v0).cross(v2 - v0);
      if (cross.length < 1e-10) continue;

      cleanFaces.add((i0, i1, i2));
    }

    if (cleanFaces.isEmpty) return null;
    return Parsed3DMesh(
      vertices: cleanVerts,
      faces: cleanFaces,
    );
  }
}
