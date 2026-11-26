import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:flutter/foundation.dart';

import '../core/geometry/snapping_engine.dart';
import '../domain/models/wall.dart';

class WallHitPolygon3D {
  final Wall wall;
  final int sideSign;
  final List<Offset> screenQuad;
  final double depth;

  WallHitPolygon3D(this.wall, this.sideSign, this.screenQuad, this.depth);
}

class ViewportStore extends ChangeNotifier {
  Offset canvasOffset = const Offset(80, 120);
  double canvasScale = 0.85;
  Size viewportSize = Size.zero;

  double cameraYaw = -0.65;
  double cameraPitch = 0.72;
  double cameraZoom3D = 0.95;
  Offset cameraPan3D = Offset.zero;
  double wallRiseProgress = 0.0;
  final List<WallHitPolygon3D> last3DWallHitPolygons = [];

  Offset? previewStart;
  Offset? previewEnd;
  Offset? snappedPointHighlight;
  final List<SnapGuideLine> activeGreenGuides = [];
  Offset? electricalPreviewPos;

  Offset? cursorWorldPos;
  Offset? cursorScreenPos;
  String numericPrimaryBuffer = '';
  String numericSecondaryBuffer = '';
  int numericActiveField = 0;
  Offset? activeNumericDragOriginWorld;
  Offset? activeNumericDragDirWorld;
  String? activeNumericDragKind; // 'corner' | 'object'
  void Function(double distCm)? activeNumericDragCommit;

  int _viewportTick = 0;
  int get viewportTick => _viewportTick;
  int get version => _viewportTick;

  bool get hasNumericInput =>
      numericPrimaryBuffer.isNotEmpty || numericSecondaryBuffer.isNotEmpty;

  bool get isNumericDragActive => activeNumericDragCommit != null;

  Offset screenToWorld(Offset screenPos) =>
      (screenPos - canvasOffset) / canvasScale;

  void setViewportSize(Size size) {
    viewportSize = size;
  }

  void pan2DBy(Offset delta) {
    if (delta == Offset.zero) return;
    canvasOffset += delta;
    _viewportTick++;
    notifyListeners();
  }

  void set2DTransform({required Offset offset, required double scale}) {
    final clamped = scale.clamp(0.25, 4.0);
    if (canvasOffset == offset && canvasScale == clamped) return;
    canvasOffset = offset;
    canvasScale = clamped;
    _viewportTick++;
    notifyListeners();
  }

  void zoom2DAt({required Offset focalScreenPos, required double newScale}) {
    final clamped = newScale.clamp(0.25, 4.0);
    final worldFocal = screenToWorld(focalScreenPos);
    canvasScale = clamped;
    canvasOffset = focalScreenPos - worldFocal * canvasScale;
    _viewportTick++;
    notifyListeners();
  }

  static double normalizeYaw(double yaw) {
    double y = yaw % (2.0 * math.pi);
    if (y > math.pi) y -= 2.0 * math.pi;
    if (y <= -math.pi) y += 2.0 * math.pi;
    return y;
  }

  void orbit3DBy(Offset delta, {bool pan = false}) {
    if (delta == Offset.zero) return;
    if (pan) {
      cameraPan3D += delta;
    } else {
      cameraYaw = normalizeYaw(cameraYaw + delta.dx * 0.0085);
      cameraPitch = (cameraPitch + delta.dy * 0.0065).clamp(0.08, 1.55);
    }
    _viewportTick++;
    notifyListeners();
  }

  void set3DCamera({
    double? yaw,
    double? pitch,
    double? zoom,
    Offset? pan,
  }) {
    final nextYaw = yaw != null ? normalizeYaw(yaw) : cameraYaw;
    final nextPitch = pitch != null ? pitch.clamp(0.08, 1.55) : cameraPitch;
    final nextZoom = zoom != null ? zoom.clamp(0.25, 3.8) : cameraZoom3D;
    final nextPan = pan ?? cameraPan3D;
    if (nextYaw == cameraYaw &&
        nextPitch == cameraPitch &&
        nextZoom == cameraZoom3D &&
        nextPan == cameraPan3D) {
      return;
    }
    cameraYaw = nextYaw;
    cameraPitch = nextPitch;
    cameraZoom3D = nextZoom;
    cameraPan3D = nextPan;
    _viewportTick++;
    notifyListeners();
  }

  void zoom3DByFactor(
    double factor, {
    double clampMin = 0.25,
    double clampMax = 3.8,
  }) {
    final next = (cameraZoom3D * factor).clamp(clampMin, clampMax);
    if (next == cameraZoom3D) return;
    cameraZoom3D = next;
    _viewportTick++;
    notifyListeners();
  }

  void set3DZoom(double zoom) {
    final next = zoom.clamp(0.25, 3.8);
    if (next == cameraZoom3D) return;
    cameraZoom3D = next;
    _viewportTick++;
    notifyListeners();
  }

  void reset3DCamera() {
    cameraYaw = -0.65;
    cameraPitch = 0.72;
    cameraZoom3D = 0.95;
    cameraPan3D = Offset.zero;
    _viewportTick++;
    notifyListeners();
  }

  void setWallRiseProgress(double value) {
    if (wallRiseProgress == value) return;
    wallRiseProgress = value;
    _viewportTick++;
    notifyListeners();
  }

