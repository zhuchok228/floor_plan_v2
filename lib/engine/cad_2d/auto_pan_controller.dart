import 'dart:async';
import 'dart:ui' show Offset, Size;

typedef AutoPanTickCallback = void Function(
  Offset pointerScreenPos,
  Offset panDeltaPx,
);

class AutoPanController {
  AutoPanController({
    this.edgeMarginPx = 65.0,
    this.topInsetPx = 60.0,
    this.bottomInsetPx = 70.0,
    this.maxSpeedPx = 14.0,
  });

  final double edgeMarginPx;
  final double topInsetPx;
  final double bottomInsetPx;
  final double maxSpeedPx;

  Timer? _timer;
  Offset? _lastScreenPos;
  Size _viewportSize = Size.zero;
  AutoPanTickCallback? _onTick;

  bool get isActive => _timer?.isActive ?? false;

  Offset computeDeltaForPosition(Offset pos, Size viewportSize) {
    if (viewportSize == Size.zero) return Offset.zero;
    double dx = 0.0;
    double dy = 0.0;

    if (pos.dx < edgeMarginPx) {
      dx = maxSpeedPx *
          ((edgeMarginPx - pos.dx) / edgeMarginPx).clamp(0.15, 1.0);
    } else if (pos.dx > viewportSize.width - edgeMarginPx) {
      dx = -maxSpeedPx *
          ((pos.dx - (viewportSize.width - edgeMarginPx)) / edgeMarginPx)
              .clamp(0.15, 1.0);
    }

    final topThresh = edgeMarginPx + topInsetPx;
    final bottomThresh = viewportSize.height - edgeMarginPx - bottomInsetPx;

    if (pos.dy < topThresh) {
      dy = maxSpeedPx * ((topThresh - pos.dy) / edgeMarginPx).clamp(0.15, 1.0);
    } else if (pos.dy > bottomThresh) {
      dy = -maxSpeedPx *
          ((pos.dy - bottomThresh) / edgeMarginPx).clamp(0.15, 1.0);
    }

    return Offset(dx, dy);
  }

  void startOrUpdate(
    Offset screenPos,
    Size viewportSize,
    AutoPanTickCallback onTick,
  ) {
    _lastScreenPos = screenPos;
    _viewportSize = viewportSize;
    _onTick = onTick;

    _timer ??= Timer.periodic(const Duration(milliseconds: 16), (_) {
      final pos = _lastScreenPos;
      final cb = _onTick;
      if (pos == null || cb == null || _viewportSize == Size.zero) return;
      final delta = computeDeltaForPosition(pos, _viewportSize);
      if (delta != Offset.zero) {
        cb(pos, delta);
      }
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _lastScreenPos = null;
    _onTick = null;
  }

  void dispose() {
    stop();
  }
}
