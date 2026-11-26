import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../core/geometry/vec2.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/interior_object.dart';
import '../../domain/models/project_document.dart';
import '../../domain/models/wall.dart';
import '../../domain/models/wall_opening.dart';

class ApartmentTemplateSpec {
  final String id;
  final String previewType;
  final String title;
  final String areaBadge;
  final String desc;
  final List<String> tags;
  final Color color;
  final ProjectDocument Function() buildDocument;

  const ApartmentTemplateSpec({
    required this.id,
    required this.previewType,
    required this.title,
    required this.areaBadge,
    required this.desc,
    required this.tags,
    required this.color,
    required this.buildDocument,
  });
}

Future<bool> confirmTemplateOverwrite(
  BuildContext context,
  AppController controller,
) async {
  final doc = controller.docStore.document;
  final hasExisting = doc.walls.isNotEmpty ||
      doc.objects.isNotEmpty ||
      doc.openings.isNotEmpty ||
      doc.electricalItems.isNotEmpty ||
      doc.customDimensions.isNotEmpty;
  if (!hasExisting) return true;

  final isDark = controller.uiStore.isDarkTheme;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      title: const Text('Загрузить шаблон?'),
      content: const Text(
        'Текущий чертёж будет заменён выбранным шаблоном. Действие можно отменить через Ctrl+Z.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Загрузить'),
        ),
      ],
    ),
  );
  return confirmed == true;
}

Future<void> applyTemplateWithConfirm(
  BuildContext context,
  AppController controller,
  ApartmentTemplateSpec spec,
) async {
  final ok = await confirmTemplateOverwrite(context, controller);
  if (!ok) return;
  controller.loadTemplate(spec.buildDocument());
  controller.uiStore.setActiveDockFlyout(ActiveDockFlyout.none);
}

final List<ApartmentTemplateSpec> kApartmentTemplates = [
  ApartmentTemplateSpec(
    id: 'studio',
    previewType: 'studio',
    title: 'Студия (34.56 м²)',
    areaBadge: '34.56 м²',
    desc: 'Прихожая, санузел, кухонный фронт, обеденная зона и гостиная.',
    tags: const ['Студия', 'Кухня', 'Ванная'],
    color: const Color(0xFF0D99FF),
    buildDocument: _buildStudioDocument,
  ),
  ApartmentTemplateSpec(
    id: 'one_room',
    previewType: 'one_room',
    title: '1-комнатная квартира (50.4 м²)',
    areaBadge: '50.4 м²',
    desc: 'Спальня с гардеробом, кухня-столовая, раздельный санузел.',
    tags: const ['1 комната', 'Спальня'],
    color: const Color(0xFF8B5CF6),
    buildDocument: _build1RoomDocument,
  ),
  ApartmentTemplateSpec(
    id: 'two_room',
    previewType: 'two_room',
    title: '2-комнатная / Евро-3 (68.25 м²)',
    areaBadge: '68.25 м²',
    desc: 'Мастер-спальня, кабинет/детская, большая кухня-гостиная с ТВ-зоной.',
    tags: const ['2 спальни', 'Евро-3', 'Гостиная'],
    color: const Color(0xFF10B981),
    buildDocument: _build2RoomDocument,
  ),
  ApartmentTemplateSpec(
    id: 'kitchen_living',
    previewType: 'kitchen_living',
    title: 'Кухня-гостиная с островом (31.5 м²)',
    areaBadge: '31.5 м²',
    desc: 'Гарнитур, остров с баром, обеденная группа и лаунж-диван.',
    tags: const ['Кухня', 'Остров', 'Open-space'],
    color: const Color(0xFFF59E0B),
    buildDocument: _buildKitchenLivingDocument,
  ),
  ApartmentTemplateSpec(
    id: 'bathroom',
    previewType: 'bathroom',
    title: 'Ванная комната люкс (8.16 м²)',
    areaBadge: '8.16 м²',
    desc: 'Отдельностоящая ванна, душевой трап, инсталляция, двойная тумба.',
    tags: const ['Санузел', 'Ванная', 'Люкс'],
    color: const Color(0xFF06B6D4),
    buildDocument: _buildBathroomLuxuryDocument,
  ),
  ApartmentTemplateSpec(
    id: 'office',
    previewType: 'office',
    title: 'Рабочий кабинет / Офис (20.8 м²)',
    areaBadge: '20.8 м²',
    desc: 'Стол руководителя с креслом, стеллаж-библиотека, диван и столик.',
    tags: const ['Офис', 'Кабинет'],
    color: const Color(0xFF6366F1),
    buildDocument: _buildOfficeDocument,
  ),
  ApartmentTemplateSpec(
    id: 'standard_room',
    previewType: 'standard_room',
    title: 'Спальня 5 × 3.6 м (18 м²)',
    areaBadge: '18 м²',
    desc: 'Прямоугольная комната с двуспальной кроватью и шкафом-купе.',
    tags: const ['Спальня', 'Комната'],
    color: const Color(0xFF84CC16),
    buildDocument: _buildStandardRoomDocument,
  ),
];

