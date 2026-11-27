import 'dart:convert';
import 'dart:math' as math;

import '../../domain/models/constructive_element.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/project_document.dart';
import '../../features/electrical_pro/electrical_pro_calculator.dart';
import '../../services/export/svg_exporter.dart' show escapeProjectHtmlText;
import 'mesh_3d.dart' show Vec3;

/// Pure-Dart self-contained offline WebGL / Three.js 3D scene HTML builder.
/// Uses bundled offline Three.js (`assets/web3d/three.min.js`) when supplied by
/// `Scene3DViewport`, and a genuine raw WebGL2/WebGL1 GLSL shader engine when
/// `threeJsSource` is null (e.g. pure-Dart unit tests). Zero external CDN URLs.
abstract final class WebGlSceneHtmlBuilder {
  static String _safeJson(Object payload) => jsonEncode(payload)
      .replaceAll('<', r'\u003c')
      .replaceAll('>', r'\u003e')
      .replaceAll('&', r'\u0026');

  static String _safeInlineScript(String source) =>
      source.replaceAll('</script', r'<\/script');

  static String buildHtml(
    ProjectDocument doc, {
    required double yaw,
    required double pitch,
    required double zoom,
    required bool isWalkthrough,
    Vec3? walkthroughEyeCm,
    RenovationPhaseFilter? phaseFilter,
    String? threeJsSource,
  }) {
    final activePhase = phaseFilter ?? doc.renovationPhaseFilter;
    final visibleWalls = doc.walls
        .where((w) => isStatusVisibleInPhase(w.status, activePhase))
        .toList();
    final visibleOpenings = doc.openings.where((o) {
      if (!isStatusVisibleInPhase(o.status, activePhase)) return false;
      final host = doc.resolveOpeningHostWall(o);
      if (host != null && !isStatusVisibleInPhase(host.status, activePhase)) {
        return false;
      }
      return true;
    }).toList();
    final visibleConstructives = doc.constructiveElements
        .where((c) => isStatusVisibleInPhase(c.status, activePhase))
        .toList();

    final bool effLightFilter = doc.lightGroupFilterActive;
    final Set<String> effActiveLights = doc.activeLightGroupIds;

    final safeTitle = escapeProjectHtmlText('FloorPlan Lab WebGL 3D');
    final hasThree = threeJsSource != null && threeJsSource.trim().isNotEmpty;
    final hudLabel = hasThree
        ? (isWalkthrough
              ? 'WebGL Three.js (Прогулка · WASD + мышь)'
              : 'WebGL Three.js (Орбита)')
        : (isWalkthrough ? 'WebGL GLSL (Прогулка)' : 'WebGL GLSL (Орбита)');

    final payload = <String, dynamic>{
      'wallHeightM': doc.wallHeightMeters,
      'northAngleDeg': doc.northAngleDeg,
      'sunTimeHours': doc.sunTimeHours,
      'yaw': yaw,
      'pitch': pitch,
      'zoom': zoom,
      'isWalkthrough': isWalkthrough,
      if (walkthroughEyeCm != null)
        'eye': [walkthroughEyeCm.x, walkthroughEyeCm.y, walkthroughEyeCm.z],
      'walls': [
        for (final w in visibleWalls)
          {
            'id': w.id,
            'sx': w.start.x,
            'sy': w.start.y,
            'ex': w.end.x,
            'ey': w.end.y,
            'th': w.totalEffectiveThicknessCm,
            'hM': doc.wallHeightMeters,
            'status': w.status.name,
          },
      ],
      'openings': [
        for (final o in visibleOpenings)
          {
            'id': o.id,
            'hostWallId': doc.resolveOpeningHostWall(o)?.id,
            'type': o.type.name,
            'px': o.position.x,
            'py': o.position.y,
            'rot': o.rotation,
            'wM': o.widthMeters,
            'hM': o.heightMeters,
            'sillM': o.sillHeightMeters,
            'dCm': o.depthCm,
            'fh': o.flipHorizontal,
            'fv': o.flipVertical,
          },
      ],
      'zones': [
        for (final z in doc.zones)
          {
            'name': z.name,
            'color': z.colorArgb & 0xFFFFFF,
            'poly': [
              for (final p in z.effectiveFloorPolygon) [p.x, p.y],
            ],
            'holes': [
              for (final h in z.holes)
                [
                  for (final p in h) [p.x, p.y],
                ],
            ],
          },
      ],
      'objects': [
        for (final o in doc.objects)
          {
            'name': o.name,
            'px': o.position.x,
            'py': o.position.y,
            'wCm': o.widthMeters * 100.0,
            'dCm': o.depthMeters * 100.0,
            'hCm': o.heightMeters * 100.0,
            'rotDeg': o.rotationDeg,
          },
      ],
      'constructive': [
        for (final c in visibleConstructives)
          {
            'kind': c.kind.name,
            'px': c.position.x,
            'py': c.position.y,
            'wCm': c.widthCm,
            'dCm': c.depthCm,
            'hCm': c.heightCm > 0
                ? c.heightCm
                : math.max(50.0, doc.wallHeightMeters * 100.0),
            'elevCm': c.elevationCm,
            'rotDeg': c.rotationDeg,
            'isCircle': c.kind == ConstructiveKind.columnCircle,
          },
      ],
      'lights': [
        if (doc.layerSettings.showElectricalLayer)
          for (final e in doc.electricalItems)
            {
              'id': e.id,
              'type': e.type.name,
              'px': e.position.x,
              'py': e.position.y,
              'zCm': e.heightFromFloorMm / 10.0,
              'isLit': _resolveIsLit(
                doc,
                e,
                effLightFilter: effLightFilter,
                effActiveLights: effActiveLights,
              ),
            },
      ],
    };

    final jsonStr = _safeJson(payload);
    final threeScriptTag = hasThree
        ? '<script>${_safeInlineScript(threeJsSource)}</script>\n'
        : '';
    final engineScript = hasThree ? _threeJsScript() : _rawWebGlShaderScript();

    return '''<!DOCTYPE html>
<html lang="ru">
<head>
<meta charset="utf-8"/>
<title>$safeTitle</title>
<style>
  html, body { margin: 0; width: 100%; height: 100%; overflow: hidden; background: #0f172a; font-family: sans-serif; color: #e2e8f0; }
  canvas { width: 100%; height: 100%; display: block; outline: none; }
  .hud { position: fixed; top: 8px; left: 8px; background: rgba(15,23,42,0.82); padding: 5px 10px; border-radius: 6px; font-size: 11px; border: 1px solid #334155; pointer-events: none; z-index: 2; }
</style>
</head>
<body>
<div class="hud" id="hud">$hudLabel</div>
<canvas id="glcanvas" tabindex="0"></canvas>
<script id="scene-json" type="application/json">$jsonStr</script>
$threeScriptTag<script>
$engineScript
</script>
</body>
</html>''';
  }

