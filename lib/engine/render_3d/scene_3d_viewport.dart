import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show HardwareKeyboard, rootBundle;

import '../../app/app_controller.dart';
import 'camera_3d.dart';
import 'isometric_3d_painter.dart';
import 'scene_builder_3d.dart';
import 'webgl_bridge.dart';
import 'webgl_scene_html_builder.dart';

class Scene3DViewport extends StatefulWidget {
  final AppController controller;
  final Animation<double> wallRiseAnimation;
  final Scene3DCache sceneCache;
  final GlobalKey repaintKey;
  final void Function(Offset localPos) onTapCanvas;

  const Scene3DViewport({
    super.key,
    required this.controller,
    required this.wallRiseAnimation,
    required this.sceneCache,
    required this.repaintKey,
    required this.onTapCanvas,
  });

  static Future<Uint8List?> capturePng2x(GlobalKey repaintKey) async {
    final ctx = repaintKey.currentContext;
    if (ctx == null) return null;
    final renderObj = ctx.findRenderObject();
    if (renderObj is! RenderRepaintBoundary) return null;
    final img = await renderObj.toImage(pixelRatio: 2.0);
    try {
      final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } finally {
      img.dispose();
    }
  }

  @override
  State<Scene3DViewport> createState() => _Scene3DViewportState();
}

class _Scene3DViewportState extends State<Scene3DViewport> {
  static Future<String?>? _threeJsFuture;
  static String? _cachedThreeJsSource;

  bool _isMiddleMousePanning = false;
  Offset? _lastMiddleMousePos;
  Offset? _last3DPointerPos;
  double _baseScale = 1.0;
  String? _threeJsSource = _cachedThreeJsSource;

  @override
  void initState() {
    super.initState();
    _ensureThreeJsLoaded();
  }

