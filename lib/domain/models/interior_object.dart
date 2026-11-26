import 'package:uuid/uuid.dart';
import '../../core/geometry/geo_dtos.dart';
import '../../core/geometry/vec2.dart';

class InteriorObject {
  static const Uuid _uuid = Uuid();

  final String id;
  String category;
  String name;
  Vec2 position;
  double widthMeters;
  double depthMeters;
  double heightMeters;
  double rotationDeg;
  String? textureId;
  String? model3dPath;
  String? previewImagePath;

  InteriorObject({
    String? id,
    required this.category,
    required this.name,
    required this.position,
    required this.widthMeters,
    required this.depthMeters,
    this.heightMeters = 0.85,
    this.rotationDeg = 0.0,
    this.textureId,
    this.model3dPath,
    this.previewImagePath,
  }) : id = (id != null && id.isNotEmpty) ? id : _uuid.v4();

  FurnitureGeo toGeo() => FurnitureGeo(
        id: id,
        position: position,
        widthMeters: widthMeters,
        depthMeters: depthMeters,
        rotationDeg: rotationDeg,
        name: name,
        category: category,
        heightMeters: heightMeters,
      );

  InteriorObject clone() => InteriorObject(
        id: id,
        category: category,
        name: name,
        position: position,
        widthMeters: widthMeters,
        depthMeters: depthMeters,
        heightMeters: heightMeters,
        rotationDeg: rotationDeg,
        textureId: textureId,
        model3dPath: model3dPath,
        previewImagePath: previewImagePath,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'cat': category,
        'name': name,
        'px': position.x,
        'py': position.y,
        'w': widthMeters,
        'd': depthMeters,
        'h': heightMeters,
        'rot': rotationDeg,
        'tex': textureId,
        'mdl': model3dPath,
        'prv': previewImagePath,
      };

  factory InteriorObject.fromJson(Map<String, dynamic> m) => InteriorObject(
        id: m['id'] as String?,
        category: m['cat'] as String? ?? 'Мебель',
        name: m['name'] as String? ?? 'Объект',
        position: Vec2(
          (m['px'] as num).toDouble(),
          (m['py'] as num).toDouble(),
        ),
        widthMeters: (m['w'] as num?)?.toDouble() ?? 1.0,
        depthMeters: (m['d'] as num?)?.toDouble() ?? 1.0,
        heightMeters: (m['h'] as num?)?.toDouble() ?? 0.85,
        rotationDeg: (m['rot'] as num?)?.toDouble() ?? 0.0,
        textureId: m['tex'] as String?,
        model3dPath: m['mdl'] as String?,
        previewImagePath: m['prv'] as String?,
      );
}
