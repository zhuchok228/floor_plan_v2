import 'dart:math' as math;
import 'package:uuid/uuid.dart';
import '../../core/errors/cad_exceptions.dart';
import '../../core/geometry/segment_ops.dart';
import '../../core/geometry/vec2.dart';

class MigrationResult {
  final Map<String, dynamic> v6Json;
  final int sourceVersion;
  final bool wasMigrated;
  final List<String> warnings;

  const MigrationResult({
    required this.v6Json,
    required this.sourceVersion,
    required this.wasMigrated,
    this.warnings = const [],
  });
}

abstract final class SchemaMigrator {
  static const int currentSchemaVersion = 6;
  static const Uuid _uuid = Uuid();

  static MigrationResult migrateToV6(dynamic decoded) {
    if (decoded is! Map) {
      throw const SchemaMigrationException(
        'Project root JSON must be an object.',
      );
    }
    final data = Map<String, dynamic>.from(decoded);

    final rawVer = data['schemaVersion'] ?? data['version'] ?? 1;
    if (rawVer is! num || !rawVer.isFinite) {
      throw const SchemaMigrationException('Invalid project schema version.');
    }
    final sourceVersion = rawVer.toInt();
    if (sourceVersion < 1) {
      throw SchemaMigrationException(
        'Unsupported legacy schema version: $sourceVersion',
      );
    }
    if (sourceVersion > currentSchemaVersion) {
      throw UnsupportedSchemaVersionException(
        sourceVersion,
        currentSchemaVersion,
      );
    }

    if (!data.containsKey('walls') || data['walls'] is! List) {
      throw const SchemaMigrationException(
        'Project JSON is missing a valid "walls" list.',
      );
    }

    final settingsMap = data['settings'] is Map
        ? Map<String, dynamic>.from(data['settings'] as Map)
        : <String, dynamic>{};

    final rawHeight =
        settingsMap['wallHeightMeters'] ?? data['wallHeight'] ?? 2.70;
    if (rawHeight is! num ||
        !rawHeight.isFinite ||
        rawHeight <= 0.1 ||
        rawHeight > 20.0) {
      throw const SchemaMigrationException(
        'Invalid wallHeight value (must be in (0.1, 20.0]).',
      );
    }

    for (final listKey in const [
      'walls',
      'zones',
      'openings',
      'objects',
      'dimensions',
      'electrical',
      'constructives',
      'cameraBookmarks',
      'engineeringItems',
      'heatedFloorZones',
      'customBlocks',
      'snapshots',
    ]) {
      final val = data[listKey];
      if (val != null && val is! List) {
        throw SchemaMigrationException('Field "$listKey" must be a JSON list.');
      }
      if (val is List) {
        for (final item in val) {
          if (item is! Map) {
            throw SchemaMigrationException(
              'Every element in "$listKey" must be a JSON object.',
            );
          }
        }
      }
    }

    if (data['underlay'] != null) {
      if (data['underlay'] is! Map) {
        throw const SchemaMigrationException('Field "underlay" must be an object.');
      }
      final u = data['underlay'] as Map;
      for (final numKey in const ['opacity', 'rot', 'scale', 'ox', 'oy']) {
        final v = u[numKey];
        if (v != null && (v is! num || !v.isFinite)) {
          throw SchemaMigrationException(
            'Invalid numeric field "$numKey" in underlay.',
          );
        }
      }
    }

    final warnings = <String>[];
    final working = _deepCopyMap(data);

    if (sourceVersion < 5) {
      _migrateV1ToV5(working, warnings);
    }

    if (sourceVersion < 6) {
      _migrateV5ToV6(working, warnings);
    } else {
      _normalizeV6(working);
    }

    return MigrationResult(
      v6Json: working,
      sourceVersion: sourceVersion,
      wasMigrated: sourceVersion < currentSchemaVersion,
      warnings: warnings,
    );
  }

