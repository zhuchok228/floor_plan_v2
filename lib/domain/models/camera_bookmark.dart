import 'package:uuid/uuid.dart';

class CameraBookmark {
  static const Uuid _uuid = Uuid();

  final String id;
  String name;
  double yaw;
  double pitch;
  double zoom;
  double panX;
  double panY;
  bool isWalkthrough;
  double fpPosX;
  double fpPosY;
  double fpEyeHeightM;
  double fpYaw;
  double fpPitch;

  CameraBookmark({
    String? id,
    required this.name,
    required this.yaw,
    required this.pitch,
    required this.zoom,
    this.panX = 0.0,
    this.panY = 0.0,
    this.isWalkthrough = false,
    this.fpPosX = 200.0,
    this.fpPosY = 200.0,
    this.fpEyeHeightM = 1.65,
    this.fpYaw = 0.0,
    this.fpPitch = 0.0,
  }) : id = (id != null && id.isNotEmpty) ? id : _uuid.v4();

  CameraBookmark clone() => CameraBookmark(
        id: id,
        name: name,
        yaw: yaw,
        pitch: pitch,
        zoom: zoom,
        panX: panX,
        panY: panY,
        isWalkthrough: isWalkthrough,
        fpPosX: fpPosX,
        fpPosY: fpPosY,
        fpEyeHeightM: fpEyeHeightM,
        fpYaw: fpYaw,
        fpPitch: fpPitch,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'yaw': yaw,
        'pitch': pitch,
        'zoom': zoom,
        'panX': panX,
        'panY': panY,
        'isWalkthrough': isWalkthrough,
        'fpPosX': fpPosX,
        'fpPosY': fpPosY,
        'fpEyeHeightM': fpEyeHeightM,
        'fpYaw': fpYaw,
        'fpPitch': fpPitch,
      };

  factory CameraBookmark.fromJson(Map<String, dynamic> m) => CameraBookmark(
        id: m['id'] as String?,
        name: m['name'] as String? ?? 'Ракурс',
        yaw: (m['yaw'] as num?)?.toDouble() ?? -0.65,
        pitch: (m['pitch'] as num?)?.toDouble() ?? 0.72,
        zoom: (m['zoom'] as num?)?.toDouble() ?? 0.95,
        panX: (m['panX'] as num?)?.toDouble() ?? 0.0,
        panY: (m['panY'] as num?)?.toDouble() ?? 0.0,
        isWalkthrough: m['isWalkthrough'] as bool? ?? false,
        fpPosX: (m['fpPosX'] as num?)?.toDouble() ?? 200.0,
        fpPosY: (m['fpPosY'] as num?)?.toDouble() ?? 200.0,
        fpEyeHeightM: (m['fpEyeHeightM'] as num?)?.toDouble() ?? 1.65,
        fpYaw: (m['fpYaw'] as num?)?.toDouble() ?? 0.0,
        fpPitch: (m['fpPitch'] as num?)?.toDouble() ?? 0.0,
      );
}
