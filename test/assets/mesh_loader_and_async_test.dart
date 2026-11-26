import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/core/async/compute_off_thread.dart';
import 'package:floor_plan/engine/render_3d/mesh_3d.dart';
import 'package:floor_plan/services/assets/mesh_loader_service.dart';

String _buildMultiShelfObj({int shelves = 6, int gridPerShelf = 28}) {
  // Creates > 4500 triangles with thin 5 mm shelves to verify NO gridRes=28 collapse!
  final sb = StringBuffer();
  int vertOffset = 1;
  for (int s = 0; s < shelves; s++) {
    final z = s * 0.40;
    final zTop = z + 0.005; // thin 5 mm shelf
    final cols = gridPerShelf;
    final rows = 14;
    for (int r = 0; r <= rows; r++) {
      for (int c = 0; c <= cols; c++) {
        final x = c / cols;
        final y = r / rows;
        sb.writeln('v $x $y $z');
        sb.writeln('v $x $y $zTop');
      }
    }
    final stride = (cols + 1) * 2;
    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        final b00 = vertOffset + r * stride + c * 2;
        final b10 = b00 + 2;
        final b01 = b00 + stride;
        final b11 = b01 + 2;
        sb.writeln('f $b00 $b10 $b11');
        sb.writeln('f $b00 $b11 $b01');
        final t00 = b00 + 1;
        final t10 = b10 + 1;
        final t01 = b01 + 1;
        final t11 = b11 + 1;
        sb.writeln('f $t00 $t10 $t11');
        sb.writeln('f $t00 $t11 $t01');
      }
    }
    vertOffset += (rows + 1) * (cols + 1) * 2;
  }
  return sb.toString();
}

Uint8List _buildMinimalTriangleGlb() {
  // 3 float32 vertices (36 bytes) + 3 uint16 indices (6 bytes + 2 pad = 8 bytes) = 44 bytes BIN
  final binData = ByteData(44);
  // v0 = (0, 0, 0), v1 = (1, 0, 0), v2 = (0, 1, 0)
  binData.setFloat32(12, 1.0, Endian.little);
  binData.setFloat32(28, 1.0, Endian.little);
  // indices 0, 1, 2 at offset 36
  binData.setUint16(36, 0, Endian.little);
  binData.setUint16(38, 1, Endian.little);
  binData.setUint16(40, 2, Endian.little);

  final gltfJson = jsonEncode({
    'asset': {'version': '2.0'},
    'buffers': [
      {'byteLength': 44},
    ],
    'bufferViews': [
      {'buffer': 0, 'byteOffset': 0, 'byteLength': 36, 'byteStride': 12},
      {'buffer': 0, 'byteOffset': 36, 'byteLength': 6},
    ],
    'accessors': [
      {'bufferView': 0, 'componentType': 5126, 'count': 3, 'type': 'VEC3'},
      {'bufferView': 1, 'componentType': 5123, 'count': 3, 'type': 'SCALAR'},
    ],
    'meshes': [
      {
        'primitives': [
          {
            'attributes': {'POSITION': 0},
            'indices': 1,
          }
        ]
      }
    ],
  });
  var jsonBytes = utf8.encode(gltfJson);
  final padLen = (4 - (jsonBytes.length % 4)) % 4;
  if (padLen > 0) {
    jsonBytes = Uint8List.fromList([...jsonBytes, ...List.filled(padLen, 0x20)]);
  }

  final totalLen = 12 + 8 + jsonBytes.length + 8 + 44;
  final out = Uint8List(totalLen);
  final bd = ByteData.sublistView(out);
  bd.setUint32(0, 0x46546C67, Endian.little); // glTF
  bd.setUint32(4, 2, Endian.little);
  bd.setUint32(8, totalLen, Endian.little);
  bd.setUint32(12, jsonBytes.length, Endian.little);
  bd.setUint32(16, 0x4E4F534A, Endian.little); // JSON
  out.setRange(20, 20 + jsonBytes.length, jsonBytes);
  final binOff = 20 + jsonBytes.length;
  bd.setUint32(binOff, 44, Endian.little);
  bd.setUint32(binOff + 4, 0x004E4942, Endian.little); // BIN
  out.setRange(binOff + 8, binOff + 8 + 44, binData.buffer.asUint8List());
  return out;
}

void main() {
  group('MeshParser3D, MeshLoaderService & computeOffThread', () {
    test('parseObj preserves >3500 triangles and thin 5mm shelves without voxel welding', () async {
      final objStr = _buildMultiShelfObj(shelves: 6, gridPerShelf: 28);
      final mesh = await computeChunked<String, Parsed3DMesh?>(
        param: objStr,
        ioTask: MeshParser3D.parseObj,
        webChunkedTask: MeshParser3D.parseObjChunked,
      );

      expect(mesh, isNotNull);
      // 6 * 28 * 14 * 4 = 9,408 triangles (all preserved, NOT collapsed by gridRes=28!)
      expect(mesh!.faces.length, 9408);
      expect(mesh.faceNormals.length, mesh.faces.length);
      for (final n in mesh.faceNormals.take(20)) {
        expect(n.length, closeTo(1.0, 1e-4));
      }

      // Also verify webChunkedTask path directly
      final chunkedMesh = await MeshParser3D.parseObjChunked(objStr, () async {});
      expect(chunkedMesh, isNotNull);
      expect(chunkedMesh!.faces.length, 9408);
    });

    test('MeshLoaderService caches OBJ and GLB meshes with deduplicated in-flight futures', () async {
      final objBytes = Uint8List.fromList(utf8.encode(_buildMultiShelfObj(shelves: 2, gridPerShelf: 4)));
      final glbBytes = _buildMinimalTriangleGlb();
      int loads = 0;

      final loader = MeshLoaderService(
        byteLoader: (path) async {
          loads++;
          if (path.endsWith('.obj')) return objBytes;
          return glbBytes;
        },
      );

      final f1 = loader.getOrLoadMesh('assets/models/rack.obj');
      final f2 = loader.getOrLoadMesh('assets/models/rack.obj');
      final r = await Future.wait([f1, f2]);
      expect(loads, 1);
      expect(r[0], isNotNull);
      expect(identical(r[0], r[1]), isTrue);

      final glb = await loader.getOrLoadMesh('assets/models/tri.glb');
      expect(glb, isNotNull);
      expect(glb!.faces.length, 1);
      expect(glb.faceNormals.length, 1);

      loader.dispose();
    });
  });
}
