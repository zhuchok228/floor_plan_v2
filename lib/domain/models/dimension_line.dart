import 'package:uuid/uuid.dart';
import '../../core/geometry/vec2.dart';

class CustomDimensionLine {
  static const Uuid _uuid = Uuid();

  final String id;
  Vec2 start;
  Vec2 end;
  double offsetPx;
  String? hostWallId;
  String? startAnchorId;
  String? endAnchorId;
  double? startT;
  double? endT;

  CustomDimensionLine(
    this.start,
    this.end, {
    String? id,
    this.offsetPx = 25.0,
    this.hostWallId,
    this.startAnchorId,
    this.endAnchorId,
    this.startT,
    this.endT,
  }) : id = (id != null && id.isNotEmpty) ? id : _uuid.v4();

  double get lengthInMeters => (end - start).distance / 100.0;

  CustomDimensionLine clone() => CustomDimensionLine(
        start,
        end,
        id: id,
        offsetPx: offsetPx,
        hostWallId: hostWallId,
        startAnchorId: startAnchorId,
        endAnchorId: endAnchorId,
        startT: startT,
        endT: endT,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'sx': start.x,
        'sy': start.y,
        'ex': end.x,
        'ey': end.y,
        'off': offsetPx,
        'hostWallId': hostWallId,
        'startAnchorId': startAnchorId,
        'endAnchorId': endAnchorId,
        'startT': startT,
        'endT': endT,
      };

  factory CustomDimensionLine.fromJson(Map<String, dynamic> m) =>
      CustomDimensionLine(
        Vec2((m['sx'] as num).toDouble(), (m['sy'] as num).toDouble()),
        Vec2((m['ex'] as num).toDouble(), (m['ey'] as num).toDouble()),
        id: m['id'] as String?,
        offsetPx: (m['off'] as num?)?.toDouble() ?? 25.0,
        hostWallId: m['hostWallId'] as String?,
        startAnchorId: m['startAnchorId'] as String?,
        endAnchorId: m['endAnchorId'] as String?,
        startT: (m['startT'] as num?)?.toDouble(),
        endT: (m['endT'] as num?)?.toDouble(),
      );
}
