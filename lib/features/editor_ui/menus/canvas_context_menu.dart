import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../app/selection_store.dart';
import '../../../core/geometry/segment_ops.dart';
import '../../../core/geometry/topology_ops.dart';
import '../../../core/geometry/vec2.dart';
import '../../../domain/commands/cad_command.dart';
import '../../../domain/commands/constructive_commands.dart';
import '../../../domain/commands/electrical_commands.dart';
import '../../../domain/commands/object_commands.dart';
import '../../../domain/commands/opening_commands.dart';
import '../../../domain/commands/topology_commands.dart';
import '../../../domain/commands/wall_commands.dart';
import '../../../domain/models/editor_enums.dart';
import '../../../domain/models/electrical_item.dart';
import '../../../domain/models/interior_object.dart';
import '../../../domain/models/wall.dart';
import '../../../domain/models/wall_opening.dart';
import '../../../engine/cad_2d/selection_hit_tester.dart';
import '../dialogs/laser_tape_wizard_dialog.dart';
import '../utils/cad_ui_helpers.dart';

Future<void> showCanvasContextMenu(
  BuildContext context, {
  required AppController controller,
  required Offset globalPos,
  required Offset worldPos,
  required CadTapHitResult hit,
  required void Function(Wall wall) onOpenWallTileStudio,
  required void Function(ElectricalItem item) onOpenElectricalDialog,
}) async {
  final doc = controller.docStore.document;
  final sel = controller.selectionStore;
  final tapVec = Vec2(worldPos.dx, worldPos.dy);

  final items = <PopupMenuEntry<String>>[];

  switch (hit) {
    case HitWallBody(:final wall):
    case HitWallDimensionBadge(:final wall):
      if (!sel.selectedWallIds.contains(wall.id)) {
        sel.selectSingle(SelectionEntityType.wall, wall.id, wallSide: 1);
      }
      items.addAll([
        const PopupMenuItem(value: 'wall_split', child: Text('Разделить стену (Split)')),
        const PopupMenuItem(value: 'wall_offset', child: Text('Параллельное смещение (1.5 м)')),
        const PopupMenuItem(value: 'wall_swap', child: Text('Отзеркалить стороны А/Б')),
        const PopupMenuItem(value: 'wall_tile', child: Text('Плитка стены...')),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'wall_status_existing', child: Text('Статус: Существующая')),
        const PopupMenuItem(value: 'wall_status_demolish', child: Text('Статус: Демонтаж (снос)')),
        const PopupMenuItem(value: 'wall_status_new', child: Text('Статус: Монтаж (новая)')),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'wall_delete', child: Text('Удалить стену')),
      ]);
      break;

    case HitOpening(:final opening):
      if (!sel.selectedOpeningIds.contains(opening.id)) {
        sel.selectSingle(SelectionEntityType.opening, opening.id);
      }
      items.addAll([
        if (opening.type == OpeningType.door)
          const PopupMenuItem(value: 'op_flip', child: Text('Сменить открывание')),
        const PopupMenuItem(value: 'op_center', child: Text('Выровнять по центру стены')),
        const PopupMenuItem(value: 'op_dup', child: Text('Дублировать')),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'op_status_existing', child: Text('Статус: Существующий')),
        const PopupMenuItem(value: 'op_status_demolish', child: Text('Статус: Демонтаж (снос)')),
        const PopupMenuItem(value: 'op_status_new', child: Text('Статус: Монтаж (новый)')),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'op_delete', child: Text('Удалить проём')),
      ]);
      break;

    case HitInteriorObject(:final object):
      if (!sel.selectedObjectIds.contains(object.id)) {
        sel.selectSingle(SelectionEntityType.interiorObject, object.id);
      }
      items.addAll([
        const PopupMenuItem(value: 'obj_snap_wall', child: Text('Прижать к стене')),
        const PopupMenuItem(value: 'obj_rot90', child: Text('Повернуть на 90°')),
        const PopupMenuItem(value: 'obj_dup', child: Text('Дублировать')),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'obj_delete', child: Text('Удалить объект')),
      ]);
      break;

    case HitElectricalItem(:final item):
    case HitElectricalDistanceBadge(:final item):
    case HitLightDistanceBadge(:final item):
      if (!sel.selectedElectricalIds.contains(item.id)) {
        sel.selectSingle(SelectionEntityType.electrical, item.id);
      }
      final multiElec = sel.selectedElectricalIds.length >= 2;
      items.addAll([
        const PopupMenuItem(value: 'el_group', child: Text('Назначить группу...')),
        if (multiElec)
          const PopupMenuItem(
            value: 'el_block71',
            child: Text('Собрать блок розеток (71 мм)'),
          ),
        if (multiElec)
          const PopupMenuItem(
            value: 'el_align_h',
            child: Text('Выровнять высоту монтажа'),
          ),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'el_delete', child: Text('Удалить электрику')),
      ]);
      break;

    case HitConstructiveElement(:final element):
      sel.selectSingle(SelectionEntityType.constructive, element.id);
      items.addAll([
        const PopupMenuItem(value: 'cons_rot90', child: Text('Повернуть на 90°')),
        const PopupMenuItem(value: 'cons_delete', child: Text('Удалить конструктив')),
      ]);
      break;

    default:
      items.addAll([
        const PopupMenuItem(value: 'canvas_redo', child: Text('Повторить действие (Ctrl+Y)')),
        const PopupMenuItem(value: 'canvas_fit', child: Text('Вписать в экран')),
        const PopupMenuItem(value: 'canvas_laser', child: Text('Лазерный обмер по часовой...')),
      ]);
      break;
  }

  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
  final overlaySize = overlay?.size ?? const Size(1280, 720);
  final choice = await showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(
      globalPos.dx,
      globalPos.dy,
      overlaySize.width - globalPos.dx,
      overlaySize.height - globalPos.dy,
    ),
    items: items,
  );

  if (choice == null || !context.mounted) return;

  switch (choice) {
    case 'wall_split':
      final Wall? splitTarget = switch (hit) {
        HitWallBody(:final wall) => wall,
        HitWallDimensionBadge(:final wall) => wall,
        _ => null,
      };
      if (splitTarget != null) {
        final w = splitTarget;
        final res = TopologyOps.tryPlanWallSplit(
          wall: w.toGeo(),
          tapWorld: tapVec,
          openings: doc.openings.map((o) => o.toGeo()).toList(),
          electrical: doc.electricalItems.map((e) => e.toGeo()).toList(),
        );
        if (res.plan != null) {
          controller.docStore.execute(
            SplitWallCommand(wallId: w.id, plan: res.plan!),
          );
        } else {
          showFloatingSnackBar(
            context,
            res.error ?? 'Невозможно разделить стену в этой точке',
            isError: true,
          );
        }
      }
      break;
    case 'wall_offset':
      final Wall? offsetTarget = switch (hit) {
        HitWallBody(:final wall) => wall,
        HitWallDimensionBadge(:final wall) => wall,
        _ => null,
      };
      if (offsetTarget != null) {
        final w = offsetTarget;
        final wDir = (w.end - w.start).normalized;
        final proj = SegmentOps.projectPointOnSegment(tapVec, w.start, w.end);
        final sign = (tapVec - proj).dot(wDir.perp) >= 0 ? 1.0 : -1.0;
        final off = TopologyOps.computeParallelOffset(
          wall: w.toGeo(),
          signedOffsetCm: sign * 150.0,
        );
        if (off != null) {
          controller.docStore.execute(
            OffsetWallCommand(
              Wall(
                off.start,
                off.end,
                thicknessCm: w.thicknessCm,
                bulgeFactor: off.bulgeFactor,
                status: RenovationStatus.newBuild,
              ),
            ),
          );
        }
      }
      break;
    case 'wall_swap':
      final w = hit is HitWallBody
          ? hit.wall
          : (hit as HitWallDimensionBadge).wall;
      controller.docStore.execute(SwapWallSidesCommand(w.id));
      break;
    case 'wall_tile':
      final w = hit is HitWallBody
          ? hit.wall
          : (hit as HitWallDimensionBadge).wall;
      onOpenWallTileStudio(w);
      break;
    case 'wall_status_existing':
      final w = hit is HitWallBody
          ? hit.wall
          : (hit as HitWallDimensionBadge).wall;
      controller.docStore.execute(
        UpdateWallPropertiesCommand(
          wallId: w.id,
          status: RenovationStatus.existing,
        ),
      );
      break;
    case 'wall_status_demolish':
      final w = hit is HitWallBody
          ? hit.wall
          : (hit as HitWallDimensionBadge).wall;
      controller.docStore.execute(
        UpdateWallPropertiesCommand(
          wallId: w.id,
          status: RenovationStatus.demolish,
        ),
      );
      break;
    case 'wall_status_new':
      final w = hit is HitWallBody
          ? hit.wall
          : (hit as HitWallDimensionBadge).wall;
      controller.docStore.execute(
        UpdateWallPropertiesCommand(
          wallId: w.id,
          status: RenovationStatus.newBuild,
        ),
      );
      break;
    case 'wall_delete':
      final w = hit is HitWallBody
          ? hit.wall
          : (hit as HitWallDimensionBadge).wall;
      controller.deleteWalls({w.id});
      break;

    case 'op_flip':
      if (hit is HitOpening) {
        controller.docStore.execute(
          UpdateOpeningCommand(
            openingId: hit.opening.id,
            flipVertical: !hit.opening.flipVertical,
          ),
        );
      }
      break;
    case 'op_center':
      if (hit is HitOpening) {
        final op = hit.opening;
        final host = op.hostWallId != null ? doc.wallById(op.hostWallId!) : null;
        if (host != null) {
          final updated = op.clone()
            ..tAlongWall = 0.5
            ..reprojectFromWall(host);
          controller.docStore.execute(
            MoveOpeningCommand(
              openingId: op.id,
              newPosition: updated.position,
              newRotation: updated.rotation,
              newDepthCm: updated.depthCm,
              newHostWallId: updated.hostWallId,
              newTAlongWall: 0.5,
            ),
          );
        }
      }
      break;
    case 'op_dup':
      if (hit is HitOpening) {
        final op = hit.opening;
        final copy = WallOpening(
          hostWallId: op.hostWallId,
          tAlongWall: ((op.tAlongWall ?? 0.5) + 0.15).clamp(0.1, 0.9),
          type: op.type,
          subtypeName: op.subtypeName,
          position: op.position + const Vec2(40, 0),
          rotation: op.rotation,
          widthMeters: op.widthMeters,
          heightMeters: op.heightMeters,
          sillHeightMeters: op.sillHeightMeters,
          depthCm: op.depthCm,
          flipHorizontal: op.flipHorizontal,
          flipVertical: op.flipVertical,
          textureId: op.textureId,
          status: op.status,
        );
        final host = op.hostWallId != null ? doc.wallById(op.hostWallId!) : null;
        if (host != null) copy.reprojectFromWall(host);
        controller.docStore.execute(AddOpeningCommand(copy));
      }
      break;
    case 'op_status_existing':
      if (hit is HitOpening) {
        controller.docStore.execute(
          UpdateOpeningCommand(
            openingId: hit.opening.id,
            status: RenovationStatus.existing,
          ),
        );
      }
      break;
    case 'op_status_demolish':
      if (hit is HitOpening) {
        controller.docStore.execute(
          UpdateOpeningCommand(
            openingId: hit.opening.id,
            status: RenovationStatus.demolish,
          ),
        );
      }
      break;
    case 'op_status_new':
      if (hit is HitOpening) {
        controller.docStore.execute(
          UpdateOpeningCommand(
            openingId: hit.opening.id,
            status: RenovationStatus.newBuild,
          ),
        );
      }
      break;
    case 'op_delete':
      if (hit is HitOpening) {
        controller.docStore.execute(DeleteOpeningsCommand({hit.opening.id}));
        sel.pruneMissing(doc);
      }
      break;

    case 'obj_snap_wall':
      controller.snapSelectedFurnitureToWall();
      break;
    case 'obj_rot90':
      if (hit is HitInteriorObject) {
        final obj = hit.object;
        controller.docStore.execute(
          TransformObjectsCommand(
            targets: {
              obj.id: (
                position: obj.position,
                rotationDeg: (obj.rotationDeg + 90.0) % 360.0,
              ),
            },
          ),
        );
      }
      break;
    case 'obj_dup':
      if (hit is HitInteriorObject) {
        final o = hit.object;
        final copy = InteriorObject(
          category: o.category,
          name: o.name,
          position: o.position + const Vec2(35, 35),
          widthMeters: o.widthMeters,
          depthMeters: o.depthMeters,
          heightMeters: o.heightMeters,
          rotationDeg: o.rotationDeg,
          textureId: o.textureId,
          model3dPath: o.model3dPath,
          previewImagePath: o.previewImagePath,
        );
        controller.docStore.execute(AddObjectCommand(copy));
        sel.selectSingle(SelectionEntityType.interiorObject, copy.id);
      }
      break;
    case 'obj_delete':
      if (hit is HitInteriorObject) {
        controller.docStore.execute(DeleteObjectsCommand({hit.object.id}));
        sel.pruneMissing(doc);
      }
      break;

    case 'el_group':
      final item = hit is HitElectricalItem
          ? hit.item
          : hit is HitElectricalDistanceBadge
              ? hit.item
              : (hit as HitLightDistanceBadge).item;
      onOpenElectricalDialog(item);
      break;
    case 'el_block71':
      if (!controller.assembleSocketBlock71Mm()) {
        showFloatingSnackBar(
          context,
          'Выберите 2–5 розеток/выключателей на одной стене',
          isError: true,
        );
      }
      break;
    case 'el_align_h':
      final elecs = sel.resolveSelectedElectrical(doc).toList();
      if (elecs.length >= 2) {
        final targetH = elecs.first.heightFromFloorMm;
        controller.docStore.execute(
          CompositeCommand(
            [
              for (final e in elecs)
                UpdateElectricalCommand(
                  itemId: e.id,
                  heightFromFloorMm: targetH,
                ),
            ],
            description: 'Выровнять высоту электрики',
          ),
        );
      }
      break;
    case 'el_delete':
      controller.deleteSelection();
      break;

    case 'cons_rot90':
      if (hit is HitConstructiveElement) {
        controller.docStore.execute(
          UpdateConstructiveCommand(
            elementId: hit.element.id,
            rotationDeg: (hit.element.rotationDeg + 90.0) % 360.0,
          ),
        );
      }
      break;
    case 'cons_delete':
      if (hit is HitConstructiveElement) {
        controller.docStore.execute(
          DeleteConstructivesCommand({hit.element.id}),
        );
        sel.pruneMissing(doc);
      }
      break;

    case 'canvas_redo':
      controller.redo();
      break;
    case 'canvas_fit':
      controller.fitPlanToScreen();
      break;
    case 'canvas_laser':
      await showLaserTapeWizardDialog(context, controller);
      break;
  }
}