ProjectDocument _buildStudioDocument() {
  final doc = ProjectDocument();
  const p1 = Vec2(100, 100);
  const p2 = Vec2(820, 100);
  const p3 = Vec2(820, 580);
  const p4 = Vec2(100, 580);

  doc.walls.addAll([
    Wall(p1, p2, thicknessCm: 25),
    Wall(p2, p3, thicknessCm: 25),
    Wall(p3, p4, thicknessCm: 25),
    Wall(p4, p1, thicknessCm: 25),
    Wall(const Vec2(340, 100), const Vec2(340, 320), thicknessCm: 15),
    Wall(const Vec2(340, 320), const Vec2(100, 320), thicknessCm: 15),
  ]);

  doc.openings.addAll([
    WallOpening(
      type: OpeningType.door,
      subtypeName: 'Дверь санузла',
      position: const Vec2(340, 210),
      rotation: math.pi / 2,
      widthMeters: 0.8,
    ),
    WallOpening(
      type: OpeningType.door,
      subtypeName: 'Входная дверь',
      position: const Vec2(100, 450),
      rotation: math.pi / 2,
      widthMeters: 0.95,
    ),
    WallOpening(
      type: OpeningType.window,
      subtypeName: 'Окно панорамное',
      position: const Vec2(820, 340),
      rotation: math.pi / 2,
      widthMeters: 2.2,
    ),
  ]);

  doc.objects.addAll([
    InteriorObject(
      category: 'plumbing',
      name: 'Ванна акриловая',
      position: const Vec2(190, 160),
      widthMeters: 1.7,
      depthMeters: 0.75,
    ),
    InteriorObject(
      category: 'plumbing',
      name: 'Унитаз-инсталляция',
      position: const Vec2(300, 155),
      rotationDeg: 90,
      widthMeters: 0.4,
      depthMeters: 0.65,
    ),
    InteriorObject(
      category: 'plumbing',
      name: 'Раковина с тумбой',
      position: const Vec2(300, 270),
      rotationDeg: 90,
      widthMeters: 0.7,
      depthMeters: 0.5,
    ),
    InteriorObject(
      category: 'kitchen',
      name: 'Кухонный гарнитур',
      position: const Vec2(490, 145),
      widthMeters: 2.4,
      depthMeters: 0.6,
    ),
    InteriorObject(
      category: 'kitchen',
      name: 'Холодильник',
      position: const Vec2(660, 145),
      widthMeters: 0.65,
      depthMeters: 0.65,
    ),
    InteriorObject(
      category: 'tables_chairs',
      name: 'Стол обеденный',
      position: const Vec2(550, 280),
      widthMeters: 1.4,
      depthMeters: 0.85,
    ),
    InteriorObject(
      category: 'living_room',
      name: 'Диван прямой',
      position: const Vec2(570, 500),
      rotationDeg: 180,
      widthMeters: 2.2,
      depthMeters: 0.95,
    ),
    InteriorObject(
      category: 'storage',
      name: 'Шкаф-купе',
      position: const Vec2(230, 520),
      rotationDeg: 180,
      widthMeters: 2.0,
      depthMeters: 0.6,
    ),
  ]);

  doc.rebuildAutoZones();
  return doc;
}

