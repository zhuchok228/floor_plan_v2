import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../app/selection_store.dart';
import '../../../core/geometry/vec2.dart';
import '../../../core/units/unit_formatter.dart';
import '../../../domain/commands/constructive_commands.dart';
import '../../../domain/commands/document_commands.dart';
import '../../../domain/commands/engineering_commands.dart';
import '../../../domain/commands/object_commands.dart';
import '../../../domain/commands/opening_commands.dart';
import '../../../domain/commands/wall_commands.dart';
import '../../../domain/commands/zone_commands.dart';
import '../../../domain/models/constructive_element.dart';
import '../../../domain/models/editor_enums.dart';
import '../../../domain/models/interior_object.dart';
import '../../../services/assets/catalog_metadata.dart';
import '../../engineering/engineering_calculator.dart';
import '../dialogs/heated_floor_calculator_dialog.dart';
import '../utils/cad_ui_helpers.dart';
import '../widgets/inspector_dimension_field.dart';
import '../widgets/single_texture_preview.dart';
import 'electrical_inspector.dart';

class PropertyInspector extends StatelessWidget {
  final AppController controller;
  final void Function(int wallIndex) onOpenEditWallDialog;

  const PropertyInspector({
    super.key,
    required this.controller,
    required this.onOpenEditWallDialog,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        controller.selectionStore,
        controller.docStore,
        controller.uiStore,
      ]),
      builder: (context, _) {
        final doc = controller.docStore.document;
        final sel = controller.selectionStore;
        final selectedObject = sel.resolvePrimaryObject(doc);
        final selectedWall = sel.resolvePrimaryWall(doc);
        final selectedOpening = sel.resolvePrimaryOpening(doc);
        final editingBoundaryZone = sel.resolveEditingBoundaryZone(doc);
        final selectedDimension = sel.resolvePrimaryDimension(doc);
        final selectedElectricalItem = sel.resolvePrimaryElectrical(doc);
        final selectedConstructive = sel.resolvePrimaryConstructive(doc);
        final selectedEngineering = sel.resolvePrimaryEngineering(doc);
        final selectedHeatedFloor = sel.resolvePrimaryHeatedFloor(doc);

        if (controller.uiStore.isDraggingEntity ||
            !controller.uiStore.showPropertyInspector) {
          return const SizedBox.shrink();
        }

        if (selectedObject == null &&
            selectedWall == null &&
            selectedOpening == null &&
            editingBoundaryZone == null &&
            selectedDimension == null &&
            selectedElectricalItem == null &&
            selectedConstructive == null &&
            selectedEngineering == null &&
            selectedHeatedFloor == null) {
          return const SizedBox.shrink();
        }

        final bool isDark = controller.uiStore.isDarkTheme;
        final Color panelBg = isDark
            ? const Color(0xFF0F172A).withValues(alpha: 0.95)
            : Colors.white.withValues(alpha: 0.97);
        final Color panelBorder =
            isDark ? Colors.white24 : const Color(0xFFCBD5E1);
        final Color cardBg =
            isDark ? const Color(0xFF28282D) : const Color(0xFFF8FAFC);
        final Color cardBorder =
            isDark ? const Color(0xFF3E3E44) : const Color(0xFFE2E8F0);
        final Color innerBg =
            isDark ? const Color(0xFF1E1E22) : const Color(0xFFF1F5F9);
        final Color innerBorder =
            isDark ? const Color(0xFF4A4A52) : const Color(0xFFCBD5E1);
        final Color textCol = isDark ? Colors.white : const Color(0xFF0F172A);
        final Color subTextCol =
            isDark ? Colors.white70 : const Color(0xFF475569);
        final Color mutedCol =
            isDark ? Colors.white60 : const Color(0xFF64748B);
        final Color divCol =
            isDark ? Colors.white24 : const Color(0xFFE2E8F0);
        final mediaSize = MediaQuery.sizeOf(context);
        final bool isCompact = mediaSize.width < 640.0;
        final double panelWidth =
            isCompact ? math.min(360.0, mediaSize.width - 20.0) : 280.0;
        final EdgeInsets panelMargin = isCompact
            ? EdgeInsets.zero
            : const EdgeInsets.only(top: 10, right: 14);
        final BoxConstraints? panelConstraints = isCompact
            ? BoxConstraints(
                maxHeight: math.max(240.0, mediaSize.height * 0.62),
              )
            : null;

        if (selectedConstructive != null) {
          return Container(
            width: panelWidth,
            constraints: panelConstraints,
            margin: panelMargin,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: panelBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: panelBorder),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.view_column_rounded,
                      color: Color(0xFF8B5CF6),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        selectedConstructive.name,
                        style: TextStyle(
                          color: textCol,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close, color: subTextCol, size: 18),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => sel.clearAll(),
                    ),
                  ],
                ),
                Divider(color: divCol, height: 14),
                Text(
                  'Ширина: ${selectedConstructive.widthCm.round()} см • Глубина: ${selectedConstructive.depthCm.round()} см',
                  style: TextStyle(color: subTextCol, fontSize: 12),
                ),
                Slider(
                  value: selectedConstructive.widthCm.clamp(15.0, 400.0),
                  min: 15.0,
                  max: 400.0,
                  onChanged: (v) => controller.docStore.execute(
                    UpdateConstructiveCommand(
                      elementId: selectedConstructive.id,
                      widthCm: v,
                      mergeKey: 'cons_w_${selectedConstructive.id}',
                    ),
                  ),
                ),
                if (selectedConstructive.kind != ConstructiveKind.columnCircle)
                  Slider(
                    value: selectedConstructive.depthCm.clamp(10.0, 300.0),
                    min: 10.0,
                    max: 300.0,
                    onChanged: (v) => controller.docStore.execute(
                      UpdateConstructiveCommand(
                        elementId: selectedConstructive.id,
                        depthCm: v,
                        mergeKey: 'cons_d_${selectedConstructive.id}',
                      ),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => controller.docStore.execute(
                          UpdateConstructiveCommand(
                            elementId: selectedConstructive.id,
                            rotationDeg:
                                (selectedConstructive.rotationDeg + 90.0) %
                                    360.0,
                          ),
                        ),
                        child: const Text('Повернуть 90°', style: TextStyle(fontSize: 11)),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      color: Colors.redAccent,
                      onPressed: () {
                        controller.docStore.execute(
                          DeleteConstructivesCommand({selectedConstructive.id}),
                        );
                        sel.clearAll();
                      },
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
              ],
            ),
          ),
          );
        }

        if (selectedDimension != null) {
          final isMm = doc.unitFormat == UnitFormat.millimeters;
          final dimValStr = isMm
              ? (selectedDimension.lengthInMeters * 1000.0).round().toString()
              : selectedDimension.lengthInMeters.toStringAsFixed(2);
          return Container(
            width: panelWidth,
            constraints: panelConstraints,
            margin: panelMargin,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: panelBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: panelBorder),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.straighten_rounded,
                      color: Color(0xFF38BDF8),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Размерная линия',
                        style: TextStyle(
                          color: textCol,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close, color: subTextCol, size: 18),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => sel.clearAll(),
                    ),
                  ],
                ),
                Divider(color: divCol, height: 16),
                Text(
                  'Текущая длина: ${UnitFormatter.formatLength(selectedDimension.lengthInMeters, doc.unitFormat)}',
                  style: TextStyle(
                    color: subTextCol,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                InspectorDimensionField(
                  key: ValueKey(
                    '${selectedDimension.id}_len_${doc.unitFormat.name}',
                  ),
                  label: 'Длина (${isMm ? "мм" : "м"})',
                  value: dimValStr,
                  isDarkTheme: isDark,
                  onCommit: (v) {
                    final parsed =
                        double.tryParse(v.replaceAll(',', '.').trim());
                    if (parsed == null || parsed <= 0) return;
                    final newLenM = isMm ? (parsed / 1000.0) : parsed;
                    if (newLenM < 0.05 ||
                        (newLenM - selectedDimension.lengthInMeters).abs() <
                            1e-4) {
                      return;
                    }
                    final delta =
                        selectedDimension.end - selectedDimension.start;
                    final dist = delta.distance;
                    if (dist < 1e-4) return;
                    final dir = delta / dist;
                    final before = doc.clone();
                    selectedDimension.end =
                        selectedDimension.start + dir * (newLenM * 100.0);
                    controller.docStore.execute(
                      SnapshotCommand(
                        before: before,
                        after: doc.clone(),
                        description: 'Изменить размерную линию',
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.redAccent.withValues(alpha: 0.2),
                      foregroundColor: Colors.redAccent,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    icon: const Icon(Icons.delete_outline, size: 16),
                    label: const Text('Удалить размер (Del)'),
                    onPressed: () {
                      controller.docStore.execute(
                        BatchDeleteSelectionCommand(
                          dimensionIds: {selectedDimension.id},
                        ),
                      );
                      sel.clearAll();
                    },
                  ),
                ),
              ],
            ),
          );
        }

        return Container(
          width: panelWidth,
          constraints: panelConstraints,
          margin: panelMargin,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: panelBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: panelBorder),
            boxShadow: const [
              BoxShadow(
                color: Colors.black26,
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      selectedObject != null
                          ? Icons.chair_rounded
                          : selectedElectricalItem != null
                              ? Icons.electrical_services_rounded
                              : selectedEngineering != null
                                  ? Icons.plumbing_rounded
                                  : selectedHeatedFloor != null
                                      ? Icons.thermostat_rounded
                                      : selectedWall != null
                                          ? Icons.view_column_rounded
                                          : selectedOpening != null
                                              ? (selectedOpening.type ==
                                                      OpeningType.door
                                                  ? Icons.door_front_door
                                                  : Icons.window)
                                              : Icons.crop_square_rounded,
                      color: const Color(0xFF38BDF8),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        selectedObject != null
                            ? selectedObject.name
                            : selectedElectricalItem != null
                                ? selectedElectricalItem.name
                                : selectedEngineering != null
                                    ? selectedEngineering.name
                                    : selectedHeatedFloor != null
                                        ? selectedHeatedFloor.name
                                        : selectedWall != null
                                            ? 'Стена (${selectedWall.lengthInMeters.toStringAsFixed(2)} м)'
                                            : selectedOpening != null
                                                ? selectedOpening.subtypeName
                                                : editingBoundaryZone!.name,
                        style: TextStyle(
                          color: textCol,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close, color: subTextCol, size: 18),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => sel.clearAll(),
                    ),
                  ],
                ),
                Divider(color: divCol, height: 16),
                if (selectedObject != null) ...[
                  Text(
                    'Габариты (Ш × Г × В в метрах):',
                    style: TextStyle(color: subTextCol, fontSize: 11),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: InspectorDimensionField(
                          key: ValueKey('${selectedObject.id}_w'),
                          label: 'Ш (м)',
                          value: selectedObject.widthMeters.toStringAsFixed(2),
                          isDarkTheme: isDark,
                          onCommit: (v) {
                            final val =
                                double.tryParse(v.replaceAll(',', '.').trim());
                            if (val != null &&
                                val > 0.1 &&
                                (val - selectedObject.widthMeters).abs() >
                                    1e-4) {
                              controller.docStore.execute(
                                UpdateObjectCommand(
                                  objectId: selectedObject.id,
                                  widthMeters: val,
                                ),
                              );
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: InspectorDimensionField(
                          key: ValueKey('${selectedObject.id}_d'),
                          label: 'Г (м)',
                          value: selectedObject.depthMeters.toStringAsFixed(2),
                          isDarkTheme: isDark,
                          onCommit: (v) {
                            final val =
                                double.tryParse(v.replaceAll(',', '.').trim());
                            if (val != null &&
                                val > 0.1 &&
                                (val - selectedObject.depthMeters).abs() >
                                    1e-4) {
                              controller.docStore.execute(
                                UpdateObjectCommand(
                                  objectId: selectedObject.id,
                                  depthMeters: val,
                                ),
                              );
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: InspectorDimensionField(
                          key: ValueKey('${selectedObject.id}_h'),
                          label: 'В (м)',
                          value: selectedObject.heightMeters.toStringAsFixed(2),
                          isDarkTheme: isDark,
                          onCommit: (v) {
                            final val =
                                double.tryParse(v.replaceAll(',', '.').trim());
                            if (val != null &&
                                val > 0.1 &&
                                (val - selectedObject.heightMeters).abs() >
                                    1e-4) {
                              controller.docStore.execute(
                                UpdateObjectCommand(
                                  objectId: selectedObject.id,
                                  heightMeters: val,
                                ),
                              );
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.texture_rounded,
                                    color: Color(0xFF38BDF8),
                                    size: 16,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Материал / Текстура:',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: textCol,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (selectedObject.textureId != null) ...[
                              const SizedBox(width: 6),
                              GestureDetector(
                                onTap: () => controller.docStore.execute(
                                  UpdateObjectCommand(
                                    objectId: selectedObject.id,
                                    textureId: null,
                                    updateTextureId: true,
                                  ),
                                ),
                                child: const Text(
                                  'Сбросить',
                                  style: TextStyle(
                                    color: Colors.redAccent,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),
                        InkWell(
                          onTap: () => controller.uiStore
                              .setActiveDockFlyout(ActiveDockFlyout.textures),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: innerBg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: innerBorder),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(6),
                                    color: isDark
                                        ? const Color(0xFF334155)
                                        : const Color(0xFFE2E8F0),
                                    border: Border.all(color: panelBorder),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Builder(
                                    builder: (_) {
                                      final texId = selectedObject.textureId;
                                      if (texId == null) {
                                        return Icon(
                                          Icons.style_outlined,
                                          color: mutedCol,
                                          size: 18,
                                        );
                                      }
                                      controller.assetCatalog
                                          .ensureThumbnailLoaded(texId);
                                      return ListenableBuilder(
                                        listenable: controller.assetCatalog,
                                        builder: (_, _) {
                                          final img = controller.assetCatalog
                                                  .getThumbnailIfLoaded(
                                                      texId) ??
                                              controller.assetCatalog
                                                  .getFullResIfLoaded(texId);
                                          if (img == null) {
                                            return Icon(
                                              Icons.style_outlined,
                                              color: mutedCol,
                                              size: 18,
                                            );
                                          }
                                          return CustomPaint(
                                            painter:
                                                SingleTexturePreviewPainter(
                                              image: img,
                                            ),
                                          );
                                        },
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        selectedObject.textureId != null
                                            ? (kTextureItemDisplayNamesRu[
                                                    selectedObject.textureId!
                                                        .split('/')
                                                        .last] ??
                                                kTextureItemDisplayNamesRu[
                                                    selectedObject.textureId!
                                                        .split('/')
                                                        .last
                                                        .replaceAll(
                                                            '.jpg', '')] ??
                                                selectedObject.textureId!
                                                    .split('/')
                                                    .last)
                                            : 'Базовый цвет (нажмите для выбора)',
                                        style: TextStyle(
                                          color:
                                              selectedObject.textureId != null
                                                  ? textCol
                                                  : mutedCol,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        selectedObject.textureId != null
                                            ? 'Нажмите, чтобы сменить'
                                            : 'Дерево, кожа, ткань, металл',
                                        style: const TextStyle(
                                          color: Color(0xFF38BDF8),
                                          fontSize: 10,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: mutedCol,
                                  size: 18,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Поворот:',
                        style: TextStyle(color: subTextCol, fontSize: 11),
                      ),
                      Text(
                        '${selectedObject.rotationDeg.round()}°',
                        style: const TextStyle(
                          color: Color(0xFF38BDF8),
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: _buildQuickRotateBtn(
                          isDark,
                          selectedObject,
                          '-90°',
                          -90,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: _buildQuickRotateBtn(
                          isDark,
                          selectedObject,
                          '-45°',
                          -45,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: _buildQuickRotateBtn(
                          isDark,
                          selectedObject,
                          '+45°',
                          45,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: _buildQuickRotateBtn(
                          isDark,
                          selectedObject,
                          '+90°',
                          90,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: textCol,
                            side: BorderSide(
                              color: isDark
                                  ? Colors.white38
                                  : const Color(0xFFCBD5E1),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                          onPressed: () {
                            final copy = InteriorObject(
                              category: selectedObject.category,
                              name: selectedObject.name,
                              position:
                                  selectedObject.position + const Vec2(30, 30),
                              widthMeters: selectedObject.widthMeters,
                              depthMeters: selectedObject.depthMeters,
                              heightMeters: selectedObject.heightMeters,
                              rotationDeg: selectedObject.rotationDeg,
                              textureId: selectedObject.textureId,
                              model3dPath: selectedObject.model3dPath,
                              previewImagePath:
                                  selectedObject.previewImagePath,
                            );
                            controller.docStore.execute(AddObjectCommand(copy));
                            sel.selectSingle(
                              SelectionEntityType.interiorObject,
                              copy.id,
                            );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 15),
                          label: const Text(
                            'Копия',
                            style: TextStyle(fontSize: 11),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.redAccent,
                            side: const BorderSide(color: Colors.redAccent),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                          onPressed: () {
                            controller.docStore.execute(
                              DeleteObjectsCommand({selectedObject.id}),
                            );
                            sel.clearAll(keepBoundaryZone: true);
                          },
                          icon: const Icon(Icons.delete_outline, size: 15),
                          label: const Text(
                            'Удалить',
                            style: TextStyle(fontSize: 11),
                          ),
                        ),
                      ),
                    ],
                  ),
                ] else if (selectedElectricalItem != null) ...[
                  ElectricalInspectorContent(
                    controller: controller,
                    item: selectedElectricalItem,
                  ),
                ] else if (selectedEngineering != null) ...[
                  Text(
                    'Система: ${switch (selectedEngineering.system) {
                      EngineeringSystem.plumbing => 'ВК / Сантехника',
                      EngineeringSystem.heatedFloor => 'Тёплый пол',
                      EngineeringSystem.hvac => 'ОВиК / Климат',
                    }}',
                    style: TextStyle(color: subTextCol, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  InspectorDimensionField(
                    key: ValueKey('eng_name_${selectedEngineering.id}'),
                    label: 'Название',
                    value: selectedEngineering.name,
                    isDarkTheme: isDark,
                    keyboardType: TextInputType.text,
                    onCommit: (val) {
                      final trimmed = val.trim();
                      if (trimmed.isNotEmpty &&
                          trimmed != selectedEngineering.name) {
                        controller.docStore.execute(
                          UpdateEngineeringItemCommand(
                            itemId: selectedEngineering.id,
                            name: trimmed,
                          ),
                        );
                      }
                    },
                  ),
                  if (selectedEngineering.endPosition != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Длина трассы: ${UnitFormatter.formatLength(selectedEngineering.lengthMeters, doc.unitFormat)} · Ø${selectedEngineering.diameterMm.round()} мм',
                      style: TextStyle(color: textCol, fontSize: 12),
                    ),
                  ],
                  if (selectedEngineering.kind ==
                      EngineeringKind.pipeDrain50) ...[
                    const SizedBox(height: 8),
                    InspectorDimensionField(
                      key: const ValueKey('eng_inspector_slope'),
                      label: 'Уклон (см/м, норма 2.0–3.0)',
                      value:
                          selectedEngineering.slopeCmPerM.toStringAsFixed(1),
                      isDarkTheme: isDark,
                      onCommit: (val) {
                        final parsed = double.tryParse(
                          val.replaceAll(',', '.').trim(),
                        );
                        if (parsed != null && parsed >= 0.0 && parsed <= 20.0) {
                          controller.docStore.execute(
                            UpdateEngineeringItemCommand(
                              itemId: selectedEngineering.id,
                              slopeCmPerM: parsed,
                            ),
                          );
                        }
                      },
                    ),
                    const SizedBox(height: 4),
                    Text(
                      selectedEngineering.slopeCmPerM >= 2.0 &&
                              selectedEngineering.slopeCmPerM <= 3.0
                          ? 'Уклон в норме (2.0–3.0 см/м)'
                          : 'Вне нормы (рекомендуется 2.0–3.0 см/м)',
                      style: TextStyle(
                        fontSize: 11,
                        color: selectedEngineering.slopeCmPerM >= 2.0 &&
                                selectedEngineering.slopeCmPerM <= 3.0
                            ? const Color(0xFF22C55E)
                            : const Color(0xFFF59E0B),
                      ),
                    ),
                  ],
                  if (selectedEngineering.kind == EngineeringKind.towelRail ||
                      selectedEngineering.kind == EngineeringKind.radiator ||
                      selectedEngineering.kind == EngineeringKind.splitIndoor ||
                      selectedEngineering.kind ==
                          EngineeringKind.splitOutdoor) ...[
                    const SizedBox(height: 8),
                    InspectorDimensionField(
                      key: const ValueKey('eng_inspector_power'),
                      label: 'Мощность (Вт)',
                      value: selectedEngineering.powerWatts.round().toString(),
                      isDarkTheme: isDark,
                      onCommit: (val) {
                        final parsed = double.tryParse(
                          val.replaceAll(',', '.').trim(),
                        );
                        if (parsed != null &&
                            parsed >= 0.0 &&
                            parsed <= 50000.0) {
                          controller.docStore.execute(
                            UpdateEngineeringItemCommand(
                              itemId: selectedEngineering.id,
                              powerWatts: parsed,
                            ),
                          );
                        }
                      },
                    ),
                  ],
                  if (selectedEngineering.kind ==
                      EngineeringKind.manifold) ...[
                    const SizedBox(height: 8),
                    InspectorDimensionField(
                      key: const ValueKey('eng_inspector_outlets'),
                      label: 'Количество выводов',
                      value: selectedEngineering.manifoldOutlets.toString(),
                      isDarkTheme: isDark,
                      onCommit: (val) {
                        final parsed = int.tryParse(val.trim());
                        if (parsed != null && parsed >= 1 && parsed <= 24) {
                          controller.docStore.execute(
                            UpdateEngineeringItemCommand(
                              itemId: selectedEngineering.id,
                              manifoldOutlets: parsed,
                            ),
                          );
                        }
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      key: const ValueKey('eng_inspector_delete_btn'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                        side: const BorderSide(color: Colors.redAccent),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                      onPressed: () {
                        controller.docStore.execute(
                          DeleteEngineeringItemsCommand(
                            {selectedEngineering.id},
                          ),
                        );
                        sel.clearAll(keepBoundaryZone: true);
                      },
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: const Text('Удалить элемент'),
                    ),
                  ),
                ] else if (selectedHeatedFloor != null) ...[
                  Builder(builder: (context) {
                    final calc = EngineeringCalculator.calculateHeatedFloor(
                        selectedHeatedFloor);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        buildAdaptiveKvRow(
                          label: 'Активная площадь:',
                          value: '${calc.activeAreaSqM.toStringAsFixed(2)} м²',
                          labelColor: subTextCol,
                          valueColor: textCol,
                        ),
                        buildAdaptiveKvRow(
                          label: 'Шаг и труба:',
                          value:
                              '${selectedHeatedFloor.pipeSpacingMm.round()} мм · Ø${selectedHeatedFloor.pipeDiameterMm}',
                          labelColor: subTextCol,
                          valueColor: textCol,
                        ),
                        buildAdaptiveKvRow(
                          label: 'Длина трубы:',
                          value:
                              '${calc.totalPipeM.toStringAsFixed(1)} м (${calc.loops} × ${calc.loopLengthM.toStringAsFixed(0)} м)',
                          labelColor: subTextCol,
                          valueColor: const Color(0xFFF97316),
                        ),
                        buildAdaptiveKvRow(
                          label: 'Потери давления:',
                          value: '${calc.pressureDropKpa.toStringAsFixed(1)} кПа',
                          labelColor: subTextCol,
                          valueColor: calc.pressureDropKpa > 25.0
                              ? Colors.redAccent
                              : textCol,
                        ),
                        buildAdaptiveKvRow(
                          label: 'Бухты (${selectedHeatedFloor.coilLengthM.round()} м):',
                          value: calc.coilPlan.isEnough
                              ? 'нужно ${calc.coilPlan.requiredCoilCount} шт. (ост. ${calc.coilPlan.totalLeftoverM.toStringAsFixed(0)} м)'
                              : 'нужно ${calc.coilPlan.requiredCoilCount} шт. (не хв. ${calc.coilPlan.missingCoils})',
                          labelColor: subTextCol,
                          valueColor: calc.coilPlan.isEnough
                              ? const Color(0xFF10B981)
                              : Colors.amber,
                        ),
                      ],
                    );
                  }),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFF97316),
                        side: BorderSide(
                          color: const Color(0xFFF97316).withValues(alpha: 0.5),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                      onPressed: () {
                        showHeatedFloorCalculatorDialog(
                          context,
                          controller,
                          initialZone: selectedHeatedFloor,
                        );
                      },
                      icon: const Icon(Icons.calculate_outlined, size: 16),
                      label: const Text('Калькулятор трубы и бухт'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  InspectorDimensionField(
                    key: ValueKey('hf_name_${selectedHeatedFloor.id}'),
                    label: 'Название контура',
                    value: selectedHeatedFloor.name,
                    isDarkTheme: isDark,
                    keyboardType: TextInputType.text,
                    onCommit: (val) {
                      final trimmed = val.trim();
                      if (trimmed.isNotEmpty &&
                          trimmed != selectedHeatedFloor.name) {
                        controller.docStore.execute(
                          UpdateHeatedFloorZoneCommand(
                            zoneId: selectedHeatedFloor.id,
                            name: trimmed,
                          ),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      key: const ValueKey('hf_inspector_delete_btn'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                        side: const BorderSide(color: Colors.redAccent),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                      onPressed: () {
                        controller.docStore.execute(
                          DeleteHeatedFloorZonesCommand(
                            {selectedHeatedFloor.id},
                          ),
                        );
                        sel.clearAll(keepBoundaryZone: true);
                      },
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: const Text('Удалить контур'),
                    ),
                  ),
                ] else if (selectedWall != null) ...[
                  Text(
                    'Длина стены: ${UnitFormatter.formatLength(selectedWall.lengthInMeters, doc.unitFormat)}',
                    style: TextStyle(
                      color: textCol,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Внутренний размер: ${UnitFormatter.formatLength(calcWallInternalLength(selectedWall, doc.walls), doc.unitFormat)}',
                    style: const TextStyle(
                      color: Color(0xFF38BDF8),
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.layers_rounded,
                                    color: Color(0xFFF59E0B),
                                    size: 16,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Слои отделки (пирог):',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: textCol,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '+${(selectedWall.totalLayersThicknessCm * 10).round()} мм',
                              style: const TextStyle(
                                color: Color(0xFF38BDF8),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Фактическая толщина: ${(selectedWall.totalEffectiveThicknessCm * 10).round()} мм (основа: ${UnitFormatter.formatCm(selectedWall.thicknessCm, doc.unitFormat)})',
                          style: TextStyle(color: subTextCol, fontSize: 10.5),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            onPressed: () {
                              final idx = doc.walls.indexOf(selectedWall);
                              if (idx != -1) onOpenEditWallDialog(idx);
                            },
                            icon: const Icon(Icons.edit_road, size: 15),
                            label: const Text(
                              'Настроить слои (пирог)',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Толщина перегородки:',
                    style: TextStyle(color: subTextCol, fontSize: 11),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.wallpaper_rounded,
                                    color: Color(0xFF38BDF8),
                                    size: 16,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Материал стены:',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: textCol,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (selectedWall.textureSideA != null ||
                                selectedWall.textureSideB != null) ...[
                              const SizedBox(width: 6),
                              GestureDetector(
                                onTap: () => controller.docStore.execute(
                                  UpdateWallPropertiesCommand(
                                    wallId: selectedWall.id,
                                    textureSideA: null,
                                    updateTextureSideA: true,
                                    textureSideB: null,
                                    updateTextureSideB: true,
                                  ),
                                ),
                                child: const Text(
                                  'Сбросить',
                                  style: TextStyle(
                                    color: Colors.redAccent,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),
                        InkWell(
                          onTap: () => controller.uiStore
                              .setActiveDockFlyout(ActiveDockFlyout.textures),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: innerBg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: innerBorder),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(6),
                                    color: isDark
                                        ? const Color(0xFF334155)
                                        : const Color(0xFFE2E8F0),
                                    border: Border.all(color: panelBorder),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Builder(
                                    builder: (_) {
                                      final texId = selectedWall.textureSideA ??
                                          selectedWall.textureSideB;
                                      if (texId == null) {
                                        return Icon(
                                          Icons.format_paint_outlined,
                                          color: mutedCol,
                                          size: 18,
                                        );
                                      }
                                      controller.assetCatalog
                                          .ensureThumbnailLoaded(texId);
                                      return ListenableBuilder(
                                        listenable: controller.assetCatalog,
                                        builder: (_, _) {
                                          final img = controller.assetCatalog
                                                  .getThumbnailIfLoaded(
                                                      texId) ??
                                              controller.assetCatalog
                                                  .getFullResIfLoaded(texId);
                                          if (img == null) {
                                            return Icon(
                                              Icons.format_paint_outlined,
                                              color: mutedCol,
                                              size: 18,
                                            );
                                          }
                                          return CustomPaint(
                                            painter:
                                                SingleTexturePreviewPainter(
                                              image: img,
                                            ),
                                          );
                                        },
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    (selectedWall.textureSideA ??
                                                selectedWall.textureSideB) !=
                                            null
                                        ? (kTextureItemDisplayNamesRu[
                                                (selectedWall.textureSideA ??
                                                        selectedWall
                                                            .textureSideB)!
                                                    .split('/')
                                                    .last] ??
                                            'Текстура применена')
                                        : 'Выбрать материал (кирпич, бетон, штукатурка)',
                                    style: TextStyle(
                                      color: (selectedWall.textureSideA ??
                                                  selectedWall.textureSideB) !=
                                              null
                                          ? textCol
                                          : mutedCol,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: mutedCol,
                                  size: 18,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [10.0, 15.0, 20.0, 25.0, 38.0].map((th) {
                      final isSel = (selectedWall.thicknessCm - th).abs() < 1;
                      return ChoiceChip(
                        label: Text(
                          '${th.round()} см',
                          style: const TextStyle(fontSize: 11),
                        ),
                        selected: isSel,
                        onSelected: (_) => controller.docStore.execute(
                          UpdateWallPropertiesCommand(
                            wallId: selectedWall.id,
                            thicknessCm: th,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                        side: const BorderSide(color: Colors.redAccent),
                      ),
                      onPressed: () =>
                          controller.deleteWalls({selectedWall.id}),
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: const Text('Удалить стену'),
                    ),
                  ),
                ] else if (selectedOpening != null) ...[
                  Text(
                    'Тип: ${selectedOpening.type == OpeningType.door ? "Дверь" : "Окно"}',
                    style: TextStyle(
                      color: textCol,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Ширина проема:',
                        style: TextStyle(color: subTextCol, fontSize: 11),
                      ),
                      Text(
                        '${(selectedOpening.widthMeters * 100).round()} см',
                        style: const TextStyle(
                          color: Color(0xFF38BDF8),
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: selectedOpening.widthMeters.clamp(0.3, 4.0),
                    min: 0.3,
                    max: 4.0,
                    divisions: 37,
                    activeColor: const Color(0xFF38BDF8),
                    onChanged: (v) {
                      controller.docStore.execute(
                        UpdateOpeningCommand(
                          openingId: selectedOpening.id,
                          widthMeters: v,
                          mergeKey: 'opening_width_${selectedOpening.id}',
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Статус (этап ремонта):',
                    style: TextStyle(color: subTextCol, fontSize: 11),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final entry in const [
                        (status: RenovationStatus.existing, label: 'Сущ.'),
                        (status: RenovationStatus.demolish, label: 'Снос'),
                        (status: RenovationStatus.newBuild, label: 'Монтаж'),
                      ])
                        ChoiceChip(
                          label: Text(
                            entry.label,
                            style: const TextStyle(fontSize: 11),
                          ),
                          selected: selectedOpening.status == entry.status,
                          onSelected: (_) => controller.docStore.execute(
                            UpdateOpeningCommand(
                              openingId: selectedOpening.id,
                              status: entry.status,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                        side: const BorderSide(color: Colors.redAccent),
                      ),
                      onPressed: () {
                        controller.docStore.execute(
                          DeleteOpeningsCommand({selectedOpening.id}),
                        );
                        sel.clearAll(keepBoundaryZone: true);
                      },
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: const Text('Удалить проем'),
                    ),
                  ),
                ] else if (editingBoundaryZone != null) ...[
                  Text(
                    'Потолок и плинтус (${editingBoundaryZone.areaSqM.toStringAsFixed(2)} м²):',
                    style: TextStyle(
                      color: subTextCol,
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final entry in const [
                        (type: CeilingFinishType.none, label: 'Нет'),
                        (type: CeilingFinishType.paint, label: 'Покраска'),
                        (type: CeilingFinishType.stretch, label: 'Натяжной'),
                        (type: CeilingFinishType.drywall, label: 'ГКЛ'),
                      ])
                        ChoiceChip(
                          label: Text(
                            entry.label,
                            style: const TextStyle(fontSize: 11),
                          ),
                          selected: editingBoundaryZone.ceilingType == entry.type,
                          onSelected: (_) => controller.docStore.execute(
                            UpdateZoneCommand(
                              zoneId: editingBoundaryZone.id,
                              ceilingType: entry.type,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: InspectorDimensionField(
                          key: ValueKey('${editingBoundaryZone.id}_curtain'),
                          label: 'Ниша штор (м)',
                          value: editingBoundaryZone.curtainNicheLengthM
                              .toStringAsFixed(2),
                          isDarkTheme: isDark,
                          onCommit: (v) {
                            final val =
                                double.tryParse(v.replaceAll(',', '.').trim());
                            if (val != null &&
                                val >= 0 &&
                                (val - editingBoundaryZone.curtainNicheLengthM)
                                        .abs() >
                                    1e-4) {
                              controller.docStore.execute(
                                UpdateZoneCommand(
                                  zoneId: editingBoundaryZone.id,
                                  curtainNicheLengthM: val,
                                ),
                              );
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: InspectorDimensionField(
                          key: ValueKey('${editingBoundaryZone.id}_spots'),
                          label: 'Споты (шт)',
                          value: editingBoundaryZone.ceilingSpotsCutouts
                              .toString(),
                          isDarkTheme: isDark,
                          onCommit: (v) {
                            final val = int.tryParse(v.trim());
                            if (val != null &&
                                val >= 0 &&
                                val !=
                                    editingBoundaryZone.ceilingSpotsCutouts) {
                              controller.docStore.execute(
                                UpdateZoneCommand(
                                  zoneId: editingBoundaryZone.id,
                                  ceilingSpotsCutouts: val,
                                ),
                              );
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  InspectorDimensionField(
                    key: ValueKey('${editingBoundaryZone.id}_skirting_h'),
                    label: 'Высота плинтуса (см)',
                    value: editingBoundaryZone.skirtingHeightCm
                        .toStringAsFixed(1),
                    isDarkTheme: isDark,
                    onCommit: (v) {
                      final val =
                          double.tryParse(v.replaceAll(',', '.').trim());
                      if (val != null &&
                          val >= 0 &&
                          (val - editingBoundaryZone.skirtingHeightCm).abs() >
                              1e-4) {
                        controller.docStore.execute(
                          UpdateZoneCommand(
                            zoneId: editingBoundaryZone.id,
                            skirtingHeightCm: val,
                          ),
                        );
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildQuickRotateBtn(
    bool isDark,
    InteriorObject obj,
    String label,
    double deltaDeg,
  ) {
    return InkWell(
      onTap: () {
        double next = (obj.rotationDeg + deltaDeg) % 360.0;
        if (next < 0) next += 360.0;
        controller.docStore.execute(
          TransformObjectsCommand(
            targets: {
              obj.id: (position: obj.position, rotationDeg: next),
            },
          ),
        );
      },
      borderRadius: BorderRadius.circular(6),
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        decoration: BoxDecoration(
          color: isDark ? Colors.white12 : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          style: TextStyle(
            color: isDark ? Colors.white : const Color(0xFF0F172A),
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
