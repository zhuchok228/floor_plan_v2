import 'dart:ui';

import '../core/geometry/vec2.dart';
import '../domain/models/room_zone.dart';
import '../domain/models/tile_layout_config.dart';
import '../domain/models/wall_layer.dart';

extension Vec2UiInterop on Vec2 {
  Offset get toOffset => Offset(x, y);
}

extension OffsetVec2Interop on Offset {
  Vec2 get toVec2 => Vec2(dx, dy);
}

extension WallLayerColorInterop on WallLayer {
  Color get color => Color(colorArgb);
  set color(Color c) => colorArgb = c.toARGB32();
}

extension RoomZoneColorInterop on RoomZone {
  Color get color => Color(colorArgb);
  set color(Color c) => colorArgb = c.toARGB32();
}

extension TileLayoutConfigColorInterop on TileLayoutConfig {
  Color get jointColor => Color(jointColorArgb);
  set jointColor(Color c) => jointColorArgb = c.toARGB32();
}
