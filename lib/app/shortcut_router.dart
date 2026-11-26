import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyDownEvent, KeyEvent, LogicalKeyboardKey;

import '../core/geometry/vec2.dart';
import '../domain/commands/object_commands.dart';
import '../domain/models/editor_enums.dart';
import '../domain/models/interior_object.dart';
import '../engine/render_3d/camera_3d.dart';
import 'app_controller.dart';
import 'selection_store.dart';

class ShortcutRouter {
  final AppController controller;
  final VoidCallback onToggle3DMode;
  final VoidCallback onClearEscape;
  final VoidCallback? onOpenCommandPalette;
  final VoidCallback? onCommitNumericInput;

  const ShortcutRouter({
    required this.controller,
    required this.onToggle3DMode,
    required this.onClearEscape,
    this.onOpenCommandPalette,
    this.onCommitNumericInput,
  });

  bool handleKeyEvent(
    KeyEvent event, {
    required bool isCurrentRoute,
    required bool mounted,
  }) {
    if (event is! KeyDownEvent || !mounted || !isCurrentRoute) return false;

    final focusCtx = FocusManager.instance.primaryFocus?.context;
    if (focusCtx != null &&
        (focusCtx.widget is EditableText ||
            focusCtx.findAncestorStateOfType<EditableTextState>() != null)) {
      return false;
    }

    final kb = HardwareKeyboard.instance;
    final isCtrl = kb.isControlPressed || kb.isMetaPressed;
    final isShift = kb.isShiftPressed;
    final key = event.logicalKey;

    if (isCtrl && key == LogicalKeyboardKey.keyK) {
      onOpenCommandPalette?.call();
      return true;
    }

    if (isCtrl && key == LogicalKeyboardKey.keyZ) {
      if (isShift) {
        controller.redo();
      } else {
        controller.undo();
      }
      return true;
    }
    if (isCtrl && key == LogicalKeyboardKey.keyY) {
      controller.redo();
      return true;
    }

    final vp = controller.viewportStore;
    final tool = controller.uiStore.selectedTool;
    final bool isNumericContextActive = !controller.uiStore.is3DMode &&
        ((vp.previewStart != null &&
                (tool == EditorTool.drawWall ||
                    tool == EditorTool.drawRoomBox ||
                    tool == EditorTool.drawDimension)) ||
            vp.isNumericDragActive);

    if (isNumericContextActive && !isCtrl) {
      final digit = _digitFromKey(key);
      if (digit != null) {
        vp.appendNumericChar(digit);
        return true;
      }
      if (key == LogicalKeyboardKey.period ||
          key == LogicalKeyboardKey.numpadDecimal ||
          key == LogicalKeyboardKey.comma) {
        vp.appendNumericChar('.');
        return true;
      }
      if (key == LogicalKeyboardKey.minus ||
          key == LogicalKeyboardKey.numpadSubtract) {
        vp.appendNumericChar('-');
        return true;
      }
      if (key == LogicalKeyboardKey.tab) {
        vp.toggleNumericField();
        return true;
      }
      if (key == LogicalKeyboardKey.backspace) {
        if (vp.hasNumericInput) {
          vp.backspaceNumericChar();
        }
        return true;
      }
      if ((key == LogicalKeyboardKey.enter ||
              key == LogicalKeyboardKey.numpadEnter) &&
          (vp.hasNumericInput || vp.isNumericDragActive)) {
        if (onCommitNumericInput != null) {
          onCommitNumericInput!();
        } else {
          controller.commitNumericInput();
        }
        return true;
      }
      if (key == LogicalKeyboardKey.escape && vp.hasNumericInput) {
        vp.clearNumericInput();
        return true;
      }
    }

    final doc = controller.docStore.document;

    // M6: 3D First-Person Walkthrough controls (WASD / Arrows / Q / E / C)
    if (controller.uiStore.is3DMode &&
        vp.cameraMode3D == CameraMode3D.walkthrough &&
        !isCtrl) {
      final step = isShift ? 32.0 : 18.0;
      if (key == LogicalKeyboardKey.keyW ||
          key == LogicalKeyboardKey.arrowUp) {
        vp.moveWalkthrough(step, 0.0, doc);
        return true;
      }
      if (key == LogicalKeyboardKey.keyS ||
          key == LogicalKeyboardKey.arrowDown) {
        vp.moveWalkthrough(-step, 0.0, doc);
        return true;
      }
      if (key == LogicalKeyboardKey.keyA ||
          key == LogicalKeyboardKey.arrowLeft) {
        vp.moveWalkthrough(0.0, -step, doc);
        return true;
      }
      if (key == LogicalKeyboardKey.keyD ||
          key == LogicalKeyboardKey.arrowRight) {
        vp.moveWalkthrough(0.0, step, doc);
        return true;
      }
      if (key == LogicalKeyboardKey.keyQ) {
        vp.rotateWalkthroughBy(const Offset(-25, 0));
        return true;
      }
      if (key == LogicalKeyboardKey.keyE) {
        vp.rotateWalkthroughBy(const Offset(25, 0));
        return true;
      }
      if (key == LogicalKeyboardKey.keyC) {
        vp.toggleWalkthroughSitting();
        return true;
      }
    }

    final selectedObject = controller.selectionStore.resolvePrimaryObject(doc);

    if (isCtrl && key == LogicalKeyboardKey.keyD && selectedObject != null) {
      final copy = InteriorObject(
        category: selectedObject.category,
        name: selectedObject.name,
        position: selectedObject.position + const Vec2(30, 30),
        widthMeters: selectedObject.widthMeters,
        depthMeters: selectedObject.depthMeters,
        heightMeters: selectedObject.heightMeters,
        rotationDeg: selectedObject.rotationDeg,
        textureId: selectedObject.textureId,
        model3dPath: selectedObject.model3dPath,
        previewImagePath: selectedObject.previewImagePath,
      );
      controller.docStore.execute(AddObjectCommand(copy));
      controller.selectionStore.selectSingle(
        SelectionEntityType.interiorObject,
        copy.id,
      );
      return true;
    }

    if (key == LogicalKeyboardKey.delete ||
        key == LogicalKeyboardKey.backspace) {
      if (controller.selectionStore.hasAnySelection) {
        controller.deleteSelection();
        return true;
      }
    }

    if (key == LogicalKeyboardKey.keyR && selectedObject != null) {
      final stepDeg = isShift ? 15.0 : 45.0;
      final nextRot = (selectedObject.rotationDeg + stepDeg) % 360.0;
      controller.docStore.execute(
        TransformObjectsCommand(
          targets: {
            selectedObject.id: (
              position: selectedObject.position,
              rotationDeg: nextRot,
            ),
          },
        ),
      );
      return true;
    }

    if (selectedObject != null) {
      final double moveStep =
          isShift ? 1.0 : doc.snapSettings.gridStepCm;
      Offset delta = Offset.zero;
      if (key == LogicalKeyboardKey.arrowLeft) delta = Offset(-moveStep, 0);
      if (key == LogicalKeyboardKey.arrowRight) delta = Offset(moveStep, 0);
      if (key == LogicalKeyboardKey.arrowUp) delta = Offset(0, -moveStep);
      if (key == LogicalKeyboardKey.arrowDown) delta = Offset(0, moveStep);

      if (delta != Offset.zero) {
        controller.docStore.execute(
          TransformObjectsCommand(
            targets: {
              selectedObject.id: (
                position: selectedObject.position + Vec2(delta.dx, delta.dy),
                rotationDeg: selectedObject.rotationDeg,
              ),
            },
          ),
        );
        return true;
      }
    }

    if (key == LogicalKeyboardKey.space) {
      onToggle3DMode();
      return true;
    }

    if (key == LogicalKeyboardKey.escape) {
      onClearEscape();
      return true;
    }

    if (!isCtrl) {
      if (key == LogicalKeyboardKey.digit1) {
        controller.uiStore.setSelectedTool(EditorTool.overview);
        return true;
      }
      if (key == LogicalKeyboardKey.digit2) {
        controller.uiStore.setSelectedTool(EditorTool.drawWall);
        return true;
      }
      if (key == LogicalKeyboardKey.digit3) {
        controller.uiStore.setSelectedTool(EditorTool.drawRoomBox);
        return true;
      }
      if (key == LogicalKeyboardKey.digit4) {
        controller.uiStore.setSelectedTool(EditorTool.drawDimension);
        return true;
      }
      if (key == LogicalKeyboardKey.digit5) {
        controller.uiStore.setSelectedTool(EditorTool.addDoor);
        return true;
      }
      if (key == LogicalKeyboardKey.digit6) {
        controller.uiStore.setSelectedTool(EditorTool.addWindow);
        return true;
      }
    }

    return false;
  }