  void setPreviewSegment({Offset? start, Offset? end}) {
    if (previewStart == start && previewEnd == end) return;
    previewStart = start;
    previewEnd = end;
    _viewportTick++;
    notifyListeners();
  }

  void setSnapFeedback({Offset? highlight, List<SnapGuideLine>? guides}) {
    snappedPointHighlight = highlight;
    if (guides != null) {
      activeGreenGuides
        ..clear()
        ..addAll(guides);
    }
    _viewportTick++;
    notifyListeners();
  }

  void clearSnapFeedback() {
    if (snappedPointHighlight == null && activeGreenGuides.isEmpty) return;
    snappedPointHighlight = null;
    activeGreenGuides.clear();
    _viewportTick++;
    notifyListeners();
  }

  void setElectricalPreviewPos(Offset? pos) {
    if (electricalPreviewPos == pos) return;
    electricalPreviewPos = pos;
    _viewportTick++;
    notifyListeners();
  }

  void setCursorPos({Offset? screen, Offset? world}) {
    if (cursorScreenPos == screen && cursorWorldPos == world) return;
    cursorScreenPos = screen;
    cursorWorldPos = world;
    _viewportTick++;
    notifyListeners();
  }

  void setNumericDragContext({
    required Offset originWorld,
    required Offset dirWorld,
    required String kind,
    required void Function(double distCm) onCommit,
  }) {
    activeNumericDragOriginWorld = originWorld;
    activeNumericDragDirWorld = dirWorld;
    activeNumericDragKind = kind;
    activeNumericDragCommit = onCommit;
    _viewportTick++;
    notifyListeners();
  }

  void clearNumericDragContext() {
    final had = activeNumericDragCommit != null ||
        activeNumericDragOriginWorld != null;
    activeNumericDragOriginWorld = null;
    activeNumericDragDirWorld = null;
    activeNumericDragKind = null;
    activeNumericDragCommit = null;
    numericPrimaryBuffer = '';
    numericSecondaryBuffer = '';
    numericActiveField = 0;
    if (had) {
      _viewportTick++;
      notifyListeners();
    }
  }

  void appendNumericChar(String ch, {bool allowNegativeInPrimary = false}) {
    final target =
        numericActiveField == 0 ? numericPrimaryBuffer : numericSecondaryBuffer;
    String next = target;
    if (ch == '-') {
      if (numericActiveField == 1 || allowNegativeInPrimary) {
        next = target.startsWith('-') ? target.substring(1) : '-$target';
      } else {
        return;
      }
    } else if (ch == '.') {
      if (target.contains('.')) return;
      next = target.isEmpty || target == '-' ? '${target}0.' : '$target.';
    } else {
      if (target.length >= 9) return;
      next = '$target$ch';
    }
    if (next == target) return;
    if (numericActiveField == 0) {
      numericPrimaryBuffer = next;
    } else {
      numericSecondaryBuffer = next;
    }
    _viewportTick++;
    notifyListeners();
  }

  void backspaceNumericChar() {
    if (numericActiveField == 0) {
      if (numericPrimaryBuffer.isNotEmpty) {
        numericPrimaryBuffer =
            numericPrimaryBuffer.substring(0, numericPrimaryBuffer.length - 1);
      } else if (numericSecondaryBuffer.isNotEmpty) {
        numericActiveField = 1;
        numericSecondaryBuffer = numericSecondaryBuffer.substring(
          0,
          numericSecondaryBuffer.length - 1,
        );
      } else {
        return;
      }
    } else {
      if (numericSecondaryBuffer.isNotEmpty) {
        numericSecondaryBuffer = numericSecondaryBuffer.substring(
          0,
          numericSecondaryBuffer.length - 1,
        );
      } else {
        numericActiveField = 0;
      }
    }
    _viewportTick++;
    notifyListeners();
  }

  void toggleNumericField() {
    numericActiveField = numericActiveField == 0 ? 1 : 0;
    _viewportTick++;
    notifyListeners();
  }

  void clearNumericInput() {
    if (!hasNumericInput && numericActiveField == 0) return;
    numericPrimaryBuffer = '';
    numericSecondaryBuffer = '';
    numericActiveField = 0;
    _viewportTick++;
    notifyListeners();
  }

  double? parseNumericPrimary() =>
      double.tryParse(numericPrimaryBuffer.replaceAll(',', '.').trim());

  double? parseNumericSecondary() =>
      double.tryParse(numericSecondaryBuffer.replaceAll(',', '.').trim());

  void clearPreviews() {
    final had = previewStart != null ||
        previewEnd != null ||
        snappedPointHighlight != null ||
        activeGreenGuides.isNotEmpty ||
        electricalPreviewPos != null ||
        hasNumericInput ||
        numericActiveField != 0 ||
        activeNumericDragCommit != null;
    previewStart = null;
    previewEnd = null;
    snappedPointHighlight = null;
    activeGreenGuides.clear();
    electricalPreviewPos = null;
    numericPrimaryBuffer = '';
    numericSecondaryBuffer = '';
    numericActiveField = 0;
    activeNumericDragOriginWorld = null;
    activeNumericDragDirWorld = null;
    activeNumericDragKind = null;
    activeNumericDragCommit = null;
    if (had) {
      _viewportTick++;
      notifyListeners();
    }
  }
}
