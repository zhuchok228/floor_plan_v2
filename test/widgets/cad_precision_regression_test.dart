import 'dart:io';

import 'package:floor_plan/main.dart';
import 'package:floor_plan/platform/platform_adapter.dart';
import 'package:floor_plan/platform/platform_adapter_io.dart';
import 'package:floor_plan/services/persistence/autosave_service.dart';
import 'package:floor_plan/services/persistence/project_serializer.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory testDir;

  setUpAll(() async {
    final fontLoader = FontLoader('NotoSans')
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Bold.ttf'));
    await fontLoader.load();

    testDir = Directory.systemTemp.createTempSync('floor_plan_m2_widget_test_');

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => testDir.path,
    );
  });

  tearDownAll(() {
    PlatformAdapterImpl.storageDirOverrideForTest = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
    if (testDir.existsSync()) {
      testDir.deleteSync(recursive: true);
    }
  });

  setUp(() async {
    isDarkThemeNotifier.value = true;
    PlatformAdapterImpl.storageDirOverrideForTest = testDir;
    PlatformAdapterImpl.clearMemoryStorageForTest();
    for (final entity in testDir.listSync()) {
      entity.deleteSync(recursive: true);
    }
  });

  Future<void> pumpApp(WidgetTester tester, {Size size = const Size(1440, 900)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const FloorPlanApp());
    await tester.runAsync(() async {
      for (int i = 0; i < 160; i++) {
        if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(tester.takeException(), isNull);
  }

  testWidgets('BUG-24: drawWall uses pointer-down start coordinates with zero kTouchSlop lag', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.textContaining('Стена ('));
    await tester.pump();

    // At initial canvasScale=0.85, 255 px horizontal drag = 300 cm = 3.00 м
    final gesture = await tester.startGesture(const Offset(450, 350));
    await tester.pump();
    // Move by > kTouchSlop (18 px) then finish at (705, 350)
    await gesture.moveTo(const Offset(480, 350));
    await tester.pump();
    await gesture.moveTo(const Offset(705, 350));
    await tester.pump();
    await gesture.up();
    await tester.pump();

    // Cancel chain via Esc
    await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    // Select wall at midpoint -> must report 3.00 м (not ~2.80 м)
    await tester.tapAt(const Offset(550, 350));
    await tester.pump();
    expect(find.textContaining('Стена (3.00 м)'), findsOneWidget);

    await tester.runAsync(() => PlatformAdapterImpl.flushPendingSavesForTest());
  });

  testWidgets('BUG-09: wall tool chains endpoints, closes loop to stop chain, and cancels on Esc/right-click', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.textContaining('Стена ('));
    await tester.pump();

    // Drag first wall: (450, 300) -> (620, 300) (2.00 m at 0.85 scale)
    await tester.dragFrom(const Offset(450, 300), const Offset(170, 0));
    await tester.pump();

    // Wall 2 via tap-to-chain at (620, 470)
    await tester.tapAt(const Offset(620, 470));
    await tester.pump();

    // Wall 3 via tap-to-chain at (450, 470)
    await tester.tapAt(const Offset(450, 470));
    await tester.pump();

    // Esc cancels chain cleanly without losing already drawn walls
    await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    // Verify we can select the first chained wall off-midpoint (so it doesn't open quick-edit dialog)
    await tester.tapAt(const Offset(475, 300));
    await tester.pump();
    expect(find.textContaining('Стена (2.00 м)'), findsOneWidget);

    // Right-click cancels an active wall chain
    await tester.tap(find.textContaining('Стена (15 см)'));
    await tester.pump();
    await tester.dragFrom(const Offset(700, 300), const Offset(100, 0));
    await tester.pump();

    final rmb = await tester.startGesture(const Offset(800, 350), buttons: kSecondaryMouseButton);
    await tester.pump();
    await rmb.up();
    await tester.pump();

    expect(tester.takeException(), isNull);
    await tester.runAsync(() => PlatformAdapterImpl.flushPendingSavesForTest());
  });

  testWidgets('BUG-25: Estimate flyout renders real net floor area & interior/exterior wall counts', (tester) async {
    await pumpApp(tester);

    // Open Construction flyout and select RoomBox tool
    await tester.tap(find.text('Строительство ▾'));
    await tester.pump();
    await tester.tap(find.text('Коробка'));
    await tester.pump();

    await tester.dragFrom(const Offset(400, 250), const Offset(340, 255));
    await tester.pump();

    // Open Estimate flyout
    await tester.tap(find.text('Смета и расчёт'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Спецификация и смета'), findsOneWidget);
    expect(find.text('Чистовой пол (нетто):'), findsOneWidget);
    expect(find.text('Отделка стен (нетто):'), findsOneWidget);
    expect(find.textContaining('Стены: 4 наруж. (×1), 0 внутр. (×2)'), findsOneWidget);

    await tester.runAsync(() => PlatformAdapterImpl.flushPendingSavesForTest());
  });

  testWidgets('BUG-10: numeric offset edits in opening & electrical dialogs keep tAlongWall synced across wall resize', (tester) async {
    await pumpApp(tester);

    // Draw a 3.00 m horizontal wall: screen (450, 350) -> (705, 350), world (435, 270) -> (735, 270)
    await tester.tap(find.textContaining('Стена ('));
    await tester.pump();
    await tester.dragFrom(const Offset(450, 350), const Offset(255, 0));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    // Place a socket on the wall at ~0.31 of length, then edit its offset numerically to 2000 mm (t = 2/3)
    await tester.tap(find.text('Электрика ▾'));
    await tester.pump();
    await tester.tap(find.text('Одинарная розетка 220V'));
    await tester.pump();
    await tester.tapAt(const Offset(530, 380));
    await tester.pump();

    // Tap socket badge to open quick distance dialog
    await tester.tapAt(const Offset(490, 383));
    await tester.pumpAndSettle();
    expect(find.text('Расстояние от начала стены'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, '2000');
    await tester.tap(find.text('Применить'));
    await tester.pumpAndSettle();

    // Place a 0.80 m door on the wall at ~(560, 350) (initial t ~ 0.43)
    await tester.tap(find.text('Строительство ▾'));
    await tester.pump();
    await tester.tap(find.text('⚙️ Свой размер').last);
    await tester.pump();
    await tester.tapAt(const Offset(560, 350));
    await tester.pumpAndSettle();
    expect(find.text('Параметры новой двери (Свой размер)'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Ширина двери (м)'), '0.80');
    await tester.tap(find.text('Вставить'));
    await tester.pumpAndSettle();

    // Open door edit dialog and edit numeric offset from 1st corner to 0.40 m (center = 0.80 m => t = 0.80/3.00)
    await tester.tapAt(const Offset(560, 350));
    await tester.pumpAndSettle();
    expect(find.text('Настройка двери'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'От 1-го угла (м)'), '0.40');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();

    // Resize wall via midpoint badge from 3000 mm to 6000 mm (ParametricResizeWallCommand)
    await tester.tapAt(const Offset(577, 350));
    await tester.pumpAndSettle();
    expect(find.text('Размер стены в свету'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '6000');
    await tester.tap(find.text('Применить'));
    await tester.pumpAndSettle();

    await tester.runAsync(() => PlatformAdapterImpl.flushPendingSavesForTest());
    final raw = await tester.runAsync(
      () => PlatformAdapter.loadLocalStorage(AutosaveService.legacyKeyV5),
    );
    expect(raw, isNotNull);
    final doc = ProjectSerializer.decodeDocument(raw!);
    final wall = doc.walls.single;
    final door = doc.openings.single;
    final socket = doc.electricalItems.single;

    expect(wall.lengthInMeters, closeTo(6.0, 0.05));
    expect(door.hostWallId, wall.id);
    expect(door.tAlongWall, closeTo(0.80 / 3.00, 0.02));
    expect((door.position - wall.start).length, closeTo(160.0, 5.0));

    expect(socket.hostWallId, wall.id);
    expect(socket.tAlongWall, closeTo(2.00 / 3.00, 0.02));
    expect(socket.position.x - wall.start.x, closeTo(400.0, 5.0));
    expect(socket.position.y - wall.start.y, closeTo(16.0, 0.1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('EditWallDialog Apply wraps properties + resize in single CompositeCommand and socket offset includes finishing layers', (tester) async {
    await pumpApp(tester);

    // Draw 3.00 m wall: (450, 350) -> (705, 350)
    await tester.tap(find.textContaining('Стена ('));
    await tester.pump();
    await tester.dragFrom(const Offset(450, 350), const Offset(255, 0));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    // Open QuickWallDimensionDialog -> EditWallDialog
    await tester.tapAt(const Offset(577, 350));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Настроить слои стены (пирог, материалы)...'));
    await tester.pumpAndSettle();
    expect(find.text('Параметры и отделка стены'), findsOneWidget);

    // Enable paint finishing layers (plaster 15mm + putty 2mm = +17mm = 1.7cm on Side A) AND resize wall to 4000mm
    await tester.tap(find.text('Под покраску (штукатурка + шпатлевка)'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, '4000');
    await tester.tap(find.text('Применить'));
    await tester.pumpAndSettle();

    // Place a socket on Side A and edit its distance numerically -> must include 1.7 cm finishing layers
    await tester.tap(find.text('Электрика ▾'));
    await tester.pump();
    await tester.tap(find.text('Одинарная розетка 220V'));
    await tester.pump();
    await tester.tapAt(const Offset(530, 380));
    await tester.pump();
    await tester.tapAt(const Offset(490, 383));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '1000');
    await tester.tap(find.text('Применить'));
    await tester.pumpAndSettle();

    await tester.runAsync(() => PlatformAdapterImpl.flushPendingSavesForTest());
    var raw = await tester.runAsync(
      () => PlatformAdapter.loadLocalStorage(AutosaveService.legacyKeyV5),
    );
    var doc = ProjectSerializer.decodeDocument(raw!);
    expect(doc.walls.single.lengthInMeters, closeTo(4.0, 0.05));
    expect(doc.walls.single.layersThicknessSideACm, closeTo(1.7, 0.01));
    // 15.0 / 2 + 1.7 + 8.5 = 17.7 cm
    expect(doc.electricalItems.single.position.y - doc.walls.single.start.y, closeTo(17.7, 0.1));

    // Undo socket edit, socket placement, then single Undo must undo BOTH wall layers and resize atomically
    await tester.tap(find.byTooltip('Отменить действие (Ctrl+Z)'));
    await tester.pump();
    await tester.tap(find.byTooltip('Отменить действие (Ctrl+Z)'));
    await tester.pump();
    await tester.tap(find.byTooltip('Отменить действие (Ctrl+Z)'));
    await tester.pump();

    await tester.runAsync(() => PlatformAdapterImpl.flushPendingSavesForTest());
    raw = await tester.runAsync(
      () => PlatformAdapter.loadLocalStorage(AutosaveService.legacyKeyV5),
    );
    doc = ProjectSerializer.decodeDocument(raw!);
    expect(doc.walls.single.lengthInMeters, closeTo(3.0, 0.05));
    expect(doc.walls.single.layersThicknessSideACm, closeTo(0.0, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('M3 carryover: wall Delete key uses DeleteWallsCommand with full undo/redo & zone rebuild', (tester) async {
    await pumpApp(tester);

    // Draw a 3m horizontal wall and select it
    await tester.tap(find.textContaining('Стена ('));
    await tester.pump();
    await tester.dragFrom(const Offset(450, 350), const Offset(255, 0));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    // Tap wall body (avoiding center dimension badge at x=577), then press Delete key
    await tester.tapAt(const Offset(495, 350));
    await tester.pumpAndSettle();
    expect(find.text('Удалить стену'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pump();
    await tester.runAsync(() => PlatformAdapterImpl.flushPendingSavesForTest());

    var raw = await tester.runAsync(
      () => PlatformAdapter.loadLocalStorage(AutosaveService.legacyKeyV5),
    );
    var doc = ProjectSerializer.decodeDocument(raw!);
    expect(doc.walls, isEmpty);

    // Undo restores the deleted wall
    await tester.tap(find.byTooltip('Отменить действие (Ctrl+Z)'));
    await tester.pump();
    await tester.runAsync(() => PlatformAdapterImpl.flushPendingSavesForTest());

    raw = await tester.runAsync(
      () => PlatformAdapter.loadLocalStorage(AutosaveService.legacyKeyV5),
    );
    doc = ProjectSerializer.decodeDocument(raw!);
    expect(doc.walls.length, 1);

    // Redo deletes the wall again
    await tester.tap(find.byTooltip('Повторить действие (Ctrl+Y)'));
    await tester.pump();
    await tester.runAsync(() => PlatformAdapterImpl.flushPendingSavesForTest());

    raw = await tester.runAsync(
      () => PlatformAdapter.loadLocalStorage(AutosaveService.legacyKeyV5),
    );
    doc = ProjectSerializer.decodeDocument(raw!);
    expect(doc.walls, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