  static bool _resolveIsLit(
    ProjectDocument doc,
    dynamic item, {
    required bool effLightFilter,
    required Set<String> effActiveLights,
  }) {
    if (item.type == ElectricalType.light) {
      return !effLightFilter || effActiveLights.contains(item.id);
    }
    if (item.type == ElectricalType.switchItem) {
      if (!effLightFilter) return true;
      final linked = ElectricalProCalculator.resolveLinkedLightsForSwitch(
        doc,
        item,
      );
      if (linked.isNotEmpty) {
        return linked.any((lt) => effActiveLights.contains(lt.id));
      }
      final grp = ElectricalProCalculator.inferCircuitGroupCode(item);
      return doc.electricalItems.any(
        (e) =>
            e.type == ElectricalType.light &&
            ElectricalProCalculator.inferCircuitGroupCode(e) == grp &&
            effActiveLights.contains(e.id),
      );
    }
    return true;
  }

  static String _threeJsScript() => r'''
(function(){
  const sceneData = JSON.parse(document.getElementById('scene-json').textContent);
  const canvas = document.getElementById('glcanvas');
  const S = 0.01; // cm -> meters

  function toW(xCm, yCm, zCm) {
    return new THREE.Vector3(xCm * S, -yCm * S, (zCm || 0) * S);
  }

  let minX = 1e9, minY = 1e9, maxX = -1e9, maxY = -1e9;
  for (const w of sceneData.walls) {
    minX = Math.min(minX, w.sx, w.ex); minY = Math.min(minY, w.sy, w.ey);
    maxX = Math.max(maxX, w.sx, w.ex); maxY = Math.max(maxY, w.sy, w.ey);
  }
  if (!isFinite(minX)) { minX = 0; minY = 0; maxX = 600; maxY = 400; }
  const cxCm = (minX + maxX) * 0.5, cyCm = (minY + maxY) * 0.5;
  const spanM = Math.max(4.0, Math.hypot((maxX - minX) * S, (maxY - minY) * S));

  const sunHour = Math.max(7.0, Math.min(22.0, sceneData.sunTimeHours || 13.0));
  const isEvening = sunHour >= 18.5 || sunHour <= 7.5;

  const renderer = new THREE.WebGLRenderer({
    canvas: canvas,
    antialias: true,
    preserveDrawingBuffer: true
  });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;

  const scene = new THREE.Scene();
  scene.background = new THREE.Color(isEvening ? 0x090d16 : 0x0f172a);

  const camera = new THREE.PerspectiveCamera(60, 1.0, 0.08, 250.0);
  camera.up.set(0, 0, 1);

  const ambient = new THREE.AmbientLight(isEvening ? 0x334155 : 0x94a3b8, isEvening ? 0.55 : 0.75);
  scene.add(ambient);
  const hemi = new THREE.HemisphereLight(isEvening ? 0x1e293b : 0xe2e8f0, 0x0f172a, isEvening ? 0.35 : 0.55);
  hemi.position.set(0, 0, 20);
  scene.add(hemi);

  const dayNorm = Math.max(0.0, Math.min(1.0, (sunHour - 6.0) / 14.0));
  const sunElev = Math.max(6.0, Math.min(70.0, Math.sin(dayNorm * Math.PI) * 62.0)) * Math.PI / 180.0;
  const sunAzim = (dayNorm - 0.5) * Math.PI + (sceneData.northAngleDeg || 0) * Math.PI / 180.0;
  const sunDir = new THREE.Vector3(
    Math.cos(sunElev) * Math.sin(sunAzim),
    Math.cos(sunElev) * Math.cos(sunAzim),
    Math.sin(sunElev)
  ).normalize();
  const sunLight = new THREE.DirectionalLight(isEvening ? 0xfbbf24 : 0xfffbeb, isEvening ? 0.25 : 1.05);
  const centerW = toW(cxCm, cyCm, 0);
  sunLight.position.copy(centerW).addScaledVector(sunDir, 25.0);
  sunLight.target.position.copy(centerW);
  sunLight.castShadow = true;
  scene.add(sunLight);
  scene.add(sunLight.target);

  // Subtle floor grid
  const grid = new THREE.GridHelper(Math.ceil(spanM * 2.5), Math.ceil(spanM * 2.5), 0x334155, 0x1e293b);
  grid.rotation.x = Math.PI / 2;
  grid.position.set(centerW.x, centerW.y, -0.004);
  scene.add(grid);

  // Room zones with holes
  for (const z of sceneData.zones) {
    if (!z.poly || z.poly.length < 3) continue;
    const shape = new THREE.Shape();
    z.poly.forEach((pt, idx) => {
      const wx = pt[0] * S, wy = -pt[1] * S;
      if (idx === 0) shape.moveTo(wx, wy); else shape.lineTo(wx, wy);
    });
    shape.closePath();
    if (z.holes) {
      for (const h of z.holes) {
        if (!h || h.length < 3) continue;
        const path = new THREE.Path();
        h.forEach((pt, idx) => {
          const wx = pt[0] * S, wy = -pt[1] * S;
          if (idx === 0) path.moveTo(wx, wy); else path.lineTo(wx, wy);
        });
        path.closePath();
        shape.holes.push(path);
      }
    }
    const geo = new THREE.ShapeGeometry(shape);
    const mat = new THREE.MeshStandardMaterial({
      color: z.color || 0x38bdf8,
      roughness: 0.78,
      metalness: 0.05,
      transparent: true,
      opacity: 0.85,
      side: THREE.DoubleSide
    });
    const mesh = new THREE.Mesh(geo, mat);
    mesh.position.z = 0.002;
    mesh.receiveShadow = true;
    scene.add(mesh);
  }

  function addBox(cxM, cyM, zBotM, lenM, thickM, hM, rotRad, colorHex, opts) {
    if (lenM < 0.005 || thickM < 0.005 || hM < 0.005) return null;
    const geo = new THREE.BoxGeometry(lenM, thickM, hM);
    const mat = new THREE.MeshStandardMaterial({
      color: colorHex,
      roughness: (opts && opts.roughness) || 0.72,
      metalness: (opts && opts.metalness) || 0.08,
      transparent: !!(opts && opts.transparent),
      opacity: (opts && opts.opacity != null) ? opts.opacity : 1.0,
      emissive: (opts && opts.emissive) || 0x000000,
      emissiveIntensity: (opts && opts.emissiveIntensity) || 0.0
    });
    const m = new THREE.Mesh(geo, mat);
    m.position.set(cxM, cyM, zBotM + hM * 0.5);
    m.rotation.z = rotRad;
    m.castShadow = !(opts && opts.noShadow);
    m.receiveShadow = true;
    scene.add(m);
    return m;
  }

  // Group openings by hostWallId
  const opsByWall = new Map();
  const orphanOps = [];
  for (const op of sceneData.openings) {
    if (op.hostWallId) {
      if (!opsByWall.has(op.hostWallId)) opsByWall.set(op.hostWallId, []);
      opsByWall.get(op.hostWallId).push(op);
    } else {
      orphanOps.push(op);
    }
  }

  function addOpeningDetails(cxM, cyM, rotRad, wM, hM, sillM, thickM, op) {
    const frameThick = Math.max(thickM + 0.02, 0.06);
    const jambW = 0.045;
    const dx = Math.cos(rotRad), dy = Math.sin(rotRad);
    const nx = -dy, ny = dx;
    const frameCol = op.type === 'door' ? 0x78350f : 0xf8fafc;
    // Left & right jambs
    addBox(cxM - dx * (wM * 0.5 - jambW * 0.5), cyM - dy * (wM * 0.5 - jambW * 0.5), sillM, jambW, frameThick, hM, rotRad, frameCol);
    addBox(cxM + dx * (wM * 0.5 - jambW * 0.5), cyM + dy * (wM * 0.5 - jambW * 0.5), sillM, jambW, frameThick, hM, rotRad, frameCol);
    // Top lintel frame
    addBox(cxM, cyM, sillM + hM - jambW, wM, frameThick, jambW, rotRad, frameCol);
    if (op.type === 'window') {
      // Sill + translucent glass pane
      addBox(cxM, cyM, sillM, wM, frameThick + 0.03, 0.04, rotRad, 0xe2e8f0);
      addBox(cxM, cyM, sillM + 0.04, Math.max(0.05, wM - jambW * 2), 0.02, Math.max(0.05, hM - jambW * 2), rotRad, 0x38bdf8, {
        transparent: true, opacity: 0.36, roughness: 0.12, metalness: 0.25, noShadow: true
      });
    } else {
      // Slightly ajar door leaf
      const leafW = Math.max(0.2, wM - jambW * 2);
      const swingDir = op.fv ? -1 : 1;
      const hingeSide = op.fh ? 1 : -1;
      const hx = cxM + dx * hingeSide * (leafW * 0.5);
      const hy = cyM + dy * hingeSide * (leafW * 0.5);
      const leafRot = rotRad + swingDir * hingeSide * 0.45;
      const lx = hx - Math.cos(leafRot) * hingeSide * (leafW * 0.5);
      const ly = hy - Math.sin(leafRot) * hingeSide * (leafW * 0.5);
      addBox(lx, ly, sillM, leafW, 0.045, Math.max(0.2, hM - jambW), leafRot, 0xb45309);
    }
  }

  for (const w of sceneData.walls) {
    const sxM = w.sx * S, syM = -w.sy * S;
    const exM = w.ex * S, eyM = -w.ey * S;
    const lenM = Math.hypot(exM - sxM, eyM - syM);
    if (lenM < 0.02) continue;
    const rotRad = Math.atan2(eyM - syM, exM - sxM);
    const thickM = Math.max(0.04, (w.th || 15) * S);
    const wallHM = Math.max(0.3, w.hM || sceneData.wallHeightM || 2.7);
    const wallCol = w.status === 'demolish' ? 0xef4444 : (w.status === 'newBuild' ? 0x22c55e : (isEvening ? 0x475569 : 0xe2e8f0));

    const wallOps = opsByWall.get(w.id) || [];
    const intervals = [];
    for (const op of wallOps) {
      const oxM = op.px * S, oyM = -op.py * S;
      const t = Math.max(0.0, Math.min(1.0, ((oxM - sxM) * (exM - sxM) + (oyM - syM) * (eyM - syM)) / (lenM * lenM)));
      const halfT = Math.min(0.49, (op.wM * 0.5) / lenM);
      intervals.push({ t0: Math.max(0.0, t - halfT), t1: Math.min(1.0, t + halfT), op });
    }
    intervals.sort((a, b) => a.t0 - b.t0);

    let cursor = 0.0;
    for (const iv of intervals) {
      if (iv.t0 > cursor + 0.005) {
        const segLen = (iv.t0 - cursor) * lenM;
        const tm = (cursor + iv.t0) * 0.5;
        addBox(sxM + (exM - sxM) * tm, syM + (eyM - syM) * tm, 0, segLen, thickM, wallHM, rotRad, wallCol);
      }
      const opStart = Math.max(cursor, iv.t0);
      if (iv.t1 > opStart + 0.005) {
        const opLen = (iv.t1 - opStart) * lenM;
        const tm = (opStart + iv.t1) * 0.5;
        const mx = sxM + (exM - sxM) * tm, my = syM + (eyM - syM) * tm;
        const sillM = Math.max(0.0, iv.op.sillM || 0.0);
        const opHM = Math.max(0.2, iv.op.hM || 1.4);
        if (sillM > 0.02) {
          addBox(mx, my, 0, opLen, thickM, Math.min(wallHM, sillM), rotRad, wallCol);
        }
        const topStart = sillM + opHM;
        if (wallHM > topStart + 0.02) {
          addBox(mx, my, topStart, opLen, thickM, wallHM - topStart, rotRad, wallCol);
        }
        addOpeningDetails(mx, my, rotRad, opLen, Math.min(opHM, wallHM - sillM), sillM, thickM, iv.op);
      }
      cursor = Math.max(cursor, iv.t1);
    }
    if (cursor < 1.0 - 0.005) {
      const segLen = (1.0 - cursor) * lenM;
      const tm = (cursor + 1.0) * 0.5;
      addBox(sxM + (exM - sxM) * tm, syM + (eyM - syM) * tm, 0, segLen, thickM, wallHM, rotRad, wallCol);
    }
  }

  for (const op of orphanOps) {
    addOpeningDetails(op.px * S, -op.py * S, -(op.rot || 0), op.wM || 0.9, op.hM || 2.1, op.sillM || 0.0, (op.dCm || 15) * S, op);
  }

  // Constructive elements
  for (const c of sceneData.constructive || []) {
    const cxM = c.px * S, cyM = -c.py * S;
    const hM = (c.hCm || 270) * S, elevM = (c.elevCm || 0) * S;
    const colHex = c.kind === 'shaft' ? 0x64748b : (c.kind === 'wallNiche' ? 0x334155 : 0x94a3b8);
    if (c.isCircle) {
      const rM = Math.max(0.05, (c.wCm || 40) * 0.5 * S);
      const geo = new THREE.CylinderGeometry(rM, rM, hM, 20);
      geo.rotateX(Math.PI / 2);
      const mat = new THREE.MeshStandardMaterial({ color: colHex, roughness: 0.75 });
      const mesh = new THREE.Mesh(geo, mat);
      mesh.position.set(cxM, cyM, elevM + hM * 0.5);
      mesh.castShadow = true; mesh.receiveShadow = true;
      scene.add(mesh);
    } else {
      addBox(cxM, cyM, elevM, (c.wCm || 40) * S, (c.dCm || 40) * S, hM, -(c.rotDeg || 0) * Math.PI / 180.0, colHex);
    }
  }

  // Furniture objects (rotated by rotDeg)
  for (const o of sceneData.objects) {
    addBox(
      o.px * S, -o.py * S, 0,
      Math.max(0.1, o.wCm * S),
      Math.max(0.1, o.dCm * S),
      Math.max(0.1, o.hCm * S),
      -(o.rotDeg || 0) * Math.PI / 180.0,
      0x38bdf8,
      { roughness: 0.55, metalness: 0.12 }
    );
  }

  // Electrical lights & switches
  for (const l of sceneData.lights) {
    const pos = toW(l.px, l.py, l.zCm);
    const isLight = l.type === 'light';
    const lit = l.isLit !== false;
    const col = isLight ? (lit ? 0xfef08a : 0x64748b) : (l.type === 'switchItem' ? (lit ? 0x34d399 : 0x64748b) : 0x38bdf8);
    const geo = new THREE.SphereGeometry(isLight ? 0.09 : 0.05, 12, 12);
    const mat = new THREE.MeshStandardMaterial({
      color: col,
      emissive: isLight && lit ? 0xfde047 : 0x000000,
      emissiveIntensity: isLight && lit ? (isEvening ? 1.4 : 0.6) : 0.0
    });
    const m = new THREE.Mesh(geo, mat);
    m.position.copy(pos);
    scene.add(m);
    if (isLight && lit && isEvening) {
      const pt = new THREE.PointLight(0xfef08a, 1.15, 7.5, 1.5);
      pt.position.set(pos.x, pos.y, Math.max(0.3, pos.z - 0.1));
      scene.add(pt);
    }
  }

  let yaw = sceneData.yaw || -0.65;
  let pitch = sceneData.pitch || (sceneData.isWalkthrough ? 0.0 : 0.72);
  let zoom = Math.max(0.25, Math.min(3.5, sceneData.zoom || 1.0));
  const eyeCm = sceneData.eye || [cxCm, cyCm, 165.0];
  let eyeW = toW(eyeCm[0], eyeCm[1], eyeCm[2]);

  function updateCamera() {
    const w = Math.max(200, canvas.clientWidth || window.innerWidth || 800);
    const h = Math.max(200, canvas.clientHeight || window.innerHeight || 600);
    renderer.setSize(w, h, false);
    camera.aspect = w / h;
    camera.updateProjectionMatrix();

    if (sceneData.isWalkthrough) {
      const cp = Math.max(-1.15, Math.min(1.15, pitch));
      const fwd = new THREE.Vector3(
        Math.cos(yaw) * Math.cos(cp),
        -Math.sin(yaw) * Math.cos(cp),
        Math.sin(cp)
      );
      camera.position.copy(eyeW);
      camera.lookAt(eyeW.clone().add(fwd));
    } else {
      const dist = (spanM * 1.45) / zoom;
      const cp = Math.max(0.08, Math.min(1.52, pitch));
      const offset = new THREE.Vector3(
        Math.sin(yaw) * Math.cos(cp),
        -Math.cos(yaw) * Math.cos(cp),
        Math.sin(cp)
      ).multiplyScalar(dist);
      camera.position.copy(centerW).add(offset);
      camera.lookAt(centerW);
    }
    renderer.render(scene, camera);
  }

  let drag = false, lx = 0, ly = 0;
  canvas.addEventListener('mousedown', (e) => { drag = true; lx = e.clientX; ly = e.clientY; canvas.focus(); });
  window.addEventListener('mouseup', () => { drag = false; });
  window.addEventListener('mousemove', (e) => {
    if (!drag) return;
    const dx = e.clientX - lx, dy = e.clientY - ly;
    lx = e.clientX; ly = e.clientY;
    yaw += dx * (sceneData.isWalkthrough ? 0.005 : 0.008);
    if (sceneData.isWalkthrough) {
      pitch = Math.max(-1.15, Math.min(1.15, pitch - dy * 0.004));
    } else {
      pitch = Math.max(0.08, Math.min(1.52, pitch + dy * 0.006));
    }
    updateCamera();
  });
  canvas.addEventListener('wheel', (e) => {
    e.preventDefault();
    if (sceneData.isWalkthrough) {
      const step = (e.deltaY < 0 ? 0.3 : -0.3);
      eyeW.x += Math.cos(yaw) * step;
      eyeW.y += -Math.sin(yaw) * step;
    } else {
      zoom = Math.max(0.25, Math.min(3.5, zoom * (e.deltaY < 0 ? 1.1 : 0.9)));
    }
    updateCamera();
  }, { passive: false });
  window.addEventListener('keydown', (e) => {
    if (!sceneData.isWalkthrough) return;
    const step = 0.28;
    const fx = Math.cos(yaw), fy = -Math.sin(yaw);
    const rx = -Math.sin(yaw), ry = -Math.cos(yaw);
    if (e.key === 'w' || e.key === 'W' || e.key === 'ArrowUp') { eyeW.x += fx * step; eyeW.y += fy * step; updateCamera(); }
    else if (e.key === 's' || e.key === 'S' || e.key === 'ArrowDown') { eyeW.x -= fx * step; eyeW.y -= fy * step; updateCamera(); }
    else if (e.key === 'd' || e.key === 'D' || e.key === 'ArrowRight') { eyeW.x += rx * step; eyeW.y += ry * step; updateCamera(); }
    else if (e.key === 'a' || e.key === 'A' || e.key === 'ArrowLeft') { eyeW.x -= rx * step; eyeW.y -= ry * step; updateCamera(); }
  });
  window.addEventListener('resize', updateCamera);
  updateCamera();
  window.__fplWebGlReady = true;
})();
''';