  void _ensureThreeJsLoaded() {
    if (_cachedThreeJsSource != null) {
      _threeJsSource = _cachedThreeJsSource;
      return;
    }
    _threeJsFuture ??= rootBundle
        .loadString('assets/web3d/three.min.js')
        .then<String?>((src) {
          _cachedThreeJsSource = src;
          return src;
        })
        .catchError((_) => null);
    _threeJsFuture!.then((src) {
      if (!mounted || src == null || src == _threeJsSource) return;
      setState(() => _threeJsSource = src);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;

    return ListenableBuilder(
      listenable: Listenable.merge([
        ctrl.uiStore,
        ctrl.viewportStore,
        ctrl.docStore,
      ]),
      builder: (context, _) {
        final vp = ctrl.viewportStore;
        final doc = ctrl.docStore.document;
        final isWalk = vp.cameraMode3D == CameraMode3D.walkthrough;
        final useWebGl = ctrl.uiStore.useWebGl3D;

        final native3D = Listener(
          onPointerDown: (event) {
            FocusManager.instance.primaryFocus?.unfocus();
            ctrl.uiStore.closeAllFlyouts();
            if (event.buttons == kMiddleMouseButton) {
              _isMiddleMousePanning = true;
              _lastMiddleMousePos = event.localPosition;
            }
          },
          onPointerMove: (event) {
            if (_isMiddleMousePanning || event.buttons == kMiddleMouseButton) {
              final prev = _lastMiddleMousePos ?? event.localPosition;
              final delta = event.localPosition - prev;
              _lastMiddleMousePos = event.localPosition;
              if (isWalk) {
                vp.rotateWalkthroughBy(delta);
              } else {
                vp.orbit3DBy(delta, pan: true);
              }
            }
          },
          onPointerUp: (_) {
            _isMiddleMousePanning = false;
            _lastMiddleMousePos = null;
          },
          onPointerCancel: (_) {
            _isMiddleMousePanning = false;
            _lastMiddleMousePos = null;
          },
          onPointerSignal: (event) {
            if (event is PointerScrollEvent) {
              if (isWalk) {
                vp.moveWalkthrough(
                  event.scrollDelta.dy < 0 ? 22.0 : -22.0,
                  0.0,
                  doc,
                );
              } else {
                vp.zoom3DByFactor(event.scrollDelta.dy < 0 ? 1.12 : 0.89);
              }
            }
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) => widget.onTapCanvas(details.localPosition),
            onScaleStart: (details) {
              if (_isMiddleMousePanning) return;
              _last3DPointerPos = details.localFocalPoint;
              _baseScale = vp.cameraZoom3D;
            },
            onScaleUpdate: (details) {
              if (_isMiddleMousePanning) return;
              if (details.pointerCount >= 2 && !isWalk) {
                vp.set3DZoom(_baseScale * details.scale);
              } else if (_last3DPointerPos != null) {
                final delta = details.localFocalPoint - _last3DPointerPos!;
                _last3DPointerPos = details.localFocalPoint;
                if (isWalk) {
                  vp.rotateWalkthroughBy(delta);
                } else {
                  vp.orbit3DBy(
                    delta,
                    pan: HardwareKeyboard.instance.isShiftPressed,
                  );
                }
              }
            },
            onScaleEnd: (_) => _last3DPointerPos = null,
            child: SizedBox.expand(
              child: CustomPaint(
                  painter: Isometric3DPlanPainter(
                    docStore: ctrl.docStore,
                    viewportStore: vp,
                    selectionStore: ctrl.selectionStore,
                    uiStore: ctrl.uiStore,
                    wallRiseAnimation: widget.wallRiseAnimation,
                    sceneCache: widget.sceneCache,
                    resolveImage: (id) =>
                        ctrl.assetCatalog.getFullResIfLoaded(id) ??
                        ctrl.assetCatalog.getThumbnailIfLoaded(id),
                    resolveMesh: ctrl.meshLoader.getMeshIfLoaded,
                    repaintListenable: Listenable.merge([
                      ctrl.docStore,
                      vp,
                      ctrl.selectionStore,
                      ctrl.uiStore,
                      ctrl.assetCatalog,
                      ctrl.meshLoader,
                      widget.wallRiseAnimation,
                    ]),
                  ),
                ),
              ),
            ),
        );

        final Widget viewportBody = useWebGl
            ? WebGl3DBridgeView(
                htmlContent: WebGlSceneHtmlBuilder.buildHtml(
                  doc,
                  yaw: isWalk ? vp.walkthroughYaw : vp.cameraYaw,
                  pitch: isWalk ? vp.walkthroughPitch : vp.cameraPitch,
                  zoom: vp.cameraZoom3D,
                  isWalkthrough: isWalk,
                  walkthroughEyeCm: isWalk ? vp.walkthroughEyeCm : null,
                  phaseFilter: ctrl.uiStore.renovationPhaseFilter,
                  threeJsSource: _threeJsSource,
                ),
                fallbackChild: native3D,
              )
            : native3D;

        return Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                key: widget.repaintKey,
                child: viewportBody,
              ),
            ),
            if (isWalk && !useWebGl)
              Positioned(
                right: 18,
                bottom: 140,
                child: _WalkthroughTouchPad(
                  sitting: vp.walkthroughSitting,
                  onMove: (fwd, strafe) => vp.moveWalkthrough(fwd, strafe, doc),
                  onToggleSit: () => vp.toggleWalkthroughSitting(),
                  onExit: () => vp.exitWalkthrough(),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _WalkthroughTouchPad extends StatelessWidget {
  final bool sitting;
  final void Function(double forwardCm, double strafeCm) onMove;
  final VoidCallback onToggleSit;
  final VoidCallback onExit;

  const _WalkthroughTouchPad({
    required this.sitting,
    required this.onMove,
    required this.onToggleSit,
    required this.onExit,
  });

  @override
  Widget build(BuildContext context) {
    Widget padBtn(IconData icon, String tip, VoidCallback onTap, {Key? key}) {
      return Tooltip(
        message: tip,
        child: InkWell(
          key: key,
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B).withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white24),
            ),
            child: Icon(icon, color: Colors.white, size: 18),
          ),
        ),
      );
    }

    return Container(
      key: const ValueKey('walkthrough_touch_pad'),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A).withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          padBtn(
            Icons.keyboard_arrow_up,
            'Вперёд (W)',
            () => onMove(24.0, 0.0),
            key: const ValueKey('walk_fwd_btn'),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              padBtn(
                Icons.keyboard_arrow_left,
                'Влево (A)',
                () => onMove(0.0, -24.0),
                key: const ValueKey('walk_left_btn'),
              ),
              const SizedBox(width: 4),
              padBtn(
                Icons.keyboard_arrow_down,
                'Назад (S)',
                () => onMove(-24.0, 0.0),
                key: const ValueKey('walk_back_btn'),
              ),
              const SizedBox(width: 4),
              padBtn(
                Icons.keyboard_arrow_right,
                'Вправо (D)',
                () => onMove(0.0, 24.0),
                key: const ValueKey('walk_right_btn'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                key: const ValueKey('walk_sit_btn'),
                onTap: onToggleSit,
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D99FF).withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    sitting ? '1.10 м' : '1.65 м',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                onTap: onExit,
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'Орбита',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
