import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../app/selection_store.dart';
import '../../../app/ui_interop.dart';
import '../../../domain/commands/opening_commands.dart';
import '../../../domain/models/editor_enums.dart';
import '../../../domain/models/wall_opening.dart';
import '../utils/cad_ui_helpers.dart';
import 'dialog_controller_scope.dart';
import 'dialog_validators.dart';

void showCreateDoorDialog(
  BuildContext context,
  AppController controller,
  Offset worldPos,
) {
  final formKey = GlobalKey<FormState>();
  final isDark = controller.uiStore.isDarkTheme;

  showDialog(
    context: context,
    builder: (ctx) => DialogControllerScope(
      createControllers: () => [
        TextEditingController(text: '0.90'),
        TextEditingController(text: '2.10'),
        TextEditingController(text: 'Входная дверь'),
      ],
      builder: (ctx, ctrls) {
        final wCtrl = ctrls[0];
        final hCtrl = ctrls[1];
        final nameCtrl = ctrls[2];
        return AlertDialog(
          insetPadding: adaptiveDialogInsetPadding(context),
          backgroundColor: isDark ? const Color(0xFF1E1E22) : Colors.white,
          title: const Row(
            children: [
              Icon(Icons.door_front_door_outlined, color: Color(0xFF0D99FF)),
              SizedBox(width: 8),
              Expanded(child: Text('Параметры новой двери (Свой размер)')),
            ],
          ),
          content: SizedBox(
            width: adaptiveDialogWidth(context, 380),
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Тип / Название двери',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: wCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Ширина двери (м)',
                        border: OutlineInputBorder(),
                      ),
                      validator: validateOpeningWidthM,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: hCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Высота двери (м)',
                        border: OutlineInputBorder(),
                      ),
                      validator: validateOpeningHeightM,
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () {
                if (!(formKey.currentState?.validate() ?? false)) return;
                final w = double.parse(wCtrl.text.replaceAll(',', '.').trim());
                final h = double.parse(hCtrl.text.replaceAll(',', '.').trim());
                final name = nameCtrl.text.trim().isEmpty
                    ? 'Дверь'
                    : nameCtrl.text.trim();
                final newDoor = WallOpening(
                  type: OpeningType.door,
                  subtypeName: name,
                  position: worldPos.toVec2,
                  widthMeters: w,
                  heightMeters: h,
                  sillHeightMeters: 0.0,
                );
                snapOpeningToNearestWall(controller, newDoor, worldPos);
                controller.docStore.execute(AddOpeningCommand(newDoor));
                controller.selectionStore.selectSingle(
                  SelectionEntityType.opening,
                  newDoor.id,
                );
                controller.uiStore.setSelectedTool(EditorTool.overview);
                Navigator.pop(ctx);
              },
              child: const Text('Вставить'),
            ),
          ],
        );
      },
    ),
  );
}

void showCreateWindowDialog(
  BuildContext context,
  AppController controller,
  Offset worldPos,
) {
  final formKey = GlobalKey<FormState>();

  showDialog(
    context: context,
    builder: (ctx) => DialogControllerScope(
      createControllers: () => [
        TextEditingController(text: '1.20'),
        TextEditingController(text: '1.40'),
        TextEditingController(text: '0.85'),
      ],
      builder: (ctx, ctrls) {
        final wCtrl = ctrls[0];
        final hCtrl = ctrls[1];
        final sillCtrl = ctrls[2];
        return AlertDialog(
          insetPadding: adaptiveDialogInsetPadding(context),
          title: const Row(
            children: [
              Icon(Icons.window_outlined, color: Color(0xFF0284C7)),
              SizedBox(width: 8),
              Expanded(child: Text('Параметры нового окна')),
            ],
          ),
          content: SizedBox(
            width: adaptiveDialogWidth(context, 380),
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: wCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Ширина окна (м)',
                        border: OutlineInputBorder(),
                      ),
                      validator: validateOpeningWidthM,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: sillCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Высота от пола (подоконник, м)',
                        border: OutlineInputBorder(),
                      ),
                      validator: validateSillHeightM,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: hCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Высота самого окна (м)',
                        border: OutlineInputBorder(),
                      ),
                      validator: validateOpeningHeightM,
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () {
                if (!(formKey.currentState?.validate() ?? false)) return;
                final w = double.parse(wCtrl.text.replaceAll(',', '.').trim());
                final h = double.parse(hCtrl.text.replaceAll(',', '.').trim());
                final sill =
                    double.parse(sillCtrl.text.replaceAll(',', '.').trim());
                final newWin = WallOpening(
                  type: OpeningType.window,
                  subtypeName: 'Окно',
                  position: worldPos.toVec2,
                  widthMeters: w,
                  heightMeters: h,
                  sillHeightMeters: sill,
                );
                snapOpeningToNearestWall(controller, newWin, worldPos);
                controller.docStore.execute(AddOpeningCommand(newWin));
                controller.selectionStore.selectSingle(
                  SelectionEntityType.opening,
                  newWin.id,
                );
                controller.uiStore.setSelectedTool(EditorTool.overview);
                Navigator.pop(ctx);
              },
              child: const Text('Поставить окно'),
            ),
          ],
        );
      },
    ),
  );
}