  static String _rawWebGlShaderScript() => r'''
(function(){
  const scene = JSON.parse(document.getElementById('scene-json').textContent);
  const canvas = document.getElementById('glcanvas');
  const gl = canvas.getContext('webgl2', { antialias: true, preserveDrawingBuffer: true }) ||
             canvas.getContext('webgl', { antialias: true, preserveDrawingBuffer: true });
  if (!gl) return;

  const vsSrc = `
    attribute vec3 aPos;
    attribute vec3 aNorm;
    attribute vec4 aCol;
    uniform mat4 uMvp;
    varying vec3 vNorm;
    varying vec4 vCol;
    void main() {
      gl_Position = uMvp * vec4(aPos, 1.0);
      vNorm = aNorm;
      vCol = aCol;
    }
  `;
  const fsSrc = `
    precision mediump float;
    uniform vec3 uSunDir;
    uniform float uEvening;
    varying vec3 vNorm;
    varying vec4 vCol;
    void main() {
      float ndl = max(dot(normalize(vNorm), normalize(uSunDir)), 0.0);
      float amb = mix(0.42, 0.25, uEvening);
      float lit = amb + (1.0 - amb) * ndl;
      gl_FragColor = vec4(vCol.rgb * lit, vCol.a);
    }
  `;
  function compile(type, src) {
    const sh = gl.createShader(type);
    gl.shaderSource(sh, src);
    gl.compileShader(sh);
    return sh;
  }
  const prog = gl.createProgram();
  gl.attachShader(prog, compile(gl.VERTEX_SHADER, vsSrc));
  gl.attachShader(prog, compile(gl.FRAGMENT_SHADER, fsSrc));
  gl.linkProgram(prog);
  gl.useProgram(prog);

  const verts = [];
  function pushTri(p1, p2, p3, n, col) {
    for (const p of [p1, p2, p3]) {
      verts.push(p[0], p[1], p[2], n[0], n[1], n[2], col[0], col[1], col[2], col[3]);
    }
  }
  function pushQuad(a, b, c, d, n, col) {
    pushTri(a, b, c, n, col);
    pushTri(a, c, d, n, col);
  }
  function pushBox(cx, cy, z0, len, thick, h, rot, col) {
    if (len < 0.5 || thick < 0.5 || h < 0.5) return;
    const dx = Math.cos(rot), dy = Math.sin(rot);
    const nx = -dy, ny = dx;
    const hl = len * 0.5, ht = thick * 0.5, z1 = z0 + h;
    const c00 = [cx - dx*hl - nx*ht, cy - dy*hl - ny*ht];
    const c10 = [cx + dx*hl - nx*ht, cy + dy*hl - ny*ht];
    const c11 = [cx + dx*hl + nx*ht, cy + dy*hl + ny*ht];
    const c01 = [cx - dx*hl + nx*ht, cy - dy*hl + ny*ht];
    pushQuad([c00[0],c00[1],z0],[c10[0],c10[1],z0],[c10[0],c10[1],z1],[c00[0],c00[1],z1],[-nx,-ny,0],col);
    pushQuad([c10[0],c10[1],z0],[c11[0],c11[1],z0],[c11[0],c11[1],z1],[c10[0],c10[1],z1],[dx,dy,0],col);
    pushQuad([c11[0],c11[1],z0],[c01[0],c01[1],z0],[c01[0],c01[1],z1],[c11[0],c11[1],z1],[nx,ny,0],col);
    pushQuad([c01[0],c01[1],z0],[c00[0],c00[1],z0],[c00[0],c00[1],z1],[c01[0],c01[1],z1],[-dx,-dy,0],col);
    pushQuad([c00[0],c00[1],z1],[c10[0],c10[1],z1],[c11[0],c11[1],z1],[c01[0],c01[1],z1],[0,0,1],col);
  }

  let minX = 1e9, minY = 1e9, maxX = -1e9, maxY = -1e9;
  for (const w of scene.walls) {
    minX = Math.min(minX, w.sx, w.ex); minY = Math.min(minY, w.sy, w.ey);
    maxX = Math.max(maxX, w.sx, w.ex); maxY = Math.max(maxY, w.sy, w.ey);
  }
  if (!isFinite(minX)) { minX = 0; minY = 0; maxX = 600; maxY = 400; }
  const cx = (minX + maxX) * 0.5, cy = (minY + maxY) * 0.5;
  const span = Math.max(400, Math.hypot(maxX - minX, maxY - minY));
  const isEvening = (scene.sunTimeHours >= 18.5 || scene.sunTimeHours <= 7.5);

  for (const z of scene.zones) {
    if (!z.poly || z.poly.length < 3) continue;
    const c = z.color || 0x38bdf8;
    const col = [((c>>16)&255)/255, ((c>>8)&255)/255, (c&255)/255, 0.8];
    const p0 = [z.poly[0][0], -z.poly[0][1], 0.5];
    for (let i = 1; i + 1 < z.poly.length; i++) {
      pushTri(p0, [z.poly[i][0], -z.poly[i][1], 0.5], [z.poly[i+1][0], -z.poly[i+1][1], 0.5], [0,0,1], col);
    }
  }

  const opsByWall = new Map();
  for (const op of scene.openings || []) {
    if (op.hostWallId) {
      if (!opsByWall.has(op.hostWallId)) opsByWall.set(op.hostWallId, []);
      opsByWall.get(op.hostWallId).push(op);
    }
  }
  const whDefault = (scene.wallHeightM || 2.7) * 100.0;
  const wallCol = isEvening ? [0.28, 0.34, 0.43, 1.0] : [0.85, 0.89, 0.94, 1.0];
  for (const w of scene.walls) {
    const sx = w.sx, sy = -w.sy, ex = w.ex, ey = -w.ey;
    const len = Math.hypot(ex - sx, ey - sy);
    if (len < 1.0) continue;
    const rot = Math.atan2(ey - sy, ex - sx);
    const th = w.th || 15.0;
    const wh = (w.hM || scene.wallHeightM || 2.7) * 100.0 || whDefault;
    const ops = opsByWall.get(w.id) || [];
    const ivs = ops.map((op) => {
      const ox = op.px, oy = -op.py;
      const t = Math.max(0, Math.min(1, ((ox - sx)*(ex - sx) + (oy - sy)*(ey - sy)) / (len * len)));
      const ht = Math.min(0.49, (op.wM * 50.0) / len);
      return { t0: Math.max(0, t - ht), t1: Math.min(1, t + ht), op };
    }).sort((a, b) => a.t0 - b.t0);
    let cur = 0;
    for (const iv of ivs) {
      if (iv.t0 > cur + 0.005) {
        const tm = (cur + iv.t0) * 0.5;
        pushBox(sx + (ex-sx)*tm, sy + (ey-sy)*tm, 0, (iv.t0 - cur)*len, th, wh, rot, wallCol);
      }
      const os = Math.max(cur, iv.t0);
      if (iv.t1 > os + 0.005) {
        const tm = (os + iv.t1) * 0.5, ol = (iv.t1 - os) * len;
        const sill = (iv.op.sillM || 0) * 100.0, oh = (iv.op.hM || 1.4) * 100.0;
        if (sill > 2) pushBox(sx + (ex-sx)*tm, sy + (ey-sy)*tm, 0, ol, th, sill, rot, wallCol);
        if (wh > sill + oh + 2) pushBox(sx + (ex-sx)*tm, sy + (ey-sy)*tm, sill + oh, ol, th, wh - (sill + oh), rot, wallCol);
        if (iv.op.type === 'window') {
          pushBox(sx + (ex-sx)*tm, sy + (ey-sy)*tm, sill, ol, 3.0, oh, rot, [0.22, 0.74, 0.97, 0.35]);
        }
      }
      cur = Math.max(cur, iv.t1);
    }
    if (cur < 0.995) {
      const tm = (cur + 1.0) * 0.5;
      pushBox(sx + (ex-sx)*tm, sy + (ey-sy)*tm, 0, (1.0 - cur)*len, th, wh, rot, wallCol);
    }
  }
  for (const o of scene.objects) {
    pushBox(o.px, -o.py, 0, o.wCm, o.dCm, o.hCm, -(o.rotDeg || 0) * Math.PI / 180.0, [0.22, 0.74, 0.97, 1.0]);
  }
  for (const l of scene.lights) {
    const c = l.type === 'light' ? (l.isLit !== false ? [0.99, 0.94, 0.54, 1.0] : [0.39, 0.45, 0.55, 1.0]) : [0.20, 0.83, 0.60, 1.0];
    pushBox(l.px, -l.py, Math.max(0, l.zCm - 6), 14, 14, 10, 0, c);
  }

  const buf = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, buf);
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(verts), gl.STATIC_DRAW);
  const stride = 10 * 4;
  const aPos = gl.getAttribLocation(prog, 'aPos');
  const aNorm = gl.getAttribLocation(prog, 'aNorm');
  const aCol = gl.getAttribLocation(prog, 'aCol');
  gl.enableVertexAttribArray(aPos); gl.vertexAttribPointer(aPos, 3, gl.FLOAT, false, stride, 0);
  gl.enableVertexAttribArray(aNorm); gl.vertexAttribPointer(aNorm, 3, gl.FLOAT, false, stride, 12);
  gl.enableVertexAttribArray(aCol); gl.vertexAttribPointer(aCol, 4, gl.FLOAT, false, stride, 24);

  function mulMat4(a, b) {
    const out = new Float32Array(16);
    for (let c = 0; c < 4; c++) {
      for (let r = 0; r < 4; r++) {
        out[c*4 + r] = a[r]*b[c*4] + a[4+r]*b[c*4+1] + a[8+r]*b[c*4+2] + a[12+r]*b[c*4+3];
      }
    }
    return out;
  }
  function persp(fovRad, aspect, near, far) {
    const f = 1.0 / Math.tan(fovRad * 0.5), nf = 1.0 / (near - far);
    return new Float32Array([f/aspect,0,0,0, 0,f,0,0, 0,0,(far+near)*nf,-1, 0,0,(2*far*near)*nf,0]);
  }
  function lookAt(eye, target) {
    let fx = target[0]-eye[0], fy = target[1]-eye[1], fz = target[2]-eye[2];
    const fl = Math.hypot(fx, fy, fz) || 1; fx/=fl; fy/=fl; fz/=fl;
    let rx = fy*1 - fz*0, ry = fz*0 - fx*1, rz = 0;
    const rl = Math.hypot(rx, ry, rz) || 1; rx/=rl; ry/=rl; rz/=rl;
    const ux = ry*fz - rz*fy, uy = rz*fx - rx*fz, uz = rx*fy - ry*fx;
    return new Float32Array([
      rx, ux, -fx, 0,
      ry, uy, -fy, 0,
      rz, uz, -fz, 0,
      -(rx*eye[0]+ry*eye[1]+rz*eye[2]), -(ux*eye[0]+uy*eye[1]+uz*eye[2]), fx*eye[0]+fy*eye[1]+fz*eye[2], 1
    ]);
  }

  let yaw = scene.yaw || -0.65, pitch = scene.pitch || (scene.isWalkthrough ? 0.0 : 0.72), zoom = scene.zoom || 1.0;
  const eye = scene.eye ? [scene.eye[0], -scene.eye[1], scene.eye[2]] : [cx, -cy, 165.0];

  function render() {
    canvas.width = Math.max(200, window.innerWidth || 800);
    canvas.height = Math.max(200, window.innerHeight || 600);
    gl.viewport(0, 0, canvas.width, canvas.height);
    gl.enable(gl.DEPTH_TEST);
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
    gl.clearColor(isEvening ? 0.035 : 0.059, isEvening ? 0.051 : 0.090, isEvening ? 0.086 : 0.165, 1.0);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);

    let camEye, camTarget;
    if (scene.isWalkthrough) {
      const cp = Math.max(-1.15, Math.min(1.15, pitch));
      camEye = eye;
      camTarget = [eye[0] + Math.cos(yaw)*Math.cos(cp), eye[1] - Math.sin(yaw)*Math.cos(cp), eye[2] + Math.sin(cp)];
    } else {
      const dist = (span * 1.45) / zoom;
      const cp = Math.max(0.08, Math.min(1.52, pitch));
      camTarget = [cx, -cy, 0];
      camEye = [cx + Math.sin(yaw)*Math.cos(cp)*dist, -cy - Math.cos(yaw)*Math.cos(cp)*dist, Math.sin(cp)*dist];
    }
    const mvp = mulMat4(persp(Math.PI / 3, canvas.width / canvas.height, 8.0, 20000.0), lookAt(camEye, camTarget));
    gl.uniformMatrix4fv(gl.getUniformLocation(prog, 'uMvp'), false, mvp);
    gl.uniform3f(gl.getUniformLocation(prog, 'uSunDir'), 0.45, -0.55, 0.7);
    gl.uniform1f(gl.getUniformLocation(prog, 'uEvening'), isEvening ? 1.0 : 0.0);
    gl.drawArrays(gl.TRIANGLES, 0, verts.length / 10);
  }

  let drag = false, lx = 0, ly = 0;
  canvas.addEventListener('mousedown', (e) => { drag = true; lx = e.clientX; ly = e.clientY; });
  window.addEventListener('mouseup', () => { drag = false; });
  window.addEventListener('mousemove', (e) => {
    if (!drag) return;
    yaw += (e.clientX - lx) * 0.008;
    pitch = Math.max(-1.15, Math.min(1.5, pitch + (e.clientY - ly) * 0.006));
    lx = e.clientX; ly = e.clientY; render();
  });
  canvas.addEventListener('wheel', (e) => { e.preventDefault(); zoom = Math.max(0.25, Math.min(3.5, zoom * (e.deltaY < 0 ? 1.1 : 0.9))); render(); }, { passive: false });
  window.addEventListener('resize', render);
  render();
})();
''';
}
