import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../app/selection_store.dart';
import '../../../app/ui_interop.dart';
import '../../../domain/commands/block_commands.dart';
import '../../../domain/commands/object_commands.dart';
import '../../../domain/models/editor_enums.dart';
import '../../../domain/models/interior_object.dart';
import '../../../domain/presets/furniture_presets.dart';
import '../dialogs/kitchen_configurator_dialog.dart';
import '../utils/cad_ui_helpers.dart';

class FurnitureFlyout extends StatelessWidget {
  final AppController controller;

  const FurnitureFlyout({
    super.key,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        controller.uiStore,
        controller.assetCatalog,
        controller.docStore,
      ]),
      builder: (context, _) {
        final isDark = controller.uiStore.isDarkTheme;
        final activeCat = controller.uiStore.activeFurnitureFlyoutCategory;
        final models = controller.assetCatalog.models;
        final textures = controller.assetCatalog.textures;
        final customBlocks = controller.docStore.document.customBlocks;
        final List<String> allCats = [
          'Все',
          'Мои сборки',
          ...kModelCategoryNamesRu.values,
        ];

        final userModels = activeCat == 'Мои сборки'
            ? const <dynamic>[]
            : (activeCat == 'Все'
                ? models
                : models.where((m) => m.categoryRu == activeCat).toList());
        final builtIn = activeCat == 'Мои сборки'
            ? const <dynamic>[]
            : (activeCat == 'Все'
                ? kBuiltInFurniturePresets
                : kBuiltInFurniturePresets
                    .where((p) => p.category == activeCat)
                    .toList());

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.chair_outlined,
                  color: Color(0xFF0D99FF),
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Каталог 3D мебели',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ),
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
                  value: allCats.contains(activeCat) ? activeCat : 'Все',
                  isExpanded: true,
                  dropdownColor:
                      isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  icon: const Icon(
                    Icons.arrow_drop_down_rounded,
                    size: 24,
                    color: Color(0xFF0D99FF),
                  ),
                  items: allCats.map((cat) {
                    final userCount = cat == 'Все'
                        ? models.length
                        : (cat == 'Мои сборки'
                            ? 0
                            : models.where((m) => m.categoryRu == cat).length);
                    final builtinCount = cat == 'Все'
                        ? kBuiltInFurniturePresets.length
                        : (cat == 'Мои сборки'
                            ? customBlocks.length
                            : kBuiltInFurniturePresets
                                .where((p) => p.category == cat)
                                .length);
                    final total = userCount + builtinCount;
                    return DropdownMenuItem<String>(
                      value: cat,
                      child: Row(
                        children: [
                          Icon(
                            cat == 'Все'
                                ? Icons.weekend_rounded
                                : Icons.chair_rounded,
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
                              '$total',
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
                      controller.uiStore.setActiveFurnitureCategory(newCat);
                    }
                  },
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const ValueKey('open_smart_kitchen_btn'),
                  onPressed: () {
                    controller.uiStore
                        .setActiveDockFlyout(ActiveDockFlyout.none);
                    showKitchenConfiguratorDialog(context, controller);
                  },
                  icon: const Icon(Icons.kitchen_outlined, size: 16),
                  label: const Text(
                    'Умный конструктор кухни (L / U / Линейная)',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
            Divider(
              color: isDark ? Colors.white24 : const Color(0xFFE2E8F0),
              height: 10,
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  if (activeCat == 'Все' || activeCat == 'Мои сборки')
                    ...customBlocks.map(
                      (blk) => Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0D99FF).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: const Color(0xFF0D99FF).withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.widgets_outlined,
                              color: Color(0xFF0D99FF),
                              size: 22,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: InkWell(
                                onTap: () {
                                  controller.insertCustomBlock(blk);
                                  controller.uiStore
                                      .setActiveDockFlyout(ActiveDockFlyout.none);
                                  showFloatingSnackBar(
                                    context,
                                    'Вставлена сборка «${blk.name}»',
                                  );
                                },
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      blk.name,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12.5,
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87,
                                      ),
                                    ),
                                    Text(
                                      'Мои сборки • ${blk.totalItemsCount} элем.',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: isDark
                                            ? Colors.white60
                                            : Colors.black54,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.delete_outline,
                                size: 17,
                                color: Colors.redAccent,
                              ),
                              onPressed: () => controller.docStore.execute(
                                DeleteCustomBlockCommand(blk.id),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ...userModels.map(
                    (m) => InkWell(
                      onTap: () {
                        controller.meshLoader.getOrLoadMesh(m.modelAssetPath);
                        final worldPos = (Offset(
                                  MediaQuery.of(context).size.width / 2,
                                  MediaQuery.of(context).size.height / 2,
                                ) -
                                controller.viewportStore.canvasOffset) /
                            controller.viewportStore.canvasScale;
                        final newObj = InteriorObject(
                          category: m.categoryRu,
                          name: m.name,
                          position: worldPos.toVec2,
                          widthMeters: m.defaultWidthM,
                          depthMeters: m.defaultDepthM,
                          heightMeters: m.defaultHeightM,
                          model3dPath: m.modelAssetPath,
                          previewImagePath: m.previewImagePath,
                        );
                        controller.docStore.execute(AddObjectCommand(newObj));
                        controller.selectionStore.selectSingle(
                          SelectionEntityType.interiorObject,
                          newObj.id,
                        );
                        controller.uiStore.setSelectedTool(EditorTool.overview);
                        controller.uiStore
                            .setActiveDockFlyout(ActiveDockFlyout.none);
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.04)
                              : Colors.black.withValues(alpha: 0.03),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isDark ? Colors.white12 : Colors.black12,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: const Color(0xFF0D99FF)
                                    .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Icon(
                                Icons.view_in_ar_rounded,
                                color: Color(0xFF0D99FF),
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.name,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12.5,
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black87,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${m.defaultWidthM.toStringAsFixed(2)} × ${m.defaultDepthM.toStringAsFixed(2)} × ${m.defaultHeightM.toStringAsFixed(2)} м',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: isDark
                                          ? Colors.white60
                                          : Colors.black54,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.add_circle_outline,
                              size: 20,
                              color: Color(0xFF0D99FF),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  ...builtIn.map(
                    (item) => InkWell(
                      onTap: () {
                        final worldPos = (Offset(
                                  MediaQuery.of(context).size.width / 2,
                                  MediaQuery.of(context).size.height / 2,
                                ) -
                                controller.viewportStore.canvasOffset) /
                            controller.viewportStore.canvasScale;
                        final newObj = InteriorObject(
                          category: item.category,
                          name: item.name,
                          position: worldPos.toVec2,
                          widthMeters: item.widthM,
                          depthMeters: item.depthM,
                          heightMeters: item.heightM,
                          textureId:
                              textures.isNotEmpty ? textures.first.id : null,
                        );
                        controller.docStore.execute(AddObjectCommand(newObj));
                        controller.selectionStore.selectSingle(
                          SelectionEntityType.interiorObject,
                          newObj.id,
                        );
                        controller.uiStore.setSelectedTool(EditorTool.overview);
                        controller.uiStore
                            .setActiveDockFlyout(ActiveDockFlyout.none);
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.04)
                              : Colors.black.withValues(alpha: 0.03),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isDark ? Colors.white12 : Colors.black12,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981)
                                    .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Icon(
                                Icons.chair_outlined,
                                color: Color(0xFF10B981),
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.name,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12.5,
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black87,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${item.widthM.toStringAsFixed(2)} × ${item.depthM.toStringAsFixed(2)} × ${item.heightM.toStringAsFixed(2)} м',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: isDark
                                          ? Colors.white60
                                          : Colors.black54,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.add_circle_outline,
                              size: 20,
                              color: Color(0xFF10B981),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