  static void _migrateV1ToV5(
    Map<String, dynamic> data,
    List<String> warnings,
  ) {
    final walls = (data['walls'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    for (final w in walls) {
      if (w['sx'] == null && w['x1'] != null) w['sx'] = w['x1'];
      if (w['sy'] == null && w['y1'] != null) w['sy'] = w['y1'];
      if (w['ex'] == null && w['x2'] != null) w['ex'] = w['x2'];
      if (w['ey'] == null && w['y2'] != null) w['ey'] = w['y2'];
      if (w['thick'] == null && w['thickness'] != null) {
        w['thick'] = w['thickness'];
      }
      w['th'] ??= w['thick'] ?? w['thickness'];
      final legacyTex = w['tex'] as String?;
      w['texA'] ??= legacyTex;
      w['texB'] ??= legacyTex;
      w['layersA'] = _normalizeLegacyLayers(w['layersA']);
      w['layersB'] = _normalizeLegacyLayers(w['layersB']);
    }
    data['walls'] = walls;

    final electrical = ((data['electrical'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    for (final el in electrical) {
      el['hMm'] ??= 300.0;
      el['showLbl'] ??= true;
      el['group'] ??= '';
    }
    data['electrical'] = electrical;

    data['unit'] ??= 'millimeters';
    data['showFurniture'] ??= true;
    data['showElectrical'] ??= true;
    data['showDimensions'] ??= true;
    data['showZones'] ??= true;
    data['version'] = 5;
  }

  static void _migrateV5ToV6(
    Map<String, dynamic> data,
    List<String> warnings,
  ) {
    final walls = _validateAndCopyWalls(data['walls'] as List);
    for (final w in walls) {
      if ((w['id'] as String?)?.trim().isEmpty ?? true) {
        w['id'] = _uuid.v4();
      }
      w['th'] ??= w['thick'] ?? w['thickness'];
      w['layersA'] = _normalizeLegacyLayers(w['layersA']);
      w['layersB'] = _normalizeLegacyLayers(w['layersB']);
      w['status'] ??= 'existing';
      w['bulge'] = (w['bulge'] as num?)?.toDouble() ?? 0.0;
    }
    data['walls'] = walls;

    final openings = ((data['openings'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    for (final op in openings) {
      if ((op['id'] as String?)?.trim().isEmpty ?? true) {
        op['id'] = _uuid.v4();
      }
      op['status'] ??= 'existing';
      _validatePointFields(op, 'px', 'py', 'opening');
      if (op['hostWallId'] == null) {
        final pos = Vec2(
          (op['px'] as num).toDouble(),
          (op['py'] as num).toDouble(),
        );
        String? bestWallId;
        double? bestT;
        double bestDist = double.infinity;
        for (final w in walls) {
          final a = Vec2(
            (w['sx'] as num).toDouble(),
            (w['sy'] as num).toDouble(),
          );
          final b = Vec2(
            (w['ex'] as num).toDouble(),
            (w['ey'] as num).toDouble(),
          );
          final th = (w['th'] as num?)?.toDouble() ?? 15.0;
          final d = SegmentOps.distanceToSegment(pos, a, b);
          final limit = math.max(35.0, th);
          if (d <= limit && d < bestDist) {
            bestDist = d;
            bestWallId = w['id'] as String;
            bestT = SegmentOps.projectTOnSegment(pos, a, b);
          }
        }
        if (bestWallId != null) {
          op['hostWallId'] = bestWallId;
          op['t'] = bestT;
        } else {
          warnings.add('Opening ${op['id']} could not be bound to a host wall.');
        }
      }
    }
    data['openings'] = openings;

    final electrical = ((data['electrical'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    for (final el in electrical) {
      if ((el['id'] as String?)?.trim().isEmpty ?? true) {
        el['id'] = _uuid.v4();
      }
      el['linkedSwitchIds'] ??= <String>[];
      _validatePointFields(el, 'px', 'py', 'electrical');
      if (el['type'] != 'light' && el['hostWallId'] == null) {
        final pos = Vec2(
          (el['px'] as num).toDouble(),
          (el['py'] as num).toDouble(),
        );
        String? bestWallId;
        double? bestT;
        int bestSide = 1;
        double bestDist = double.infinity;
        for (final w in walls) {
          final a = Vec2(
            (w['sx'] as num).toDouble(),
            (w['sy'] as num).toDouble(),
          );
          final b = Vec2(
            (w['ex'] as num).toDouble(),
            (w['ey'] as num).toDouble(),
          );
          final th = (w['th'] as num?)?.toDouble() ?? 15.0;
          final proj = SegmentOps.projectPointOnSegment(pos, a, b);
          final d = (pos - proj).length;
          final limit = math.max(40.0, th / 2.0 + 20.0);
          if (d <= limit && d < bestDist) {
            bestDist = d;
            bestWallId = w['id'] as String;
            bestT = SegmentOps.projectTOnSegment(pos, a, b);
            final u = (b - a).normalized;
            final norm = u.perp;
            bestSide = (pos - proj).dot(norm) >= 0 ? 1 : -1;
          }
        }
        if (bestWallId != null) {
          el['hostWallId'] = bestWallId;
          el['t'] = bestT;
          el['side'] = bestSide;
        }
      }
    }
    data['electrical'] = electrical;

    final objects = ((data['objects'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    for (final obj in objects) {
      if ((obj['id'] as String?)?.trim().isEmpty ?? true) {
        obj['id'] = _uuid.v4();
      }
      _validatePointFields(obj, 'px', 'py', 'object');
    }
    data['objects'] = objects;

    final dimensions = ((data['dimensions'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    for (final dim in dimensions) {
      if ((dim['id'] as String?)?.trim().isEmpty ?? true) {
        dim['id'] = _uuid.v4();
      }
      _validatePointFields(dim, 'sx', 'sy', 'dimension start');
      _validatePointFields(dim, 'ex', 'ey', 'dimension end');
    }
    data['dimensions'] = dimensions;

    final zones = ((data['zones'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    for (final z in zones) {
      if ((z['id'] as String?)?.trim().isEmpty ?? true) {
        z['id'] = _uuid.v4();
      }
      if (z['poly'] is! List || z['name'] is! String || z['color'] is! num) {
        throw const SchemaMigrationException('Invalid room zone payload.');
      }
      _validatePolyRing(z['poly'], 'zone poly');
      if (z['netPoly'] != null) {
        _validatePolyRing(z['netPoly'], 'zone netPoly');
      }
      if (z['holes'] != null) {
        if (z['holes'] is! List) {
          throw const SchemaMigrationException('Invalid room zone holes.');
        }
        for (final hole in z['holes'] as List) {
          _validatePolyRing(hole, 'zone hole');
        }
      }
      z['holes'] ??= <dynamic>[];
      z['boundaryWallIds'] ??= _matchBoundaryWallIds(
        (z['poly'] as List)
            .map(
              (pt) => Vec2(
                (pt[0] as num).toDouble(),
                (pt[1] as num).toDouble(),
              ),
            )
            .toList(),
        walls,
      );
      z['netPoly'] ??= z['poly'];
    }
    data['zones'] = zones;

    _normalizeSettings(data);
    data['projectId'] = (data['projectId'] as String?)?.isNotEmpty == true
        ? data['projectId']
        : _uuid.v4();
    data['modifiedAt'] ??= DateTime.now().toUtc().toIso8601String();
    data['schemaVersion'] = currentSchemaVersion;
    data['version'] = currentSchemaVersion;
  }

  static void _normalizeV6(Map<String, dynamic> data) {
    final walls = _validateAndCopyWalls(data['walls'] as List);
    for (final w in walls) {
      if ((w['id'] as String?)?.trim().isEmpty ?? true) {
        w['id'] = _uuid.v4();
      }
      w['th'] ??= w['thick'] ?? w['thickness'];
      w['layersA'] = _normalizeLegacyLayers(w['layersA']);
      w['layersB'] = _normalizeLegacyLayers(w['layersB']);
      w['status'] ??= 'existing';
      w['bulge'] = (w['bulge'] as num?)?.toDouble() ?? 0.0;
    }
    data['walls'] = walls;

    final openings = ((data['openings'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    for (final op in openings) {
      if ((op['id'] as String?)?.trim().isEmpty ?? true) {
        op['id'] = _uuid.v4();
      }
      op['status'] ??= 'existing';
      _validatePointFields(op, 'px', 'py', 'opening');
    }
    if (data.containsKey('openings')) {
      data['openings'] = openings;
    }

    final electrical = ((data['electrical'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    for (final el in electrical) {
      if ((el['id'] as String?)?.trim().isEmpty ?? true) {
        el['id'] = _uuid.v4();
      }
      el['linkedSwitchIds'] ??= <String>[];
      _validatePointFields(el, 'px', 'py', 'electrical');
    }
    if (data.containsKey('electrical')) {
      data['electrical'] = electrical;
    }

    final objects = ((data['objects'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    for (final obj in objects) {
      if ((obj['id'] as String?)?.trim().isEmpty ?? true) {
        obj['id'] = _uuid.v4();
      }
      _validatePointFields(obj, 'px', 'py', 'object');
    }
    if (data.containsKey('objects')) {
      data['objects'] = objects;
    }

    final dimensions = ((data['dimensions'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    for (final dim in dimensions) {
      if ((dim['id'] as String?)?.trim().isEmpty ?? true) {
        dim['id'] = _uuid.v4();
      }
      _validatePointFields(dim, 'sx', 'sy', 'dimension start');
      _validatePointFields(dim, 'ex', 'ey', 'dimension end');
    }
    if (data.containsKey('dimensions')) {
      data['dimensions'] = dimensions;
    }

    final zones = ((data['zones'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    for (final z in zones) {
      if ((z['id'] as String?)?.trim().isEmpty ?? true) {
        z['id'] = _uuid.v4();
      }
      if (z['poly'] is! List || z['name'] is! String || z['color'] is! num) {
        throw const SchemaMigrationException('Invalid room zone payload.');
      }
      _validatePolyRing(z['poly'], 'zone poly');
      if (z['netPoly'] != null) {
        _validatePolyRing(z['netPoly'], 'zone netPoly');
      }
      if (z['holes'] != null) {
        if (z['holes'] is! List) {
          throw const SchemaMigrationException('Invalid room zone holes.');
        }
        for (final hole in z['holes'] as List) {
          _validatePolyRing(hole, 'zone hole');
        }
      }
    }
    if (data.containsKey('zones')) {
      data['zones'] = zones;
    }

    if (data['constructives'] is List) {
      final constructives = (data['constructives'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      for (final c in constructives) {
        if ((c['id'] as String?)?.trim().isEmpty ?? true) {
          c['id'] = _uuid.v4();
        }
        c['status'] ??= 'existing';
        _validatePointFields(c, 'px', 'py', 'constructive');
      }
      data['constructives'] = constructives;
    }

    _normalizeSettings(data);
    data['schemaVersion'] = currentSchemaVersion;
    data['version'] = currentSchemaVersion;
  }

  static void _normalizeSettings(Map<String, dynamic> data) {
    final existingSettings = data['settings'] is Map
        ? Map<String, dynamic>.from(data['settings'] as Map)
        : <String, dynamic>{};

    final wallHeight =
        ((existingSettings['wallHeightMeters'] ?? data['wallHeight']) as num?)
                ?.toDouble() ??
            2.70;
    final unit =
        (existingSettings['unit'] ?? data['unit'] ?? 'millimeters') as String;

    final existingLayers = existingSettings['layers'] is Map
        ? Map<String, dynamic>.from(existingSettings['layers'] as Map)
        : <String, dynamic>{};

    final layers = <String, dynamic>{
      'showFurniture':
          existingLayers['showFurniture'] ?? data['showFurniture'] ?? true,
      'showElectrical':
          existingLayers['showElectrical'] ?? data['showElectrical'] ?? true,
      'showDimensions':
          existingLayers['showDimensions'] ?? data['showDimensions'] ?? true,
      'showZones': existingLayers['showZones'] ?? data['showZones'] ?? true,
      'showElectricalLabels': existingLayers['showElectricalLabels'] ?? true,
      'showSocketDimensions': existingLayers['showSocketDimensions'] ?? true,
      'showLightDimensions': existingLayers['showLightDimensions'] ?? true,
      'showCableRouting': existingLayers['showCableRouting'] ?? false,
      'showSwitchLinks': existingLayers['showSwitchLinks'] ?? true,
      'showPlumbing': existingLayers['showPlumbing'] ?? true,
      'showHeatedFloor': existingLayers['showHeatedFloor'] ?? true,
      'showHvac': existingLayers['showHvac'] ?? true,
    };

    final rawNorth = existingSettings['northAngleDeg'];
    final northAngleDeg =
        (rawNorth is num && rawNorth.isFinite) ? rawNorth.toDouble() : 0.0;
    final rawSun = existingSettings['sunTimeHours'];
    final sunTimeHours = (rawSun is num && rawSun.isFinite)
        ? rawSun.toDouble().clamp(7.0, 22.0)
        : 14.0;

    data['wallHeight'] = wallHeight;
    data['unit'] = unit;
    data['showFurniture'] = layers['showFurniture'];
    data['showElectrical'] = layers['showElectrical'];
    data['showDimensions'] = layers['showDimensions'];
    data['showZones'] = layers['showZones'];
    data['settings'] = {
      'wallHeightMeters': wallHeight,
      'unit': unit,
      'snap': existingSettings['snap'] ?? <String, dynamic>{},
      'layers': layers,
      if (existingSettings['phase'] != null) 'phase': existingSettings['phase'],
      'northAngleDeg': northAngleDeg,
      'sunTimeHours': sunTimeHours,
      if (existingSettings['lightGroupFilterActive'] == true)
        'lightGroupFilterActive': true,
      if (existingSettings['activeLightGroupIds'] is List)
        'activeLightGroupIds': existingSettings['activeLightGroupIds'],
      if (existingSettings['activeMoodboardId'] is String)
        'activeMoodboardId': existingSettings['activeMoodboardId'],
      if (existingSettings['electricalPanel'] is Map)
        'electricalPanel': existingSettings['electricalPanel'],
    };
  }

  static List<dynamic> _normalizeLegacyLayers(dynamic rawLayers) {
    if (rawLayers is! List) return <dynamic>[];
    const ruIdMap = <String, String>{
      'штукатурка': 'plaster',
      'гипсовая штукатурка': 'plaster',
      'клей': 'tile_adhesive',
      'плиточный клей': 'tile_adhesive',
      'плитка': 'tile',
      'керамогранит': 'tile',
      'шпатлевка': 'putty',
      'шпаклёвка': 'putty',
      'гипсокартон': 'drywall',
      'гкл': 'drywall',
    };
    return rawLayers.map((e) {
      if (e is! Map) return e;
      final m = Map<String, dynamic>.from(e);
      final rawId = (m['id'] as String?)?.trim() ?? '';
      final normalized = ruIdMap[rawId.toLowerCase()];
      if (normalized != null) {
        m['id'] = normalized;
      }
      m['thMm'] ??= m['mm'];
      return m;
    }).toList();
  }

  static List<Map<String, dynamic>> _validateAndCopyWalls(List rawWalls) {
    final out = <Map<String, dynamic>>[];
    for (final item in rawWalls) {
      final w = Map<String, dynamic>.from(item as Map);
      _validatePointFields(w, 'sx', 'sy', 'wall start');
      _validatePointFields(w, 'ex', 'ey', 'wall end');
      out.add(w);
    }
    return out;
  }

  static void _validatePointFields(
    Map<String, dynamic> map,
    String xKey,
    String yKey,
    String label,
  ) {
    final x = map[xKey];
    final y = map[yKey];
    if (x is! num || y is! num || !x.isFinite || !y.isFinite) {
      throw SchemaMigrationException(
        'Invalid numeric coordinates ($xKey, $yKey) in $label.',
      );
    }
  }

  static void _validatePolyRing(dynamic ring, String label) {
    if (ring is! List) {
      throw SchemaMigrationException('Invalid polygon ring in $label.');
    }
    for (final pt in ring) {
      if (pt is! List ||
          pt.length < 2 ||
          pt[0] is! num ||
          pt[1] is! num ||
          !(pt[0] as num).isFinite ||
          !(pt[1] as num).isFinite) {
        throw SchemaMigrationException('Invalid polygon point in $label.');
      }
    }
  }

  static List<String> _matchBoundaryWallIds(
    List<Vec2> poly,
    List<Map<String, dynamic>> walls,
  ) {
    if (poly.length < 3) return const [];
    final ids = <String>[];
    final seen = <String>{};
    for (int i = 0; i < poly.length; i++) {
      final p1 = poly[i];
      final p2 = poly[(i + 1) % poly.length];
      final mid = Vec2((p1.x + p2.x) / 2.0, (p1.y + p2.y) / 2.0);
      for (final w in walls) {
        final a = Vec2(
          (w['sx'] as num).toDouble(),
          (w['sy'] as num).toDouble(),
        );
        final b = Vec2(
          (w['ex'] as num).toDouble(),
          (w['ey'] as num).toDouble(),
        );
        if (SegmentOps.distanceToSegment(mid, a, b) <= 15.0) {
          final id = w['id'] as String;
          if (seen.add(id)) ids.add(id);
        }
      }
    }
    return ids;
  }

  static Map<String, dynamic> _deepCopyMap(Map<String, dynamic> src) {
    return src.map((k, v) {
      if (v is Map) {
        return MapEntry(k, _deepCopyMap(Map<String, dynamic>.from(v)));
      }
      if (v is List) {
        return MapEntry(k, _deepCopyList(v));
      }
      return MapEntry(k, v);
    });
  }

  static List<dynamic> _deepCopyList(List<dynamic> src) {
    return src.map((v) {
      if (v is Map) return _deepCopyMap(Map<String, dynamic>.from(v));
      if (v is List) return _deepCopyList(v);
      return v;
    }).toList();
  }
}
