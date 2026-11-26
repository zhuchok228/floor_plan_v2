import 'dart:convert';
import 'dart:typed_data';
import '../../core/geometry/vec2.dart';

class UnderlayConfig {
  String? base64Bytes;
  String sourceLabel;
  double opacity;
  double rotationDeg;
  double scaleCmPerPx;
  Vec2 offsetWorld;
  bool locked;
  bool highContrastBw;
  bool visible;

  UnderlayConfig({
    this.base64Bytes,
    this.sourceLabel = '',
    this.opacity = 0.45,
    this.rotationDeg = 0.0,
    this.scaleCmPerPx = 1.0,
    this.offsetWorld = Vec2.zero,
    this.locked = false,
    this.highContrastBw = false,
    this.visible = true,
  });

  bool get hasImage => base64Bytes != null && base64Bytes!.isNotEmpty;

  String get cacheKey =>
      hasImage ? '${base64Bytes!.length}_${base64Bytes!.hashCode}' : '';

  Uint8List? decodeBytes() => hasImage ? base64Decode(base64Bytes!) : null;

  UnderlayConfig clone() => UnderlayConfig(
        base64Bytes: base64Bytes,
        sourceLabel: sourceLabel,
        opacity: opacity,
        rotationDeg: rotationDeg,
        scaleCmPerPx: scaleCmPerPx,
        offsetWorld: offsetWorld,
        locked: locked,
        highContrastBw: highContrastBw,
        visible: visible,
      );

  Map<String, dynamic> toJson() => {
        if (base64Bytes != null) 'b64': base64Bytes,
        'label': sourceLabel,
        'opacity': opacity,
        'rot': rotationDeg,
        'scale': scaleCmPerPx,
        'ox': offsetWorld.x,
        'oy': offsetWorld.y,
        'locked': locked,
        'bw': highContrastBw,
        'vis': visible,
      };

  factory UnderlayConfig.fromJson(Map<String, dynamic> m) => UnderlayConfig(
        base64Bytes: m['b64'] as String?,
        sourceLabel: m['label'] as String? ?? '',
        opacity:
            ((m['opacity'] as num?)?.toDouble() ?? 0.45).clamp(0.05, 1.0),
        rotationDeg: (m['rot'] as num?)?.toDouble() ?? 0.0,
        scaleCmPerPx:
            ((m['scale'] as num?)?.toDouble() ?? 1.0).clamp(0.001, 500.0),
        offsetWorld: Vec2(
          (m['ox'] as num?)?.toDouble() ?? 0.0,
          (m['oy'] as num?)?.toDouble() ?? 0.0,
        ),
        locked: m['locked'] as bool? ?? false,
        highContrastBw: m['bw'] as bool? ?? false,
        visible: m['vis'] as bool? ?? true,
      );
}
