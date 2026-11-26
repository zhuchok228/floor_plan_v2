import 'dart:convert';
import 'dart:typed_data';

import '../../domain/models/project_document.dart';
import 'svg_exporter.dart' show escapeProjectHtmlText;

/// Pure-Dart standalone read-only interactive HTML5 2D/3D client viewer exporter.
/// Zero Flutter / dart:ui imports, zero external CDN dependencies.
abstract final class HtmlViewerExporter {
  static Uint8List exportHtmlBytes(
    ProjectDocument doc, {
    String projectName = 'Проект FloorPlan Lab',
  }) {
    return Uint8List.fromList(
      utf8.encode(exportHtml(doc, projectName: projectName)),
    );
  }

  static String _safeJsonForScript(Object payload) {
    return jsonEncode(payload)
        .replaceAll('<', r'\u003c')
        .replaceAll('>', r'\u003e')
        .replaceAll('&', r'\u0026');
  }

  static String exportHtml(
    ProjectDocument doc, {
    String projectName = 'Проект FloorPlan Lab',
  }) {
    final safeTitle = escapeProjectHtmlText(projectName);

    final payload = <String, dynamic>{
      'projectId': doc.projectId,
      'projectName': projectName,
      'wallHeightMeters': doc.wallHeightMeters,
      'northAngleDeg': doc.northAngleDeg,
      'sunTimeHours': doc.sunTimeHours,
      'walls': [
        for (final w in doc.walls)
          {
            'sx': w.start.x,
            'sy': w.start.y,
            'ex': w.end.x,
            'ey': w.end.y,
            'th': w.totalEffectiveThicknessCm,
            'status': w.status.name,
          },
      ],
      'openings': [
        for (final o in doc.openings)
          {
            'type': o.type.name,
            'name': o.subtypeName,
            'px': o.position.x,
            'py': o.position.y,
            'wCm': o.widthMeters * 100.0,
            'hM': o.heightMeters,
            'sillM': o.sillHeightMeters,
            'rot': o.rotation,
            'status': o.status.name,
          },
      ],
      'zones': [
        for (final z in doc.zones)
          {
            'id': z.id,
            'name': z.name,
            'areaSqM': double.parse(z.areaSqM.toStringAsFixed(2)),
            'cx': z.visualCenter.x,
            'cy': z.visualCenter.y,
            'color': z.colorArgb & 0xFFFFFF,
            'poly': [
              for (final p in z.effectiveFloorPolygon) [p.x, p.y],
            ],
          },
      ],
      'objects': [
        for (final obj in doc.objects)
          {
            'name': obj.name,
            'cat': obj.category,
            'px': obj.position.x,
            'py': obj.position.y,
            'wCm': obj.widthMeters * 100.0,
            'dCm': obj.depthMeters * 100.0,
            'hM': obj.heightMeters,
            'rotDeg': obj.rotationDeg,
          },
      ],
      'electrical': [
        for (final el in doc.electricalItems)
          {
            'name': el.name,
            'type': el.type.name,
            'px': el.position.x,
            'py': el.position.y,
            'hMm': el.heightFromFloorMm,
            'grp': el.circuitGroupId ?? el.groupLabel,
          },
      ],
    };

    final embeddedJson = _safeJsonForScript(payload);

    return '''<!DOCTYPE html>
<html lang="ru">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>$safeTitle — Интерактивный просмотр 2D / 3D</title>
  <style>
    * { box-sizing: border-box; }
    body { margin: 0; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; background: #0f172a; color: #f8fafc; display: flex; flex-direction: column; height: 100vh; overflow: hidden; }
    header { display: flex; flex-wrap: wrap; align-items: center; gap: 10px; padding: 10px 14px; background: #1e293b; border-bottom: 1px solid #334155; }
    header h1 { font-size: 15px; margin: 0 8px 0 0; font-weight: 700; color: #38bdf8; }
    button { background: #334155; color: #f8fafc; border: 1px solid #475569; border-radius: 8px; padding: 6px 11px; font-size: 12px; font-weight: 600; cursor: pointer; }
    button.active { background: #0284c7; border-color: #38bdf8; }
    button:hover { filter: brightness(1.1); }
    .rooms { display: flex; flex-wrap: wrap; gap: 6px; padding: 8px 14px; background: #162032; border-bottom: 1px solid #334155; }
    .main { flex: 1; display: flex; position: relative; min-height: 0; }
    canvas { flex: 1; width: 100%; height: 100%; display: block; cursor: grab; }
    canvas.pin-mode { cursor: crosshair; }
    aside { width: 270px; background: #1e293b; border-left: 1px solid #334155; padding: 12px; overflow-y: auto; font-size: 12px; }
    .comment-card { background: #0f172a; border: 1px solid #334155; border-radius: 8px; padding: 8px; margin-bottom: 8px; }
    .muted { color: #94a3b8; font-size: 11px; }
  </style>
</head>
<body>
  <header>
    <h1>$safeTitle</h1>
    <button id="btn2d" class="active" onclick="setViewMode('2d')">2D План</button>
    <button id="btn3d" onclick="setViewMode('3d')">3D Орбита</button>
    <button id="btnLight" onclick="toggleNightMode()">День / Вечер</button>
    <button id="btnPin" onclick="togglePinMode()">+ Метка комментария</button>
    <button onclick="exportComments()">Экспорт комментариев (.json)</button>
  </header>
  <div class="rooms" id="roomBar"></div>
  <div class="main">
    <canvas id="cadCanvas"></canvas>
    <aside>
      <div style="font-weight:700;margin-bottom:6px;">Комментарии клиента</div>
      <div class="muted" style="margin-bottom:10px;">Нажмите «+ Метка комментария» и кликните по плану для добавления заметки.</div>
      <div id="commentList"></div>
    </aside>
  </div>
  <script id="project-data" type="application/json">$embeddedJson</script>
  <script>
    const DATA = JSON.parse(document.getElementById('project-data').textContent);
    const STORAGE_KEY = 'fpl_viewer_comments_' + (DATA.projectId || 'default');
    let viewMode = '2d';
    let isNight = false;
    let pinMode = false;
    let yaw = -0.65, pitch = 0.72, zoom = 0.9, panX = 0, panY = 0;
    let dragging = false, lastX = 0, lastY = 0;
    let comments = [];
    try {
      const saved = localStorage.getItem(STORAGE_KEY);
      if (saved) comments = JSON.parse(saved) || [];
    } catch (_) {}

    const canvas = document.getElementById('cadCanvas');
    const ctx = canvas.getContext('2d');

    function esc(s) {
      return String(s).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/"/g,'&quot;');
    }

    function computeBounds() {
      let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
      const exp = (x, y) => { if (x < minX) minX = x; if (y < minY) minY = y; if (x > maxX) maxX = x; if (y > maxY) maxY = y; };
      for (const w of DATA.walls) { exp(w.sx, w.sy); exp(w.ex, w.ey); }
      for (const z of DATA.zones) { for (const p of z.poly) exp(p[0], p[1]); }
      if (!isFinite(minX)) return { minX: 0, minY: 0, maxX: 600, maxY: 400 };
      return { minX, minY, maxX, maxY };
    }
    const bounds = computeBounds();
    const pivot = { x: (bounds.minX + bounds.maxX) / 2, y: (bounds.minY + bounds.maxY) / 2 };

    function renderRooms() {
      const bar = document.getElementById('roomBar');
      bar.innerHTML = '';
      const allBtn = document.createElement('button');
      allBtn.textContent = 'Весь объект';
      allBtn.onclick = () => { panX = 0; panY = 0; zoom = 0.9; draw(); };
      bar.appendChild(allBtn);
      for (const z of DATA.zones) {
        const b = document.createElement('button');
        b.textContent = z.name + ' (' + z.areaSqM + ' м²)';
        b.onclick = () => {
          panX = (pivot.x - z.cx) * zoom;
          panY = (pivot.y - z.cy) * zoom;
          draw();
        };
        bar.appendChild(b);
      }
    }

    function renderCommentsList() {
      const el = document.getElementById('commentList');
      if (!comments.length) {
        el.innerHTML = '<div class="muted">Пока нет комментариев.</div>';
        return;
      }
      el.innerHTML = comments.map((c, i) =>
        '<div class="comment-card"><b>#' + (i + 1) + '</b> ' + esc(c.text) +
        '<div class="muted">(' + Math.round(c.x) + ', ' + Math.round(c.y) + ')</div></div>'
      ).join('');
    }

    function setViewMode(m) {
      viewMode = m;
      document.getElementById('btn2d').classList.toggle('active', m === '2d');
      document.getElementById('btn3d').classList.toggle('active', m === '3d');
      draw();
    }

    function toggleNightMode() {
      isNight = !isNight;
      document.getElementById('btnLight').classList.toggle('active', isNight);
      draw();
    }

    function togglePinMode() {
      pinMode = !pinMode;
      document.getElementById('btnPin').classList.toggle('active', pinMode);
      canvas.classList.toggle('pin-mode', pinMode);
    }

    function exportComments() {
      const blob = new Blob([JSON.stringify({ projectId: DATA.projectId, comments }, null, 2)], { type: 'application/json' });
      const a = document.createElement('a');
      a.href = URL.createObjectURL(blob);
      a.download = 'client_comments.json';
      a.click();
      URL.revokeObjectURL(a.href);
    }

    function projectPt(x, y, z) {
      const w = canvas.width, h = canvas.height;
      if (viewMode === '2d') {
        return { x: w / 2 + (x - pivot.x) * zoom + panX, y: h / 2 + (y - pivot.y) * zoom + panY };
      }
      const dx = (x - pivot.x) * zoom, dy = (y - pivot.y) * zoom, dz = z * zoom;
      const rx = dx * Math.cos(yaw) - dy * Math.sin(yaw);
      const ry = dx * Math.sin(yaw) + dy * Math.cos(yaw);
      return { x: w / 2 + rx + panX, y: h / 2 + 40 + ry * Math.sin(pitch) - dz * Math.cos(pitch) + panY };
    }

    function screenToWorld2D(sx, sy) {
      return {
        x: (sx - canvas.width / 2 - panX) / zoom + pivot.x,
        y: (sy - canvas.height / 2 - panY) / zoom + pivot.y,
      };
    }

    function draw() {
      const r = canvas.getBoundingClientRect();
      if (canvas.width !== Math.floor(r.width) || canvas.height !== Math.floor(r.height)) {
        canvas.width = Math.max(300, Math.floor(r.width));
        canvas.height = Math.max(200, Math.floor(r.height));
      }
      ctx.fillStyle = isNight ? '#090d16' : (viewMode === '3d' ? '#0f172a' : '#f8fafc');
      ctx.fillRect(0, 0, canvas.width, canvas.height);

      for (const z of DATA.zones) {
        if (!z.poly.length) continue;
        ctx.beginPath();
        z.poly.forEach((pt, idx) => {
          const p = projectPt(pt[0], pt[1], 0);
          if (idx === 0) ctx.moveTo(p.x, p.y); else ctx.lineTo(p.x, p.y);
        });
        ctx.closePath();
        const hex = '#' + z.color.toString(16).padStart(6, '0');
        ctx.fillStyle = hex + (isNight ? '33' : '44');
        ctx.fill();
        ctx.strokeStyle = hex;
        ctx.stroke();
      }

      const wallH = (DATA.wallHeightMeters || 2.7) * 100;
      for (const w of DATA.walls) {
        if (w.status === 'demolish') continue;
        if (viewMode === '2d') {
          const a = projectPt(w.sx, w.sy, 0), b = projectPt(w.ex, w.ey, 0);
          ctx.beginPath(); ctx.moveTo(a.x, a.y); ctx.lineTo(b.x, b.y);
          ctx.lineWidth = Math.max(2, (w.th || 15) * zoom);
          ctx.strokeStyle = isNight ? '#475569' : '#1e293b';
          ctx.stroke();
        } else {
          const b1 = projectPt(w.sx, w.sy, 0), b2 = projectPt(w.ex, w.ey, 0);
          const t1 = projectPt(w.sx, w.sy, wallH), t2 = projectPt(w.ex, w.ey, wallH);
          ctx.beginPath();
          ctx.moveTo(b1.x, b1.y); ctx.lineTo(b2.x, b2.y); ctx.lineTo(t2.x, t2.y); ctx.lineTo(t1.x, t1.y);
          ctx.closePath();
          ctx.fillStyle = isNight ? 'rgba(100,116,139,0.75)' : 'rgba(226,232,240,0.85)';
          ctx.fill();
          ctx.strokeStyle = '#334155'; ctx.lineWidth = 1.2; ctx.stroke();
        }
      }

      for (const o of DATA.objects) {
        const p = projectPt(o.px, o.py, viewMode === '3d' ? o.hM * 50 : 0);
        const rw = Math.max(8, (o.wCm * zoom) / 2), rd = Math.max(8, (o.dCm * zoom) / 2);
        ctx.fillStyle = isNight ? 'rgba(56,189,248,0.45)' : 'rgba(14,165,233,0.55)';
        ctx.fillRect(p.x - rw, p.y - rd, rw * 2, rd * 2);
      }

      for (const el of DATA.electrical) {
        const z = viewMode === '3d' ? (el.hMm / 10) : 0;
        const p = projectPt(el.px, el.py, z);
        if (el.type === 'light' && isNight) {
          const grad = ctx.createRadialGradient(p.x, p.y, 2, p.x, p.y, 44);
          grad.addColorStop(0, 'rgba(253,224,71,0.95)');
          grad.addColorStop(1, 'rgba(253,224,71,0)');
          ctx.fillStyle = grad;
          ctx.beginPath(); ctx.arc(p.x, p.y, 44, 0, Math.PI * 2); ctx.fill();
        }
        ctx.beginPath(); ctx.arc(p.x, p.y, 5, 0, Math.PI * 2);
        ctx.fillStyle = el.type === 'light' ? '#fbbf24' : (el.type === 'switchItem' ? '#34d399' : '#38bdf8');
        ctx.fill();
      }

      comments.forEach((c, idx) => {
        const p = projectPt(c.x, c.y, 20);
        ctx.beginPath(); ctx.arc(p.x, p.y, 10, 0, Math.PI * 2);
        ctx.fillStyle = '#ef4444'; ctx.fill();
        ctx.fillStyle = '#fff'; ctx.font = 'bold 11px sans-serif'; ctx.textAlign = 'center';
        ctx.fillText(String(idx + 1), p.x, p.y + 4);
      });
    }

    canvas.addEventListener('mousedown', (e) => {
      if (pinMode) {
        const rect = canvas.getBoundingClientRect();
        const wPos = screenToWorld2D(e.clientX - rect.left, e.clientY - rect.top);
        const text = prompt('Комментарий к точке плана:');
        if (text && text.trim()) {
          comments.push({ x: wPos.x, y: wPos.y, text: text.trim() });
          try { localStorage.setItem(STORAGE_KEY, JSON.stringify(comments)); } catch (_) {}
          renderCommentsList();
          draw();
        }
        togglePinMode();
        return;
      }
      dragging = true; lastX = e.clientX; lastY = e.clientY;
    });
    window.addEventListener('mouseup', () => { dragging = false; });
    window.addEventListener('mousemove', (e) => {
      if (!dragging) return;
      const dx = e.clientX - lastX, dy = e.clientY - lastY;
      lastX = e.clientX; lastY = e.clientY;
      if (viewMode === '3d') {
        yaw += dx * 0.008;
        pitch = Math.max(0.12, Math.min(1.5, pitch + dy * 0.006));
      } else {
        panX += dx; panY += dy;
      }
      draw();
    });
    canvas.addEventListener('wheel', (e) => {
      e.preventDefault();
      zoom = Math.max(0.25, Math.min(3.5, zoom * (e.deltaY < 0 ? 1.1 : 0.9)));
      draw();
    }, { passive: false });
    window.addEventListener('resize', draw);

    renderRooms();
    renderCommentsList();
    draw();
  </script>
</body>
</html>
''';
  }
}