ProjectDocument _build2RoomDocument() {
  final doc = ProjectDocument();
  const p1 = Vec2(80, 80);
  const p2 = Vec2(1130, 80);
  const p3 = Vec2(1130, 730);
  const p4 = Vec2(80, 730);

  doc.walls.addAll([
    Wall(p1, p2, thicknessCm: 25),
    Wall(p2, p3, thicknessCm: 25),
    Wall(p3, p4, thicknessCm: 25),
    Wall(p4, p1, thicknessCm: 25),
    Wall(const Vec2(520, 80), const Vec2(520, 420), thicknessCm: 15),
    Wall(const Vec2(80, 420), const Vec2(520, 420), thicknessCm: 15),
    Wall(const Vec2(800, 80), const Vec2(800, 360), thicknessCm: 15),
    Wall(const Vec2(520, 360), const Vec2(800, 360), thicknessCm: 15),
    Wall(const Vec2(80, 560), const Vec2(340, 560), thicknessCm: 15),
    Wall(const Vec2(340, 560), const Vec2(340, 730), thicknessCm: 15),
  ]);

  doc.openings.addAll([
    WallOpening(
      type: OpeningType.door,
      subtypeName: 'Входная дверь',
      position: const Vec2(80, 480),
      rotation: math.pi / 2,
      widthMeters: 0.95,
    ),
    WallOpening(
      type: OpeningType.door,
      subtypeName: 'Дверь спальни',
      position: const Vec2(380, 420),
      rotation: 0,
      widthMeters: 0.85,
    ),
    WallOpening(
      type: OpeningType.door,
      subtypeName: 'Дверь кабинета',
      position: const Vec2(620, 360),
      rotation: 0,
      widthMeters: 0.85,
    ),
    WallOpening(
      type: OpeningType.door,
      subtypeName: 'Дверь санузла',
      position: const Vec2(210, 560),
      rotation: 0,
      widthMeters: 0.8,
    ),
    WallOpening(
      type: OpeningType.window,
      subtypeName: 'Окно спальни',
      position: const Vec2(280, 80),
      rotation: 0,
      widthMeters: 1.8,
    ),
    WallOpening(
      type: OpeningType.window,
      subtypeName: 'Окно кабинета',
      position: const Vec2(950, 80),
      rotation: 0,
      widthMeters: 1.6,
    ),
    WallOpening(
      type: OpeningType.window,
      subtypeName: 'Панорамное окно гостиной',
      position: const Vec2(1130, 550),
      rotation: math.pi / 2,
      widthMeters: 2.4,
    ),
  ]);

  doc.objects.addAll([
    InteriorObject(
      category: 'bedroom',
      name: 'Кровать двуспальная',
      position: const Vec2(280, 220),
      rotationDeg: 90,
      widthMeters: 1.8,
      depthMeters: 2.1,
    ),
    InteriorObject(
      category: 'storage',
      name: 'Шкаф-купе',
      position: const Vec2(460, 220),
      rotationDeg: 90,
      widthMeters: 2.2,
      depthMeters: 0.65,
    ),
    InteriorObject(
      category: 'living_room',
      name: 'Диван компактный',
      position: const Vec2(660, 200),
      rotationDeg: 90,
      widthMeters: 1.8,
      depthMeters: 0.85,
    ),
    InteriorObject(
      category: 'tables_chairs',
      name: 'Рабочий стол',
      position: const Vec2(950, 150),
      rotationDeg: 0,
      widthMeters: 1.5,
      depthMeters: 0.75,
    ),
    InteriorObject(
      category: 'kitchen',
      name: 'Кухонный гарнитур угловой',
      position: const Vec2(600, 670),
      rotationDeg: 180,
      widthMeters: 3.2,
      depthMeters: 0.6,
    ),
    InteriorObject(
      category: 'tables_chairs',
      name: 'Обеденный стол со стульями',
      position: const Vec2(700, 520),
      widthMeters: 1.5,
      depthMeters: 0.9,
    ),
    InteriorObject(
      category: 'living_room',
      name: 'Угловой диван',
      position: const Vec2(980, 520),
      rotationDeg: 270,
      widthMeters: 2.6,
      depthMeters: 1.8,
    ),
    InteriorObject(
      category: 'appliances',
      name: 'ТВ и тумба',
      position: const Vec2(820, 420),
      rotationDeg: 0,
      widthMeters: 1.6,
      depthMeters: 0.45,
    ),
    InteriorObject(
      category: 'plumbing',
      name: 'Ванна акриловая',
      position: const Vec2(170, 680),
      rotationDeg: 180,
      widthMeters: 1.7,
      depthMeters: 0.75,
    ),
    InteriorObject(
      category: 'plumbing',
      name: 'Унитаз-инсталляция',
      position: const Vec2(300, 630),
      rotationDeg: 270,
      widthMeters: 0.42,
      depthMeters: 0.65,
    ),
    InteriorObject(
      category: 'plumbing',
      name: 'Раковина с тумбой',
      position: const Vec2(140, 590),
      rotationDeg: 90,
      widthMeters: 0.8,
      depthMeters: 0.5,
    ),
  ]);

  doc.rebuildAutoZones();
  return doc;
}

