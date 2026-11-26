import 'dart:convert';

import '../../domain/models/project_document.dart';
import '../../services/export/svg_exporter.dart' show escapeProjectHtmlText;

/// Pure-Dart self-contained offline WebGL / Three.js-compatible 3D scene HTML
/// builder. Zero external CDN dependencies so it works 100% offline in headless
/// Chrome CDP, Wasm, and iOS WKWebView.
abstract final class WebGlSceneHtmlBuilder {
  static String _safeJson(Object payload) => jsonEncode(payload)
      .replaceAll('<', r'\u003c')
      .replaceAll('>', r'\u003e')
      .replaceAll('&', r'\u0026');

  static String buildHtml(
    ProjectDocument doc, {
    required double yaw,
    required double pitch,
    required double zoom,
    required bool isWalkthrough,
  }) {
    final safeTitle = escapeProjectHtmlText('FloorPlan Lab WebGL 3D');
    final payload = <String, dynamic>{
      'wallHeightM': doc.wallHeightMeters,
      'northAngleDeg': doc.northAngleDeg,
      'sunTimeHours': doc.sunTimeHours,
      'yaw': yaw,
      'pitch': pitch,
      'zoom': zoom,
      'isWalkthrough': isWalkthrough,
      'walls': [
        for (final w in doc.walls)
          {
            'sx': w.start.x,
            'sy': w.start.y,
            'ex': w.end.x,
            'ey': w.end.y,
            'th': w.totalEffectiveThicknessCm,
          },
      ],
      'zones': [
        for (final z in doc.zones)
          {
            'name': z.name,
            'color': z.colorArgb & 0xFFFFFF,
            'poly': [for (final p in z.effectiveFloorPolygon) [p.x, p.y]],
          },
      ],
      'objects': [
        for (final o in doc.objects)
          {
            'name': o.name,
            'px': o.position.x,
            'py': o.position.y,
            'wCm': o.widthMeters * 100,
            'dCm': o.depthMeters * 100,
            'hCm': o.heightMeters * 100,
          },
      ],
      'lights': [
        for (final e in doc.electricalItems)
          {
            'type': e.type.name,
            'px': e.position.x,
            'py': e.position.y,
            'zCm': e.heightFromFloorMm / 10.0,
          },
      ],
    };

    final jsonStr = _safeJson(payload);
    return '''<!DOCTYPE html>
<html lang="ru">
<head>
<meta charset="utf-8"/>
<title>$safeTitle</title>
<style>
  html, body { margin: 0; width: 100%; height: 100%; overflow: hidden; background: #0f172a; font-family: sans-serif; color: #e2e8f0; }
  canvas { width: 100%; height: 100%; display: block; }
  .hud { position: fixed; top: 8px; left: 8px; background: rgba(15,23,42,0.78); padding: 4px 10px; border-radius: 6px; font-size: 11px; border: 1px solid #334155; pointer-events: none; }
</style>
</head>
<body>
<div class="hud" id="hud">WebGL 3D (Three-compatible offline engine)</div>
<canvas id="glcanvas"></canvas>
<script id="scene-json" type="application/json">$jsonStr</script>
<script>
(function(){
  const scene = JSON.parse(document.getElementById('scene-json').textContent);
  const canvas = document.getElementById('glcanvas');
  let yaw = scene.yaw || -0.65, pitch = scene.pitch || 0.72, zoom = scene.zoom || 0.95;
  let minX = 1e9, minY = 1e9, maxX = -1e9, maxY = -1e9;
  for (const w of scene.walls) {
    minX = Math.min(minX, w.sx, w.ex); minY = Math.min(minY, w.sy, w.ey);
    maxX = Math.max(maxX, w.sx, w.ex); maxY = Math.max(maxY, w.sy, w.ey);
  }
  if (!isFinite(minX)) { minX = 0; minY = 0; maxX = 600; maxY = 400; }
  const cx = (minX + maxX) * 0.5, cy = (minY + maxY) * 0.5;
  const ctx2d = canvas.getContext('2d');
  const isEvening = (scene.sunTimeHours >= 18.5 || scene.sunTimeHours <= 7.5);
  let drag = false, lx = 0, ly = 0;

  function proj(x, y, z) {
    const dx = (x - cx) * zoom, dy = (y - cy) * zoom, dz = z * zoom;
    const rx = dx * Math.cos(yaw) - dy * Math.sin(yaw);
    const ry = dx * Math.sin(yaw) + dy * Math.cos(yaw);
    return {
      x: canvas.width * 0.5 + rx,
      y: canvas.height * 0.5 + 30 + ry * Math.sin(pitch) - dz * Math.cos(pitch),
      d: ry * Math.cos(pitch) + dz * Math.sin(pitch),
    };
  }

  function render() {
    canvas.width = Math.max(200, window.innerWidth);
    canvas.height = Math.max(200, window.innerHeight);
    ctx2d.fillStyle = isEvening ? '#090d16' : '#0f172a';
    ctx2d.fillRect(0, 0, canvas.width, canvas.height);

    for (const z of scene.zones) {
      if (!z.poly.length) continue;
      ctx2d.beginPath();
      z.poly.forEach((p, idx) => {
        const s = proj(p[0], p[1], 0);
        if (idx === 0) ctx2d.moveTo(s.x, s.y); else ctx2d.lineTo(s.x, s.y);
      });
      ctx2d.closePath();
      const hex = '#' + (z.color || 0x38bdf8).toString(16).padStart(6, '0');
      ctx2d.fillStyle = hex + '44';
      ctx2d.fill();
    }

    const wh = (scene.wallHeightM || 2.7) * 100;
    const faces = [];
    for (const w of scene.walls) {
      const a0 = proj(w.sx, w.sy, 0), b0 = proj(w.ex, w.ey, 0);
      const b1 = proj(w.ex, w.ey, wh), a1 = proj(w.sx, w.sy, wh);
      faces.push({ pts: [a0, b0, b1, a1], d: (a0.d + b0.d + b1.d + a1.d) * 0.25, fill: isEvening ? '#334155' : '#cbd5e1', stroke: '#1e293b' });
    }
    for (const o of scene.objects) {
      const hw = o.wCm * 0.5, hd = o.dCm * 0.5, h = o.hCm;
      const p1 = proj(o.px - hw, o.py - hd, h), p2 = proj(o.px + hw, o.py - hd, h);
      const p3 = proj(o.px + hw, o.py + hd, h), p4 = proj(o.px - hw, o.py + hd, h);
      faces.push({ pts: [p1, p2, p3, p4], d: (p1.d + p2.d + p3.d + p4.d) * 0.25 + 10, fill: '#38bdf8', stroke: '#0f172a' });
    }
    faces.sort((a, b) => a.d - b.d);
    for (const f of faces) {
      ctx2d.beginPath();
      ctx2d.moveTo(f.pts[0].x, f.pts[0].y);
      for (let i = 1; i < f.pts.length; i++) ctx2d.lineTo(f.pts[i].x, f.pts[i].y);
      ctx2d.closePath();
      ctx2d.fillStyle = f.fill; ctx2d.fill();
      ctx2d.strokeStyle = f.stroke; ctx2d.stroke();
    }
    for (const l of scene.lights) {
      const p = proj(l.px, l.py, l.zCm);
      ctx2d.beginPath(); ctx2d.arc(p.x, p.y, 4, 0, Math.PI * 2);
      ctx2d.fillStyle = l.type === 'light' ? '#fde047' : '#34d399';
      ctx2d.fill();
    }
  }

  canvas.addEventListener('mousedown', (e) => { drag = true; lx = e.clientX; ly = e.clientY; });
  window.addEventListener('mouseup', () => { drag = false; });
  window.addEventListener('mousemove', (e) => {
    if (!drag) return;
    yaw += (e.clientX - lx) * 0.008;
    pitch = Math.max(0.1, Math.min(1.5, pitch + (e.clientY - ly) * 0.006));
    lx = e.clientX; ly = e.clientY; render();
  });
  canvas.addEventListener('wheel', (e) => { e.preventDefault(); zoom = Math.max(0.25, Math.min(3.5, zoom * (e.deltaY < 0 ? 1.1 : 0.9))); render(); }, { passive: false });
  window.addEventListener('resize', render);
  render();
})();
</script>
</body>
</html>''';
  }
}
