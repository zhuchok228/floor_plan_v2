/// Pure-Dart architectural & interior moodboard presets (zero Flutter/dart:ui).
class StyleMoodboard {
  final String id;
  final String nameRu;
  final String subtitle;
  final int accentColorArgb;
  final int secondaryColorArgb;
  final int zoneColorArgb;
  final String floorTextureId;
  final String wallTextureId;
  final String accentWallTextureId;
  final String wetZoneTileTextureId;
  final String furnitureTextureId;

  const StyleMoodboard({
    required this.id,
    required this.nameRu,
    required this.subtitle,
    required this.accentColorArgb,
    required this.secondaryColorArgb,
    required this.zoneColorArgb,
    required this.floorTextureId,
    required this.wallTextureId,
    required this.accentWallTextureId,
    required this.wetZoneTileTextureId,
    required this.furnitureTextureId,
  });
}

const List<StyleMoodboard> kStyleMoodboards = [
  StyleMoodboard(
    id: 'scandi',
    nameRu: 'Сканди светлый',
    subtitle: 'Выбеленный дуб, белая матовая краска и шалфей',
    accentColorArgb: 0xFF10B981,
    secondaryColorArgb: 0xFFE2E8F0,
    zoneColorArgb: 0xFF0D9488,
    floorTextureId: 'assets/textures/laminate/laminate_quickstep_oak_bleached.jpg',
    wallTextureId: 'assets/textures/paint/paint_tikkurila_white_scandi.jpg',
    accentWallTextureId: 'assets/textures/paint/paint_tikkurila_sage_green.jpg',
    wetZoneTileTextureId: 'assets/textures/tile/tile_subway_white_bevel.jpg',
    furnitureTextureId: 'assets/textures/wood/wood_plywood_light.jpg',
  ),
  StyleMoodboard(
    id: 'warm_minimalism',
    nameRu: 'Тёплый минимализм',
    subtitle: 'Микроцемент, тёплый кашемир и натуральный дуб',
    accentColorArgb: 0xFFD97706,
    secondaryColorArgb: 0xFFF5F5F4,
    zoneColorArgb: 0xFFB45309,
    floorTextureId: 'assets/textures/laminate/laminate_quickstep_oak_natural.jpg',
    wallTextureId: 'assets/textures/paint/paint_dulux_warm_cashmere.jpg',
    accentWallTextureId: 'assets/textures/paint/plaster_microcement_warm_grey.jpg',
    wetZoneTileTextureId: 'assets/textures/tile/tile_gray_large_format.jpg',
    furnitureTextureId: 'assets/textures/wood/wood_oak_countertop.jpg',
  ),
  StyleMoodboard(
    id: 'loft_concrete',
    nameRu: 'Лофт бетон',
    subtitle: 'Шлифованный бетон, белый кирпич и графит',
    accentColorArgb: 0xFFF59E0B,
    secondaryColorArgb: 0xFF334155,
    zoneColorArgb: 0xFF475569,
    floorTextureId: 'assets/textures/concrete/concrete_polished_floor.jpg',
    wallTextureId: 'assets/textures/brick_stone/brick_loft_white.jpg',
    accentWallTextureId: 'assets/textures/concrete/concrete_wall_loft.jpg',
    wetZoneTileTextureId: 'assets/textures/tile/tile_italon_loft_grey_cement.jpg',
    furnitureTextureId: 'assets/textures/leather/leather_natural_brown.jpg',
  ),
  StyleMoodboard(
    id: 'japandi',
    nameRu: 'Джапанди',
    subtitle: 'Ясень сканди, светлое дерево, фактура льна и терраццо',
    accentColorArgb: 0xFF92400E,
    secondaryColorArgb: 0xFFFEF3C7,
    zoneColorArgb: 0xFFD97706,
    floorTextureId: 'assets/textures/parquet/parquet_coswick_ash_nordic.jpg',
    wallTextureId: 'assets/textures/paint/plaster_microcement_warm_grey.jpg',
    accentWallTextureId: 'assets/textures/wood/wood_plywood_light.jpg',
    wetZoneTileTextureId: 'assets/textures/tile/tile_terrazzo_design.jpg',
    furnitureTextureId: 'assets/textures/wood/wood_oak_countertop.jpg',
  ),
  StyleMoodboard(
    id: 'neoclassic',
    nameRu: 'Неоклассика',
    subtitle: 'Французская ёлочка, шёлковая штукатурка и мрамор Каррара',
    accentColorArgb: 0xFF8B5CF6,
    secondaryColorArgb: 0xFFF8FAFC,
    zoneColorArgb: 0xFF6366F1,
    floorTextureId: 'assets/textures/parquet/parquet_chevron_french_oak.jpg',
    wallTextureId: 'assets/textures/paint/plaster_venetian_pearl_silk.jpg',
    accentWallTextureId: 'assets/textures/wallpaper/wallpaper_erismann_plaster_warm.jpg',
    wetZoneTileTextureId: 'assets/textures/marble/marble_white_carrara.jpg',
    furnitureTextureId: 'assets/textures/leather/leather_white_sofa.jpg',
  ),
  StyleMoodboard(
    id: 'mediterranean',
    nameRu: 'Средиземноморский',
    subtitle: 'Рустикальный дуб, фактурная штукатурка и пэчворк',
    accentColorArgb: 0xFF0EA5E9,
    secondaryColorArgb: 0xFFE0F2FE,
    zoneColorArgb: 0xFF0284C7,
    floorTextureId: 'assets/textures/parquet/parquet_oak_rustic_wide.jpg',
    wallTextureId: 'assets/textures/concrete/plaster_white_textured.jpg',
    accentWallTextureId: 'assets/textures/brick_stone/stone_decorative_block.jpg',
    wetZoneTileTextureId: 'assets/textures/tile/tile_patchwork_vintage_portugal.jpg',
    furnitureTextureId: 'assets/textures/wood/wood_decking_terrace.jpg',
  ),
  StyleMoodboard(
    id: 'art_deco',
    nameRu: 'Арт-деко',
    subtitle: 'Версальский паркет, золото и мрамор Calacatta / Marquina',
    accentColorArgb: 0xFFEAB308,
    secondaryColorArgb: 0xFF1E293B,
    zoneColorArgb: 0xFFCA8A04,
    floorTextureId: 'assets/textures/parquet/parquet_modular_versailles.jpg',
    wallTextureId: 'assets/textures/wallpaper/wallpaper_stenova_artdeco_gold.jpg',
    accentWallTextureId: 'assets/textures/tile/tile_kerama_marazzi_marquina_nero.jpg',
    wetZoneTileTextureId: 'assets/textures/tile/tile_kerama_marazzi_calacatta_gold.jpg',
    furnitureTextureId: 'assets/textures/leather/leather_eco_premium.jpg',
  ),
];

StyleMoodboard? findStyleMoodboardById(String? id) {
  if (id == null || id.isEmpty) return null;
  for (final m in kStyleMoodboards) {
    if (m.id == id) return m;
  }
  return null;
}