ProjectDocument _buildKitchenLivingDocument() {
  final doc = ProjectDocument();
  const p1 = Vec2(100, 100);
  const p2 = Vec2(850, 100);
  const p3 = Vec2(850, 520);
  const p4 = Vec2(100, 520);

  doc.walls.addAll([
    Wall(p1, p2, thicknessCm: 25),
    Wall(p2, p3, thicknessCm: 25),
    Wall(p3, p4, thicknessCm: 25),
    Wall(p4, p1, thicknessCm: 25),
  ]);

  doc.openings.addAll([
    WallOpening(
      type: OpeningType.door,
      subtypeName: 'Дверь в коридор',
      position: const Vec2(100, 310),
      rotation: math.pi / 2,
      widthMeters: 0.9,
    ),
    WallOpening(
      type: OpeningType.window,
      subtypeName: 'Панорамное окно в пол',
      position: const Vec2(850, 310),
      rotation: math.pi / 2,
      widthMeters: 2.6,
    ),
    WallOpening(
      type: OpeningType.window,
      subtypeName: 'Окно над мойкой',
      position: const Vec2(320, 100),
      rotation: 0,
      widthMeters: 1.4,
    ),
  ]);

  doc.objects.addAll([
    InteriorObject(
      category: 'kitchen',
      name: 'Кухонный фронт с техникой',
      position: const Vec2(350, 140),
      widthMeters: 3.4,
      depthMeters: 0.6,
    ),
    InteriorObject(
      category: 'kitchen',
      name: 'Кухонный остров с баром',
      position: const Vec2(350, 260),
      widthMeters: 2.0,
      depthMeters: 0.9,
    ),
    InteriorObject(
      category: 'tables_chairs',
      name: 'Обеденный стол (6 персон)',
      position: const Vec2(620, 210),
      widthMeters: 1.8,
      depthMeters: 0.9,
    ),
    InteriorObject(
      category: 'living_room',
      name: 'Большой диван',
      position: const Vec2(550, 450),
      rotationDeg: 180,
      widthMeters: 2.8,
      depthMeters: 1.0,
    ),
    InteriorObject(
      category: 'living_room',
      name: 'Журнальный столик',
      position: const Vec2(550, 360),
      widthMeters: 1.1,
      depthMeters: 0.6,
    ),
    InteriorObject(
      category: 'appliances',
      name: 'ТВ-консоль',
      position: const Vec2(230, 460),
      rotationDeg: 180,
      widthMeters: 1.8,
      depthMeters: 0.45,
    ),
  ]);

  doc.rebuildAutoZones();
  return doc;
}

