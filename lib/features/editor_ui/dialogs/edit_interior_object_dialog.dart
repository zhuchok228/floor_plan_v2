import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../core/geometry/vec2.dart';
import '../../../domain/commands/object_commands.dart';
import '../utils/cad_ui_helpers.dart';
import 'dialog_controller_scope.dart';
import 'dialog_validators.dart';

void showEditInteriorObjectDialog(
  BuildContext context,
  AppController controller,
  int index,
) {
  final doc = controller.docStore.document;
  if (index < 0 || index >= doc.objects.length) return;
  final obj = doc.objects[index];
  double tempRot = obj.rotationDeg;
  String? tempTex = obj.textureId;
  String? tempModel = obj.model3dPath;

  final wallDists = computeFurnitureWallDistances(obj, doc.walls);
  String? editedWallSide;
  final formKey = GlobalKey<FormState>();
  final textures = controller.assetCatalog.textures;
  final models = controller.assetCatalog.models;

  double? parseNonNeg(String raw) {
    final v = double.tryParse(raw.replaceAll(',', '.').trim());
    if (v == null || !v.isFinite) return null;
    return math.max(0.0, v);
  }

  showDialog(
    context: context,
    builder: (context) => DialogControllerScope(
      createControllers: () => [
        TextEditingController(text: obj.name),
        TextEditingController(text: obj.widthMeters.toStringAsFixed(2)),
        TextEditingController(text: obj.depthMeters.toStringAsFixed(2)),
        TextEditingController(text: obj.heightMeters.toStringAsFixed(2)),
        TextEditingController(
          text: wallDists.leftDistM?.toStringAsFixed(2) ?? '',
        ),
        TextEditingController(
          text: wallDists.rightDistM?.toStringAsFixed(2) ?? '',
        ),
        TextEditingController(
          text: wallDists.topDistM?.toStringAsFixed(2) ?? '',
        ),
        TextEditingController(
          text: wallDists.bottomDistM?.toStringAsFixed(2) ?? '',
        ),
      ],
      builder: (context, ctrls) {
        final nameCtrl = ctrls[0];
        final wCtrl = ctrls[1];
        final dCtrl = ctrls[2];
        final hCtrl = ctrls[3];
        final leftDistCtrl = ctrls[4];
        final rightDistCtrl = ctrls[5];
        final topDistCtrl = ctrls[6];
        final bottomDistCtrl = ctrls[7];
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            insetPadding: adaptiveDialogInsetPadding(context),
            title: const Text('Параметры мебели и отступы от стен'),
            content: SizedBox(
              width: adaptiveDialogWidth(context, 460),
              child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Название',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: wCtrl,
                            validator: validateObjectDimensionM,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Ширина (м)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: dCtrl,
                            validator: validateObjectDimensionM,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Глубина (м)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: hCtrl,
                            validator: validateObjectDimensionM,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Высота (м)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Точное расстояние до ближайших стен (м):',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5,
                        color: Color(0xFF059669),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: leftDistCtrl,
                            enabled: wallDists.leftWallPt != null,
                            decoration: InputDecoration(
                              labelText: wallDists.leftWallPt != null
                                  ? 'От стены слева (м)'
                                  : 'Слева нет стены',
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) => editedWallSide = 'left',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: rightDistCtrl,
                            enabled: wallDists.rightWallPt != null,
                            decoration: InputDecoration(
                              labelText: wallDists.rightWallPt != null
                                  ? 'От стены справа (м)'
                                  : 'Справа нет стены',
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) => editedWallSide = 'right',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: topDistCtrl,
                            enabled: wallDists.topWallPt != null,
                            decoration: InputDecoration(
                              labelText: wallDists.topWallPt != null
                                  ? 'От стены сверху (м)'
                                  : 'Сверху нет стены',
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) => editedWallSide = 'top',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: bottomDistCtrl,
                            enabled: wallDists.bottomWallPt != null,
                            decoration: InputDecoration(
                              labelText: wallDists.bottomWallPt != null
                                  ? 'От стены снизу (м)'
                                  : 'Снизу нет стены',
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) => editedWallSide = 'bottom',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Поворот: ${tempRot.round()}° (или клавиша R)',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    Slider(
                      value: tempRot.clamp(0.0, 360.0),
                      min: 0,
                      max: 360,
                      divisions: 72,
                      onChanged: (v) => setDialogState(() => tempRot = v),
                    ),
                    DropdownButtonFormField<String?>(
                      initialValue: tempModel,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        labelText: 'Привязанная 3D-модель (assets/models/)',
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text(
                            'Процедурная 3D-мебель по категории',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        ...models.map(
                          (m) => DropdownMenuItem(
                            value: m.modelAssetPath,
                            child: Text(
                              '${m.categoryRu}: ${m.name} (.${m.extension})',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      ],
                      onChanged: (v) => setDialogState(() => tempModel = v),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String?>(
                      initialValue: tempTex,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        labelText: 'Текстура материала',
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text(
                            'Базовый цвет',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        ...textures.map(
                          (t) => DropdownMenuItem(
                            value: t.id,
                            child: Text(
                              '${t.category} - ${t.name}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      ],
                      onChanged: (v) => setDialogState(() => tempTex = v),
                    ),
                  ],
                ),
              ),
            ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  controller.docStore.execute(DeleteObjectsCommand({obj.id}));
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
                  final parsedW =
                      double.parse(wCtrl.text.replaceAll(',', '.').trim());
                  final parsedD =
                      double.parse(dCtrl.text.replaceAll(',', '.').trim());
                  final parsedH =
                      double.parse(hCtrl.text.replaceAll(',', '.').trim());

                  // M3 Caveat #2 fix: clamp parsed wall-distance inputs >= 0.0
                  final newLeft = parseNonNeg(leftDistCtrl.text);
                  final newRight = parseNonNeg(rightDistCtrl.text);
                  final newTop = parseNonNeg(topDistCtrl.text);
                  final newBottom = parseNonNeg(bottomDistCtrl.text);

                  double newX = obj.position.x;
                  double newY = obj.position.y;

                  if (editedWallSide == 'left' &&
                      newLeft != null &&
                      wallDists.leftWallPt != null) {
                    newX = wallDists.leftWallPt!.x +
                        newLeft * 100.0 +
                        wallDists.halfExtentXCm;
                  } else if (editedWallSide == 'right' &&
                      newRight != null &&
                      wallDists.rightWallPt != null) {
                    newX = wallDists.rightWallPt!.x -
                        newRight * 100.0 -
                        wallDists.halfExtentXCm;
                  } else if (newLeft != null &&
                      wallDists.leftWallPt != null &&
                      (newLeft - (wallDists.leftDistM ?? 0)).abs() > 0.005) {
                    newX = wallDists.leftWallPt!.x +
                        newLeft * 100.0 +
                        wallDists.halfExtentXCm;
                  } else if (newRight != null &&
                      wallDists.rightWallPt != null &&
                      (newRight - (wallDists.rightDistM ?? 0)).abs() > 0.005) {
                    newX = wallDists.rightWallPt!.x -
                        newRight * 100.0 -
                        wallDists.halfExtentXCm;
                  }

                  if (editedWallSide == 'top' &&
                      newTop != null &&
                      wallDists.topWallPt != null) {
                    newY = wallDists.topWallPt!.y +
                        newTop * 100.0 +
                        wallDists.halfExtentYCm;
                  } else if (editedWallSide == 'bottom' &&
                      newBottom != null &&
                      wallDists.bottomWallPt != null) {
                    newY = wallDists.bottomWallPt!.y -
                        newBottom * 100.0 -
                        wallDists.halfExtentYCm;
                  } else if (newTop != null &&
                      wallDists.topWallPt != null &&
                      (newTop - (wallDists.topDistM ?? 0)).abs() > 0.005) {
                    newY = wallDists.topWallPt!.y +
                        newTop * 100.0 +
                        wallDists.halfExtentYCm;
                  } else if (newBottom != null &&
                      wallDists.bottomWallPt != null &&
                      (newBottom - (wallDists.bottomDistM ?? 0)).abs() >
                          0.005) {
                    newY = wallDists.bottomWallPt!.y -
                        newBottom * 100.0 -
                        wallDists.halfExtentYCm;
                  }

                  controller.docStore.execute(
                    UpdateObjectCommand(
                      objectId: obj.id,
                      name: nameCtrl.text.trim().isEmpty
                          ? obj.name
                          : nameCtrl.text.trim(),
                      position: Vec2(newX, newY),
                      widthMeters: parsedW,
                      depthMeters: parsedD,
                      heightMeters: parsedH,
                      rotationDeg: tempRot,
                      textureId: tempTex,
                      updateTextureId: true,
                      model3dPath: tempModel,
                      updateModel3dPath: true,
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