  static String? _digitFromKey(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.digit0 || key == LogicalKeyboardKey.numpad0) {
      return '0';
    }
    if (key == LogicalKeyboardKey.digit1 || key == LogicalKeyboardKey.numpad1) {
      return '1';
    }
    if (key == LogicalKeyboardKey.digit2 || key == LogicalKeyboardKey.numpad2) {
      return '2';
    }
    if (key == LogicalKeyboardKey.digit3 || key == LogicalKeyboardKey.numpad3) {
      return '3';
    }
    if (key == LogicalKeyboardKey.digit4 || key == LogicalKeyboardKey.numpad4) {
      return '4';
    }
    if (key == LogicalKeyboardKey.digit5 || key == LogicalKeyboardKey.numpad5) {
      return '5';
    }
    if (key == LogicalKeyboardKey.digit6 || key == LogicalKeyboardKey.numpad6) {
      return '6';
    }
    if (key == LogicalKeyboardKey.digit7 || key == LogicalKeyboardKey.numpad7) {
      return '7';
    }
    if (key == LogicalKeyboardKey.digit8 || key == LogicalKeyboardKey.numpad8) {
      return '8';
    }
    if (key == LogicalKeyboardKey.digit9 || key == LogicalKeyboardKey.numpad9) {
      return '9';
    }
    return null;
  }
}