ProjectDocument _buildBathroomLuxuryDocument() {
  final doc = ProjectDocument();
  const p1 = Vec2(120, 120);
  const p2 = Vec2(460, 120);
  const p3 = Vec2(460, 360);
  const p4 = Vec2(120, 360);

  doc.walls.addAll([
    Wall(p1, p2, thicknessCm: 20),
    Wall(p2, p3, thicknessCm: 20),
    Wall(p3, p4, thicknessCm: 20),
    Wall(p4, p1, thicknessCm: 20),
    Wall(const Vec2(340, 120), const Vec2(340, 220), thicknessCm: 8),
  ]);

  doc.openings.add(
    WallOpening(
      type: OpeningType.door,
      subtypeName: 'Дверь скрытого монтажа',
      position: const Vec2(120, 240),
      rotation: math.pi / 2,
      widthMeters: 0.8,
    ),
  );

  doc.objects.addAll([
    InteriorObject(
      category: 'plumbing',
      name: 'Отдельностоящая ванна',
      position: const Vec2(240, 305),
      rotationDeg: 180,
      widthMeters: 1.75,
      depthMeters: 0.8,
    ),
    InteriorObject(
      category: 'plumbing',
      name: 'Подвесная тумба с 2 раковинами',
      position: const Vec2(230, 155),
      widthMeters: 1.4,
      depthMeters: 0.52,
    ),
    InteriorObject(
      category: 'plumbing',
      name: 'Тропический душ',
      position: const Vec2(400, 165),
      widthMeters: 0.9,
      depthMeters: 0.9,
    ),
    InteriorObject(
      category: 'plumbing',
      name: 'Инсталляция с безободковым унитазом',
      position: const Vec2(410, 310),
      rotationDeg: 270,
      widthMeters: 0.42,
      depthMeters: 0.65,
    ),
  ]);

  doc.rebuildAutoZones();
  return doc;
}

ProjectDocument _buildOfficeDocument() {
  final doc = ProjectDocument();
  const p1 = Vec2(100, 100);
  const p2 = Vec2(620, 100);
  const p3 = Vec2(620, 500);
  const p4 = Vec2(100, 500);

  doc.walls.addAll([
    Wall(p1, p2, thicknessCm: 20),
    Wall(p2, p3, thicknessCm: 20),
    Wall(p3, p4, thicknessCm: 20),
    Wall(p4, p1, thicknessCm: 20),
  ]);

  doc.openings.addAll([
    WallOpening(
      type: OpeningType.door,
      subtypeName: 'Дверь кабинета',
      position: const Vec2(100, 300),
      rotation: math.pi / 2,
      widthMeters: 0.9,
    ),
    WallOpening(
      type: OpeningType.window,
      subtypeName: 'Панорамное окно',
      position: const Vec2(620, 300),
      rotation: math.pi / 2,
      widthMeters: 2.2,
    ),
  ]);

  doc.objects.addAll([
    InteriorObject(
      category: 'tables_chairs',
      name: 'Массивный стол руководителя',
      position: const Vec2(450, 220),
      widthMeters: 1.9,
      depthMeters: 0.9,
    ),
    InteriorObject(
      category: 'tables_chairs',
      name: 'Эргономичное кресло',
      position: const Vec2(450, 155),
      widthMeters: 0.65,
      depthMeters: 0.65,
    ),
    InteriorObject(
      category: 'storage',
      name: 'Стеллаж-библиотека',
      position: const Vec2(230, 140),
      widthMeters: 2.2,
      depthMeters: 0.45,
    ),
    InteriorObject(
      category: 'living_room',
      name: 'Кожаный диван для гостей',
      position: const Vec2(360, 440),
      rotationDeg: 180,
      widthMeters: 2.0,
      depthMeters: 0.85,
    ),
    InteriorObject(
      category: 'tables_chairs',
      name: 'Журнальный стол переговорный',
      position: const Vec2(360, 360),
      widthMeters: 0.9,
      depthMeters: 0.6,
    ),
  ]);

  doc.rebuildAutoZones();
  return doc;
}

