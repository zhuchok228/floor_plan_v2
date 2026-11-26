import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../app/ui_interop.dart';
import '../../../core/geometry/segment_ops.dart';
import '../../../domain/commands/cad_command.dart';
import '../../../domain/commands/opening_commands.dart';
import '../../../domain/models/editor_enums.dart';
import '../../../domain/models/wall.dart';
import '../utils/cad_ui_helpers.dart';
import 'dialog_controller_scope.dart';
import 'dialog_validators.dart';

void showEditOpeningDialog(
  BuildContext context,
  AppController controller,
  int index,
) {
  final doc = controller.docStore.document;
  if (index < 0 || index >= doc.openings.length) return;
  final op = doc.openings[index];
  final formKey = GlobalKey<FormState>();

  Wall? hostWall = op.hostWallId != null ? doc.wallById(op.hostWallId!) : null;
  if (hostWall == null) {
    for (final w in doc.walls) {
      if ((projectPointOnSegment(
                op.position.toOffset,
                w.start.toOffset,
                w.end.toOffset,
              ) -
              op.position.toOffset)
          .distance <
          5.0) {
        hostWall = w;
        break;
      }
    }
  }

  double tempRot = (op.rotation * 180 / math.pi) % 360;
  final String? tempTex = op.textureId;
  bool tempFlipH = op.flipHorizontal;
  bool tempFlipV = op.flipVertical;
  RenovationStatus tempStatus = op.status;

  double currentCenterM = 0;
  String initialStartText = '';
  String initialEndText = '';

  if (hostWall != null) {
    currentCenterM = (op.position - hostWall.start).distance / 100.0;
    final double oStart = currentCenterM - op.widthMeters / 2;
    final double oEnd =
        hostWall.lengthInMeters - currentCenterM - op.widthMeters / 2;
    initialStartText = math.max(0.0, oStart).toStringAsFixed(2);
    initialEndText = math.max(0.0, oEnd).toStringAsFixed(2);
  }

  bool startEdited = false;
  bool endEdited = false;

  showDialog(
    context: context,
    builder: (context) => DialogControllerScope(
      createControllers: () => [
        TextEditingController(text: op.widthMeters.toStringAsFixed(2)),
        TextEditingController(text: op.heightMeters.toStringAsFixed(2)),
        TextEditingController(text: op.sillHeightMeters.toStringAsFixed(2)),
        TextEditingController(text: initialStartText),
        TextEditingController(text: initialEndText),
      ],
      builder: (context, ctrls) {
        final wCtrl = ctrls[0];
        final hCtrl = ctrls[1];
        final sillCtrl = ctrls[2];
        final offsetStartCtrl = ctrls[3];
        final offsetEndCtrl = ctrls[4];
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text(
              op.type == OpeningType.door
                  ? 'Настройка двери'
                  : 'Настройка окна',
            ),
            content: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: wCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Ширина (м)',
                              border: OutlineInputBorder(),
                            ),
                            validator: validateOpeningWidthM,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: hCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: op.type == OpeningType.window
                                  ? 'Высота окна (м)'
                                  : 'Высота двери (м)',
                              border: const OutlineInputBorder(),
                            ),
                            validator: validateOpeningHeightM,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: sillCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: op.type == OpeningType.window
                            ? 'Высота от пола (подоконник, м)'
                            : 'Высота порога от пола (м)',
                        border: const OutlineInputBorder(),
                      ),
                      validator: validateSillHeightM,
                    ),
                    if (hostWall != null) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Точные отступы от углов стены:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: offsetStartCtrl,
                              decoration: const InputDecoration(
                                labelText: 'От 1-го угла (м)',
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (_) {
                                startEdited = true;
                                endEdited = false;
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: offsetEndCtrl,
                              decoration: const InputDecoration(
                                labelText: 'От 2-го угла (м)',
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (_) {
                                endEdited = true;
                                startEdited = false;
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    Slider(
                      value: tempRot < 0 ? tempRot + 360 : tempRot,
                      min: 0,
                      max: 360,
                      divisions: 72,
                      onChanged: (v) => setDialogState(() => tempRot = v),
                    ),
                    if (op.type == OpeningType.door)
                      Wrap(
                        spacing: 8,
                        children: [
                          FilterChip(
                            label: const Text('Петли слева/справа'),
                            selected: tempFlipH,
                            onSelected: (v) =>
                                setDialogState(() => tempFlipH = v),
                          ),
                          FilterChip(
                            label: const Text('Внутрь/наружу'),
                            selected: tempFlipV,
                            onSelected: (v) =>
                                setDialogState(() => tempFlipV = v),
                          ),
                        ],
                      ),
                    const SizedBox(height: 10),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Статус (этап ремонта):',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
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
                            label: Text(entry.label),
                            selected: tempStatus == entry.status,
                            onSelected: (_) => setDialogState(
                              () => tempStatus = entry.status,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  controller.docStore.execute(DeleteOpeningsCommand({op.id}));
                  controller.selectionStore.clearAll(keepBoundaryZone: true);
                  Navigator.pop(context);
                },
                child: const Text(
                  'Удалить (Del)',
                  style: TextStyle(color: Colors.red),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () {
                  if (!(formKey.currentState?.validate() ?? false)) return;
                  final nw =
                      double.parse(wCtrl.text.replaceAll(',', '.').trim());
                  final nh =
                      double.parse(hCtrl.text.replaceAll(',', '.').trim());
                  final nsill =
                      double.parse(sillCtrl.text.replaceAll(',', '.').trim());

                  var newPos = op.position;
                  var newHostWallId = op.hostWallId;
                  var newTAlongWall = op.tAlongWall;
                  if (hostWall != null) {
                    double finalCenterM = currentCenterM;
                    if (startEdited) {
                      final startV = double.tryParse(
                            offsetStartCtrl.text.replaceAll(',', '.'),
                          ) ??
                          (currentCenterM - nw / 2);
                      finalCenterM = startV + nw / 2;
                    } else if (endEdited) {
                      final endV = double.tryParse(
                            offsetEndCtrl.text.replaceAll(',', '.'),
                          ) ??
                          (hostWall.lengthInMeters - currentCenterM - nw / 2);
                      finalCenterM = hostWall.lengthInMeters - endV - nw / 2;
                    }
                    final wallVec = hostWall.end - hostWall.start;
                    if (wallVec.distance > 0) {
                      final dir = wallVec / wallVec.distance;
                      newPos = hostWall.start + dir * (finalCenterM * 100.0);
                      newHostWallId = hostWall.id;
                      newTAlongWall = SegmentOps.projectTOnSegment(
                        newPos,
                        hostWall.start,
                        hostWall.end,
                      );
                    }
                  }

                  controller.docStore.execute(
                    CompositeCommand(
                      [
                        UpdateOpeningCommand(
                          openingId: op.id,
                          widthMeters: nw,
                          heightMeters: nh,
                          sillHeightMeters: nsill,
                          flipHorizontal: tempFlipH,
                          flipVertical: tempFlipV,
                          textureId: tempTex,
                          updateTextureId: true,
                          status: tempStatus,
                        ),
                        MoveOpeningCommand(
                          openingId: op.id,
                          newPosition: newPos,
                          newRotation: tempRot * math.pi / 180.0,
                          newDepthCm: hostWall?.thicknessCm ?? op.depthCm,
                          newHostWallId: newHostWallId,
                          newTAlongWall: newTAlongWall,
                        ),
                      ],
                      description: 'Изменить параметры проема',
                    ),
                  );
                  Navigator.pop(context);
                },
                child: const Text('Сохранить'),
              ),
            ],
          ),
        );
      },
    ),
  );
}
