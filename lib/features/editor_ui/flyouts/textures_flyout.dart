import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../domain/commands/cad_command.dart';
import '../../../domain/commands/object_commands.dart';
import '../../../domain/commands/opening_commands.dart';
import '../../../domain/commands/wall_commands.dart';
import '../../../domain/commands/zone_commands.dart';
import '../../../domain/models/editor_enums.dart';
import '../../../services/assets/catalog_metadata.dart';
import '../widgets/single_texture_preview.dart';

class TexturesFlyout extends StatelessWidget {
  final AppController controller;

  const TexturesFlyout({
    super.key,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        controller.uiStore,
        controller.selectionStore,
        controller.assetCatalog,
      ]),
      builder: (_, _) {
        final isDark = controller.uiStore.isDarkTheme;
        final doc = controller.docStore.document;
        final catalog = controller.assetCatalog.textures;
        final activeCat = controller.uiStore.activeTextureFlyoutCategory;
        final categories = ['Все', ...catalog.map((t) => t.category).toSet()];
        final filtered = activeCat == 'Все'
            ? catalog
            : catalog.where((t) => t.category == activeCat).toList();

        final selObj = controller.selectionStore.resolvePrimaryObject(doc);
        final selWall = controller.selectionStore.resolvePrimaryWall(doc);
        final selZone =
            controller.selectionStore.resolveEditingBoundaryZone(doc);
        final selOpening = controller.selectionStore.resolvePrimaryOpening(doc);

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.texture_rounded,
                  color: Color(0xFF0D99FF),
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Каталог текстур',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (selObj != null || selWall != null || selZone != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0D99FF).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      selObj != null
                          ? 'Объект'
                          : (selWall != null ? 'Стена' : 'Зона'),
                      style: const TextStyle(
                        fontSize: 10,
                        color: Color(0xFF0D99FF),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                const SizedBox(width: 6),
                IconButton(
                  icon: Icon(
                    Icons.close,
                    size: 18,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () => controller.uiStore
                      .setActiveDockFlyout(ActiveDockFlyout.none),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Container(
              height: 38,
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF1E293B)
                    : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
                ),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: categories.contains(activeCat) ? activeCat : 'Все',
                  isExpanded: true,
                  dropdownColor:
                      isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  icon: const Icon(
                    Icons.arrow_drop_down_rounded,
                    size: 24,
                    color: Color(0xFF0D99FF),
                  ),
                  items: categories.map((cat) {
                    final count = cat == 'Все'
                        ? catalog.length
                        : catalog.where((t) => t.category == cat).length;
                    return DropdownMenuItem<String>(
                      value: cat,
                      child: Row(
                        children: [
                          Icon(
                            cat == 'Все'
                                ? Icons.category_rounded
                                : Icons.folder_open_rounded,
                            size: 16,
                            color: const Color(0xFF0D99FF),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              cat,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: cat == activeCat
                                    ? FontWeight.bold
                                    : FontWeight.w500,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: (isDark ? Colors.white : Colors.black)
                                  .withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$count',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: isDark ? Colors.white70 : Colors.black54,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                  onChanged: (newCat) {
                    if (newCat != null) {
                      controller.uiStore.setActiveTextureCategory(newCat);
                    }
                  },
                ),
              ),
            ),
            Divider(
              color: isDark ? Colors.white24 : const Color(0xFFE2E8F0),
              height: 10,
            ),
            Expanded(
              child: GridView.builder(
                padding: EdgeInsets.zero,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 6,
                  mainAxisSpacing: 6,
                  childAspectRatio: 1.1,
                ),
                itemCount: filtered.length,
                itemBuilder: (ctx, idx) {
                  final tex = filtered[idx];
                  final displayName =
                      kTextureItemDisplayNamesRu[tex.id] ?? tex.name;
                  controller.assetCatalog.ensureThumbnailLoaded(tex.id);
                  return InkWell(
                    onTap: () {
                      controller.assetCatalog.ensureFullResLoaded(tex.id);
                      if (selObj != null) {
                        controller.docStore.execute(
                          UpdateObjectCommand(
                            objectId: selObj.id,
                            textureId: tex.id,
                            updateTextureId: true,
                          ),
                        );
                      } else if (selWall != null) {
                        controller.docStore.execute(
                          UpdateWallPropertiesCommand(
                            wallId: selWall.id,
                            textureSideA: tex.id,
                            updateTextureSideA: true,
                            textureSideB: tex.id,
                            updateTextureSideB: true,
                          ),
                        );
                      } else if (selZone != null) {
                        controller.docStore.execute(
                          UpdateZoneCommand(
                            zoneId: selZone.id,
                            textureId: tex.id,
                            updateTextureId: true,
                          ),
                        );
                      } else if (selOpening != null) {
                        controller.docStore.execute(
                          UpdateOpeningCommand(
                            openingId: selOpening.id,
                            textureId: tex.id,
                            updateTextureId: true,
                          ),
                        );
                      } else if (doc.zones.isNotEmpty) {
                        controller.docStore.execute(
                          CompositeCommand(
                            [
                              for (final z in doc.zones)
                                UpdateZoneCommand(
                                  zoneId: z.id,
                                  textureId: tex.id,
                                  updateTextureId: true,
                                ),
                            ],
                            description: 'Применить текстуру пола',
                          ),
                        );
                      }
                      controller.uiStore
                          .setActiveDockFlyout(ActiveDockFlyout.none);
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isDark ? Colors.white24 : Colors.black12,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ListenableBuilder(
                            listenable: controller.assetCatalog,
                            builder: (_, _) {
                              final img = controller.assetCatalog
                                      .getThumbnailIfLoaded(tex.id) ??
                                  controller.assetCatalog
                                      .getFullResIfLoaded(tex.id);
                              if (img == null) {
                                return Container(
                                  color: Colors.grey.shade800,
                                  child: const Center(
                                    child: Icon(
                                      Icons.texture_rounded,
                                      size: 22,
                                      color: Colors.white38,
                                    ),
                                  ),
                                );
                              }
                              return CustomPaint(
                                painter: SingleTexturePreviewPainter(image: img),
                              );
                            },
                          ),
                          Container(
                            alignment: Alignment.bottomCenter,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2,
                            ),
                            color: Colors.black54,
                            child: Text(
                              displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