ProjectDocument _build1RoomDocument() {
  final doc = ProjectDocument();
  const p1 = Vec2(80, 80);
  const p2 = Vec2(980, 80);
  const p3 = Vec2(980, 640);
  const p4 = Vec2(80, 640);

  doc.walls.addAll([
    Wall(p1, p2, thicknessCm: 25),
    Wall(p2, p3, thicknessCm: 25),
    Wall(p3, p4, thicknessCm: 25),
    Wall(p4, p1, thicknessCm: 25),
    Wall(const Vec2(530, 80), const Vec2(530, 640), thicknessCm: 15),
    Wall(const Vec2(80, 340), const Vec2(530, 340), thicknessCm: 15),
    Wall(const Vec2(320, 80), const Vec2(320, 340), thicknessCm: 15),
  ]);

  doc.openings.addAll([
    WallOpening(
      type: OpeningType.door,
      subtypeName: 'Входная дверь',
      position: const Vec2(80, 210),
      rotation: math.pi / 2,
      widthMeters: 0.95,
    ),
    WallOpening(
      type: OpeningType.door,
      subtypeName: 'Дверь в спальню',
      position: const Vec2(530, 210),
      rotation: math.pi / 2,
      widthMeters: 0.85,
    ),
    WallOpening(
      type: OpeningType.door,
      subtypeName: 'Дверь на кухню',
      position: const Vec2(430, 340),
      rotation: 0,
      widthMeters: 0.85,
    ),
    WallOpening(
      type: OpeningType.door,
      subtypeName: 'Дверь в санузел',
      position: const Vec2(320, 210),
      rotation: math.pi / 2,
      widthMeters: 0.75,
    ),
    WallOpening(
      type: OpeningType.window,
      subtypeName: 'Окно спальни',
      position: const Vec2(980, 360),
      rotation: math.pi / 2,
      widthMeters: 1.8,
    ),
    WallOpening(
      type: OpeningType.window,
      subtypeName: 'Окно кухни',
      position: const Vec2(280, 640),
      rotation: 0,
      widthMeters: 1.5,
    ),
  ]);

  doc.objects.addAll([
    InteriorObject(
      category: 'bedroom',
      name: 'Кровать двуспальная',
      position: const Vec2(780, 230),
      rotationDeg: 90,
      widthMeters: 1.8,
      depthMeters: 2.05,
    ),
    InteriorObject(
      category: 'storage',
      name: 'Шкаф-купе',
      position: const Vec2(740, 580),
      rotationDeg: 180,
      widthMeters: 2.4,
      depthMeters: 0.6,
    ),
    InteriorObject(
      category: 'kitchen',
      name: 'Кухонный гарнитур',
      position: const Vec2(230, 390),
      widthMeters: 2.6,
      depthMeters: 0.6,
    ),
    InteriorObject(
      category: 'tables_chairs',
      name: 'Стол обеденный',
      position: const Vec2(240, 520),
      widthMeters: 1.4,
      depthMeters: 0.85,
    ),
    InteriorObject(
      category: 'plumbing',
      name: 'Ванна акриловая',
      position: const Vec2(170, 140),
      widthMeters: 1.7,
      depthMeters: 0.75,
    ),
    InteriorObject(
      category: 'plumbing',
      name: 'Унитаз-инсталляция',
      position: const Vec2(280, 150),
      rotationDeg: 90,
      widthMeters: 0.4,
      depthMeters: 0.65,
    ),
  ]);

  doc.rebuildAutoZones();
  return doc;
}

ProjectDocument _buildStandardRoomDocument() {
  final doc = ProjectDocument();
  const p1 = Vec2(120, 120);
  const p2 = Vec2(620, 120);
  const p3 = Vec2(620, 480);
  const p4 = Vec2(120, 480);

  doc.walls.addAll([
    Wall(p1, p2, thicknessCm: 20),
    Wall(p2, p3, thicknessCm: 20),
    Wall(p3, p4, thicknessCm: 20),
    Wall(p4, p1, thicknessCm: 20),
  ]);

  doc.openings.addAll([
    WallOpening(
      type: OpeningType.window,
      subtypeName: 'Окно',
      position: const Vec2(370, 120),
      rotation: 0,
      widthMeters: 1.6,
    ),
    WallOpening(
      type: OpeningType.door,
      subtypeName: 'Дверь',
      position: const Vec2(120, 300),
      rotation: math.pi / 2,
      widthMeters: 0.9,
    ),
  ]);

  doc.objects.addAll([
    InteriorObject(
      category: 'bedroom',
      name: 'Кровать двуспальная',
      position: const Vec2(470, 300),
      rotationDeg: 90,
      widthMeters: 1.8,
      depthMeters: 2.05,
    ),
    InteriorObject(
      category: 'storage',
      name: 'Шкаф-купе',
      position: const Vec2(280, 440),
      rotationDeg: 180,
      widthMeters: 1.8,
      depthMeters: 0.6,
    ),
  ]);

  doc.rebuildAutoZones();
  return doc;
}
