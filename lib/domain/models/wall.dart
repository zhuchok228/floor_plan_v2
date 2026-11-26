import 'package:uuid/uuid.dart';
import '../../core/geometry/geo_dtos.dart';
import '../../core/geometry/topology_ops.dart';
import '../../core/geometry/vec2.dart';
import 'editor_enums.dart';
import 'tile_layout_config.dart';
import 'wall_layer.dart';

class Wall {
  static const Uuid _uuid = Uuid();

  final String id;
  Vec2 start;
  Vec2 end;
  double thicknessCm;
  String? textureSideA;
  String? textureSideB;
  List<WallLayer> layersSideA;
  List<WallLayer> layersSideB;
  TileLayoutConfig? tileConfig;
  RenovationStatus status;
  double bulgeFactor;

  Wall(
    this.start,
    this.end, {
    String? id,
    this.thicknessCm = 15.0,
    this.textureSideA,
    this.textureSideB,
    List<WallLayer>? layersSideA,
    List<WallLayer>? layersSideB,
    this.tileConfig,
    this.status = RenovationStatus.existing,
    this.bulgeFactor = 0.0,
  })  : id = (id != null && id.isNotEmpty) ? id : _uuid.v4(),
        layersSideA = layersSideA ?? [],
        layersSideB = layersSideB ?? [];

  double get lengthInMeters => (end - start).distance / 100.0;

  double get arcLengthInMeters => bulgeFactor.abs() >= 1e-4
      ? TopologyOps.arcLengthCm(start, end, bulgeFactor) / 100.0
      : lengthInMeters;

  double get layersThicknessSideACm =>
      layersSideA
          .where((l) => l.enabled)
          .fold(0.0, (s, l) => s + l.thicknessMm) /
      10.0;

  double get layersThicknessSideBCm =>
      layersSideB
          .where((l) => l.enabled)
          .fold(0.0, (s, l) => s + l.thicknessMm) /
      10.0;

  double get totalLayersThicknessCm =>
      layersThicknessSideACm + layersThicknessSideBCm;

  double get totalEffectiveThicknessCm =>
      thicknessCm + totalLayersThicknessCm;

  WallGeo toGeo() => WallGeo(
        id: id,
        start: start,
        end: end,
        thicknessCm: thicknessCm,
        layersSideACm: layersThicknessSideACm,
        layersSideBCm: layersThicknessSideBCm,
        bulgeFactor: bulgeFactor,
        statusName: status.name,
      );

  static List<WallLayer> createStandardLayers() => [
        WallLayer(
          id: 'plaster',
          name: 'Штукатурка',
          thicknessMm: 15.0,
          enabled: true,
          colorArgb: 0xFFCBD5E1,
          materialCode: 'plaster',
        ),
        WallLayer(
          id: 'tile_adhesive',
          name: 'Плиточный клей',
          thicknessMm: 5.0,
          enabled: false,
          colorArgb: 0xFF94A3B8,
          materialCode: 'glue',
        ),
        WallLayer(
          id: 'tile',
          name: 'Плитка / Керамогранит',
          thicknessMm: 9.0,
          enabled: false,
          colorArgb: 0xFFF1F5F9,
          materialCode: 'tile',
        ),
        WallLayer(
          id: 'putty',
          name: 'Шпатлёвка и краска',
          thicknessMm: 2.0,
          enabled: false,
          colorArgb: 0xFFF8FAFC,
          materialCode: 'paint',
        ),
        WallLayer(
          id: 'drywall',
          name: 'Гипсокартон (ГКЛ)',
          thicknessMm: 12.5,
          enabled: false,
          colorArgb: 0xFFE2E8F0,
          materialCode: 'drywall',
        ),
      ];

  void ensureStandardLayers() {
    if (layersSideA.isEmpty) {
      layersSideA = createStandardLayers();
    }
    if (layersSideB.isEmpty) {
      layersSideB = createStandardLayers();
    }
  }

  Wall clone() => Wall(
        start,
        end,
        id: id,
        thicknessCm: thicknessCm,
        textureSideA: textureSideA,
        textureSideB: textureSideB,
        layersSideA: layersSideA.map((l) => l.clone()).toList(),
        layersSideB: layersSideB.map((l) => l.clone()).toList(),
        tileConfig: tileConfig?.clone(),
        status: status,
        bulgeFactor: bulgeFactor,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'sx': start.x,
        'sy': start.y,
        'ex': end.x,
        'ey': end.y,
        'th': thicknessCm,
        'texA': textureSideA,
        'texB': textureSideB,
        'layersA': layersSideA.map((l) => l.toJson()).toList(),
        'layersB': layersSideB.map((l) => l.toJson()).toList(),
        'tileConfig': tileConfig?.toJson(),
        'status': status.name,
        'bulge': bulgeFactor,
      };

  factory Wall.fromJson(Map<String, dynamic> m) {
    final legacyTex = m['tex'] as String?;
    final w = Wall(
      Vec2((m['sx'] as num).toDouble(), (m['sy'] as num).toDouble()),
      Vec2((m['ex'] as num).toDouble(), (m['ey'] as num).toDouble()),
      id: m['id'] as String?,
      thicknessCm: (m['th'] as num?)?.toDouble() ?? 15.0,
      textureSideA: (m['texA'] as String?) ?? legacyTex,
      textureSideB: (m['texB'] as String?) ?? legacyTex,
      status: RenovationStatus.values.firstWhere(
        (s) => s.name == m['status'],
        orElse: () => RenovationStatus.existing,
      ),
      bulgeFactor: (m['bulge'] as num?)?.toDouble() ?? 0.0,
    );
    if (m['layersA'] is List) {
      w.layersSideA = (m['layersA'] as List)
          .map((e) => WallLayer.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    }
    if (m['layersB'] is List) {
      w.layersSideB = (m['layersB'] as List)
          .map((e) => WallLayer.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    }
    if (m['tileConfig'] != null) {
      w.tileConfig = TileLayoutConfig.fromJson(
        Map<String, dynamic>.from(m['tileConfig'] as Map),
      );
    }
    return w;
  }
}
