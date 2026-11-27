import 'dart:io';

import 'package:floor_plan/main.dart';
import 'package:floor_plan/platform/platform_adapter.dart';
import 'package:floor_plan/platform/platform_adapter_io.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory testRootDir;
  late Directory testSupportDir;
  late Directory testDocsDir;

  setUpAll(() async {
    final fontLoader = FontLoader('NotoSans')
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Bold.ttf'));
    await fontLoader.load();

    testRootDir = Directory.systemTemp.createTempSync('floor_plan_m1_test_');
    testSupportDir = Directory('${testRootDir.path}${Platform.pathSeparator}support')
      ..createSync(recursive: true);
    testDocsDir = Directory('${testRootDir.path}${Platform.pathSeparator}docs')
      ..createSync(recursive: true);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async {
        if (call.method == 'getApplicationSupportDirectory') {
          return testSupportDir.path;
        }
        if (call.method == 'getApplicationDocumentsDirectory') {
          return testDocsDir.path;
        }
        return testRootDir.path;
      },
    );
  });

  tearDownAll(() {
    PlatformAdapterImpl.storageDirOverrideForTest = null;
    PlatformAdapterImpl.documentsDirOverrideForTest = null;
    PlatformAdapterImpl.htmlLauncherOverrideForTest = null;
    PlatformAdapterImpl.savePathOverrideForTest = null;
    PlatformAdapterImpl.shareOverrideForTest = null;
    PlatformAdapterImpl.jsonPickerOverrideForTest = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
    if (testRootDir.existsSync()) {
      testRootDir.deleteSync(recursive: true);
    }
  });

  setUp(() async {
    isDarkThemeNotifier.value = true;
    PlatformAdapterImpl.storageDirOverrideForTest = testSupportDir;
    PlatformAdapterImpl.documentsDirOverrideForTest = testDocsDir;
    PlatformAdapterImpl.htmlLauncherOverrideForTest = (path) async {};
    PlatformAdapterImpl.savePathOverrideForTest = (filename) async =>
        '${testDocsDir.path}${Platform.pathSeparator}$filename';
    PlatformAdapterImpl.shareOverrideForTest = (path, mime) async {};
    PlatformAdapterImpl.jsonPickerOverrideForTest = null;
    PlatformAdapterImpl.clearMemoryStorageForTest();
    for (final entity in testSupportDir.listSync()) {
      entity.deleteSync(recursive: true);
    }
  });

  Future<void> pumpFloorPlanApp(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
  }) async {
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

  Future<void> smoothDrag(
    WidgetTester tester,
    Offset start,
    Offset end,
  ) async {
    final gesture = await tester.startGesture(start);
    const steps = 8;
    for (int i = 1; i <= steps; i++) {
      await gesture.moveTo(Offset.lerp(start, end, i / steps)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pump();
  }

  Future<void> drainAutosaveTimers(WidgetTester tester) async {
    await tester.runAsync(() => PlatformAdapterImpl.flushPendingSavesForTest());
    await tester.pump();
  }

  Future<void> drawWallSegment(
    WidgetTester tester,
    Offset start,
    Offset end,
  ) async {
    await tester.tap(find.textContaining('Стена ('));
    await tester.pump();
    await smoothDrag(tester, start, end);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
  }

  group('1. PlatformAdapter parity (BUG-02, 03, 11)', () {
    test('saveLocalStorage, debounced flush, reload from disk, and clear', () async {
      await PlatformAdapter.saveLocalStorage('m1_test_key', '{"walls":[]}');
      expect(await PlatformAdapter.loadLocalStorage('m1_test_key'), '{"walls":[]}');

      await PlatformAdapterImpl.flushPendingSavesForTest();
      final persistedFile = File(
        '${testSupportDir.path}${Platform.pathSeparator}m1_test_key.json',
      );
      expect(persistedFile.existsSync(), isTrue);

      PlatformAdapterImpl.clearMemoryStorageForTest();
      expect(await PlatformAdapter.loadLocalStorage('m1_test_key'), '{"walls":[]}');

      await PlatformAdapter.clearLocalStorage('m1_test_key');
      expect(await PlatformAdapter.loadLocalStorage('m1_test_key'), isNull);
      expect(persistedFile.existsSync(), isFalse);
    });

    test('downloadBytes, downloadFile and openOrDownloadHtml succeed in headless IO', () async {
      String? launchedPath;
      PlatformAdapterImpl.htmlLauncherOverrideForTest = (p) async {
        launchedPath = p;
      };

      final bytesStatus = await PlatformAdapter.downloadBytes(
        Uint8List.fromList([1, 2, 3, 4]),
        'plan_export.json',
        'application/json',
      );
      expect(bytesStatus, contains('Сохранено:'));
      expect(
        File('${testDocsDir.path}${Platform.pathSeparator}plan_export.json').existsSync(),
        isTrue,
      );

      final htmlStatus = await PlatformAdapter.openOrDownloadHtml(
        'viewer.html',
        '<html><body><h1>План</h1></body></html>',
      );
      expect(htmlStatus, contains('exports/viewer.html'));
      expect(launchedPath, isNotNull);
      expect(File(launchedPath!).existsSync(), isTrue);
    });
  });

  group('2. Opening validation & transactional edit dialogs (BUG-01, 05)', () {
    testWidgets('validates [0.30, 4.00] m in create window/door & preserves Cancel in edit', (tester) async {
      await pumpFloorPlanApp(tester);

      // Select custom window tool
      await tester.tap(find.text('Строительство ▾'));
      await tester.pump();
      await tester.tap(find.text('⚙️ Свой размер').first);
      await tester.pump();

      // Tap canvas to open _showCreateWindowDialog
      await tester.tapAt(const Offset(550, 400));
      await tester.pumpAndSettle();
      expect(find.text('Параметры нового окна'), findsOneWidget);

      // Reject 0.25
      final winWidthField = find.widgetWithText(TextFormField, 'Ширина окна (м)');
      await tester.enterText(winWidthField, '0.25');
      await tester.tap(find.text('Поставить окно'));
      await tester.pump();
      expect(find.text('От 0.30 до 4.00 м'), findsOneWidget);
      expect(find.text('Параметры нового окна'), findsOneWidget);

      // Reject 4.50
      await tester.enterText(winWidthField, '4.50');
      await tester.tap(find.text('Поставить окно'));
      await tester.pump();
      expect(find.text('От 0.30 до 4.00 м'), findsOneWidget);

      // Accept 0.45 and verify inspector Slider renders without assertion
      await tester.enterText(winWidthField, '0.45');
      await tester.tap(find.text('Поставить окно'));
      await tester.pumpAndSettle();
      expect(find.text('Параметры нового окна'), findsNothing);
      expect(find.text('Тип: Окно'), findsOneWidget);
      expect(find.text('45 см'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Select custom door tool
      await tester.tap(find.text('Строительство ▾'));
      await tester.pump();
      await tester.tap(find.text('⚙️ Свой размер').last);
      await tester.pump();

      await tester.tapAt(const Offset(750, 400));
      await tester.pumpAndSettle();
      expect(find.text('Параметры новой двери (Свой размер)'), findsOneWidget);

      final doorWidthField = find.widgetWithText(TextFormField, 'Ширина двери (м)');
      await tester.enterText(doorWidthField, '0.20');
      await tester.tap(find.text('Вставить'));
      await tester.pump();
      expect(find.text('От 0.30 до 4.00 м'), findsOneWidget);

      await tester.enterText(doorWidthField, '0.90');
      await tester.tap(find.text('Вставить'));
      await tester.pumpAndSettle();
      expect(find.text('Тип: Дверь'), findsOneWidget);

      // Reopen door edit dialog and verify FilterChip + Cancel does not mutate model
      await tester.tapAt(const Offset(750, 400));
      await tester.pumpAndSettle();
      expect(find.text('Настройка двери'), findsOneWidget);

      final hingeChip = find.widgetWithText(FilterChip, 'Петли слева/справа');
      expect(tester.widget<FilterChip>(hingeChip).selected, isFalse);
      await tester.tap(hingeChip);
      await tester.pump();
      expect(tester.widget<FilterChip>(hingeChip).selected, isTrue);

      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(750, 400));
      await tester.pumpAndSettle();
      expect(tester.widget<FilterChip>(hingeChip).selected, isFalse);
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('EditWallDialog Cancel keeps +0 mm layers, EditRoomZoneDialog Cancel preserves name, and EditInteriorObjectDialog rejects negative width & preserves Cancel', (tester) async {
      await pumpFloorPlanApp(tester);

      // 1. Fresh wall -> EditWallDialog Cancel preserves +0 mm layers & dark theme texture tile text is dark
      await drawWallSegment(tester, const Offset(450, 350), const Offset(650, 350));
      await tester.tapAt(const Offset(495, 350));
      await tester.pump();
      expect(find.text('+0 мм'), findsOneWidget);
      expect(find.textContaining('Фактическая толщина: 150 мм'), findsOneWidget);

      await tester.tap(find.text('Настроить слои (пирог)'));
      await tester.pumpAndSettle();
      expect(find.text('Параметры и отделка стены'), findsOneWidget);
      expect(find.text('+15 мм'), findsOneWidget);

      final noTexText = tester.widget<Text>(find.text('Без текстуры\n(Базовый цвет)'));
      expect(noTexText.style?.color, const Color(0xFF0F172A));

      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();

      expect(find.text('+0 мм'), findsOneWidget);
      expect(find.textContaining('Фактическая толщина: 150 мм'), findsOneWidget);
      await drainAutosaveTimers(tester);
      final savedJson = await PlatformAdapter.loadLocalStorage('floor_plan_pro_autosave_v5');
      expect(savedJson, isNotNull);
      expect(savedJson, contains('"layersA":[]'));
      expect(savedJson, contains('"layersB":[]'));

      // 2. EditInteriorObjectDialog rejects negative width (-5.0) & preserves Cancel
      await tester.tap(find.text('Мебель / 3D ▾'));
      await tester.pump();
      await tester.tap(find.text('Диван прямой'));
      await tester.pump();
      await tester.tapAt(const Offset(720, 450));
      await tester.pumpAndSettle();
      expect(find.text('Параметры мебели и отступы от стен'), findsOneWidget);

      final objWField = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(TextFormField, '2.20'),
      );
      await tester.enterText(objWField, '-5.0');
      await tester.tap(find.text('Сохранить'));
      await tester.pump();
      expect(find.text('> 0.1 и ≤ 50 м'), findsOneWidget);
      expect(find.text('Параметры мебели и отступы от стен'), findsOneWidget);

      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '2.20'), findsOneWidget);

      // 3. EditRoomZoneDialog Cancel preserves original zone name
      await tester.tap(find.text('Строительство ▾'));
      await tester.pump();
      await tester.tap(find.text('Шаблоны'));
      await tester.pump();
      final templatesScroll = find.descendant(
        of: find.ancestor(
          of: find.text('Шаблоны планировок'),
          matching: find.byType(Column),
        ).first,
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(find.text('18 м²'), 200, scrollable: templatesScroll);
      await tester.tap(find.text('18 м²'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Загрузить'));
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(507, 325));
      await tester.pumpAndSettle();
      expect(find.textContaining('Зона: '), findsOneWidget);
      final zoneNameField = find.byType(TextField).first;
      final originalZoneName = tester.widget<TextField>(zoneNameField).controller!.text;
      expect(originalZoneName, isNotEmpty);
      await tester.enterText(zoneNameField, 'Временное имя');
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(507, 325));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, originalZoneName), findsOneWidget);
      expect(find.text('Временное имя'), findsNothing);
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      await drainAutosaveTimers(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('3. Electrical Inspector & Selection Clearing (BUG-08)', () {
    testWidgets('electrical item opens inspector and placing door clears electrical selection', (tester) async {
      await pumpFloorPlanApp(tester);

      await tester.tap(find.text('Электрика ▾'));
      await tester.pump();
      await tester.tap(find.text('Одинарная розетка 220V'));
      await tester.pump();

      await tester.tapAt(const Offset(600, 380));
      await tester.pump();
      expect(find.text('Группа и параметры'), findsOneWidget);

      // Now place a door preset -> inspector switches to door
      await tester.tap(find.text('Строительство ▾'));
      await tester.pump();
      await tester.tap(find.text('Межкомнатная'));
      await tester.pump();
      await tester.tapAt(const Offset(800, 380));
      await tester.pump();

      expect(find.text('Группа и параметры'), findsNothing);
      expect(find.text('Тип: Дверь'), findsOneWidget);
      expect(find.text('Ширина проема:'), findsOneWidget);
      await drainAutosaveTimers(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('4. Furniture W/D/H Inspector Inputs (BUG-13)', () {
    testWidgets('updates controller when switching furniture and commits width on focus blur', (tester) async {
      await pumpFloorPlanApp(tester);

      // Insert Sofa (2.20 m)
      await tester.tap(find.text('Мебель / 3D ▾'));
      await tester.pump();
      await tester.tap(find.text('Диван прямой'));
      await tester.pump();

      expect(find.widgetWithText(TextField, '2.20'), findsOneWidget);

      // Insert Fridge (0.60 m)
      await tester.tap(find.text('Мебель / 3D ▾'));
      await tester.pump();
      final furnitureScrollable = find.descendant(
        of: find.ancestor(
          of: find.text('Каталог 3D мебели'),
          matching: find.byType(Column),
        ).first,
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('Холодильник'),
        200,
        scrollable: furnitureScrollable,
      );
      await tester.tap(find.text('Холодильник'));
      await tester.pump();

      final widthField = find.widgetWithText(TextField, '0.60').first;
      expect(widthField, findsOneWidget);

      // Edit width to 0.85 and blur by tapping empty canvas (without Enter)
      await tester.enterText(widthField, '0.85');
      await tester.pump();
      await tester.tapAt(const Offset(260, 600));
      await tester.pump();

      // Re-select Fridge at viewport center (720, 450)
      await tester.tapAt(const Offset(720, 450));
      await tester.pumpAndSettle();
      expect(find.text('Параметры мебели и отступы от стен'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(TextField, '0.85'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();

      // Invalid blur in _InspectorDimensionField reverts back to model value (0.85)
      final updatedWidthField = find.widgetWithText(TextField, '0.85').first;
      await tester.enterText(updatedWidthField, 'abc');
      await tester.pump();
      await tester.tap(find.widgetWithText(TextField, '0.65').first);
      await tester.pump();
      await tester.pump();
      expect(find.widgetWithText(TextField, '0.85'), findsOneWidget);
      expect(find.text('abc'), findsNothing);

      // Filter and Settings flyouts stay unobstructed above Property Inspector
      await tester.tap(find.byTooltip('Настройки САПР (единицы мм/м, сетка, стены)'));
      await tester.pump();
      await tester.tap(find.text('200 мм'));
      await tester.pump();
      expect(find.text('Шаг: 20 см'), findsOneWidget);
      final settingsCloseBtn = find.descendant(
        of: find.ancestor(
          of: find.text('Настройки САПР'),
          matching: find.byType(Column),
        ).first,
        matching: find.byIcon(Icons.close),
      );
      await tester.tap(settingsCloseBtn);
      await tester.pump();
      expect(find.text('Настройки САПР'), findsNothing);

      await tester.tap(find.byTooltip('Фильтры и видимость слоёв (мебель, электрика, размеры)'));
      await tester.pump();
      final dimSwitch = find.descendant(
        of: find.ancestor(
          of: find.textContaining('Размеры стен и выноски'),
          matching: find.byType(Row),
        ).first,
        matching: find.byType(Switch),
      );
      expect(tester.widget<Switch>(dimSwitch).value, isTrue);
      await tester.tap(dimSwitch);
      await tester.pump();
      expect(tester.widget<Switch>(dimSwitch).value, isFalse);

      await drainAutosaveTimers(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('5. Clear All & Multi-Select Electrical (BUG-14, 16)', () {
    testWidgets('clear all resets custom dimension and marquee deletes multiple electrical items', (tester) async {
      await pumpFloorPlanApp(tester);

      // Draw a custom dimension line
      await tester.tap(find.text('Размер'));
      await tester.pump();
      await smoothDrag(tester, const Offset(450, 350), const Offset(650, 350));

      await tester.tap(find.text('Выделение'));
      await tester.pump();
      await tester.tapAt(const Offset(550, 350));
      await tester.pump();
      expect(find.text('Размерная линия'), findsOneWidget);

      // Tap Clear All -> confirm
      await tester.tap(find.byTooltip('Очистить всё'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Очистить всё'));
      await tester.pumpAndSettle();
      expect(find.text('Размерная линия'), findsNothing);

      // Place 2 electrical items and marquee-select them
      await tester.tap(find.text('Электрика ▾'));
      await tester.pump();
      await tester.tap(find.text('Одинарная розетка 220V'));
      await tester.pump();
      await tester.tapAt(const Offset(500, 350));
      await tester.pump();

      await tester.tap(find.text('Электрика ▾'));
      await tester.pump();
      await tester.tap(find.text('Одинарная розетка 220V'));
      await tester.pump();
      await tester.tapAt(const Offset(560, 350));
      await tester.pump();

      // Marquee drag around (500, 350) and (560, 350)
      await smoothDrag(tester, const Offset(440, 300), const Offset(620, 410));

      expect(find.text('Выделено: 2 элементов'), findsOneWidget);
      await tester.tap(find.text('Удалить (Del)'));
      await tester.pump();
      expect(find.text('Выделено: 2 элементов'), findsNothing);
      expect(find.text('Группа и параметры'), findsNothing);
      await drainAutosaveTimers(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('6. Shortcut Guard, Wall Delete Autosave, JSON Bool & HTML Escaping (BUG-29)', () {
    testWidgets('blocks Space behind modal, autosaves wall delete, rejects bad JSON & escapes HTML', (tester) async {
      await pumpFloorPlanApp(tester);

      // Open Keyboard Shortcuts modal and press Space -> 3D must NOT activate
      await tester.tap(find.text('Клавиши'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(find.text('Вид стен:'), findsNothing);
      await tester.tap(find.text('Понятно'));
      await tester.pumpAndSettle();

      // Draw a wall, select its body (avoiding center dimension badge at x=550), delete via Delete key -> verify autosave updated
      await drawWallSegment(tester, const Offset(450, 350), const Offset(650, 350));
      await tester.tapAt(const Offset(495, 350));
      await tester.pump();
      expect(find.textContaining('Стена ('), findsWidgets);
      expect(find.text('Удалить стену'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await drainAutosaveTimers(tester);
      final savedAfterDel = await PlatformAdapter.loadLocalStorage('floor_plan_pro_autosave_v5');
      expect(savedAfterDel, isNotNull);
      expect(savedAfterDel, contains('"walls":[]'));

      // Invalid JSON import shows error SnackBar
      PlatformAdapterImpl.jsonPickerOverrideForTest = () async => '{not valid json';
      await tester.tap(find.byTooltip('Загрузить проект из файла (.json)'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Ошибка загрузки: некорректный файл проекта JSON'), findsOneWidget);

      // Partial-corrupt JSON import rolls back completely without overwriting active walls (BUG-29)
      // Note: BUG-24 eliminated the 18px kTouchSlop drag lag, so dragging (450,350)->(705,350)
      // at canvasScale=0.85 yields exact 255/0.85 = 300 cm (3.00 м) instead of ~2.80 м.
      await drawWallSegment(tester, const Offset(450, 350), const Offset(705, 350));
      await tester.tapAt(const Offset(520, 350));
      await tester.pump();
      expect(find.textContaining('Стена (3.'), findsOneWidget);

      PlatformAdapterImpl.jsonPickerOverrideForTest =
          () async => '{"walls":[{"sx":0,"sy":0,"ex":500,"ey":0}],"zones":["corrupt"]}';
      await tester.tap(find.byTooltip('Загрузить проект из файла (.json)'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Ошибка загрузки: некорректный файл проекта JSON'), findsOneWidget);

      await tester.tapAt(const Offset(520, 350));
      await tester.pump();
      expect(find.textContaining('Стена (3.'), findsOneWidget);
      expect(find.text('Стена (5.00 м)'), findsNothing);
      await drainAutosaveTimers(tester);
      final savedAfterBadJson = await PlatformAdapter.loadLocalStorage('floor_plan_pro_autosave_v5');
      expect(savedAfterBadJson, isNotNull);
      expect(savedAfterBadJson, isNot(contains('"ex":500')));

      // HTML escaping
      expect(
        escapeProjectHtmlText('<Кухня & "Холл">'),
        '&lt;Кухня &amp; &quot;Холл&quot;&gt;',
      );
      await drainAutosaveTimers(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('7. HUD Layout, ViewCube, Estimate, SnackBar & Construction (BUG-04, 06, 07, 12, 21)', () {
    for (final size in [const Size(1280, 720), const Size(1440, 900)]) {
      testWidgets('no overflow and full dock/ViewCube/Estimate/Construction access at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        await pumpFloorPlanApp(tester, size: size);

        // 'Привязки' fits within viewport and opens Snapping flyout
        final snapBtn = find.text('Привязки');
        final snapCenter = tester.getCenter(snapBtn);
        expect(snapCenter.dx, lessThan(size.width));
        expect(snapCenter.dy, lessThan(size.height));
        await tester.tap(snapBtn);
        await tester.pump();
        expect(find.text('Привязки CAD (Snapping)'), findsOneWidget);
        await tester.tap(snapBtn);
        await tester.pump();

        // Touch wall thickness toggle opens thickness slider popup
        await tester.tap(find.byKey(const ValueKey('wall_thickness_toggle')));
        await tester.pump();
        expect(find.textContaining('Толщина: '), findsOneWidget);

        // ViewCube toggles 3D and back to 2D cleanly
        await tester.tap(find.byTooltip('Переключиться в 3D вид'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));
        expect(find.text('Вид стен:'), findsOneWidget);
        await tester.tap(find.byTooltip('Вернуться в 2D чертёж'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));
        expect(find.text('Вид стен:'), findsNothing);

        // Estimate flyout close '×' is clickable below Top Toolbar
        await tester.tap(find.text('Смета и расчёт'));
        await tester.pump();
        expect(find.text('Спецификация и смета'), findsOneWidget);
        final estimateCloseBtn = find.descendant(
          of: find.ancestor(
            of: find.text('Спецификация и смета'),
            matching: find.byType(Column),
          ).first,
          matching: find.byIcon(Icons.close),
        );
        await tester.tap(estimateCloseBtn);
        await tester.pump();
        expect(find.text('Спецификация и смета'), findsNothing);

        // Floating SnackBar does not block Construction dock button, and Коробка & Шаблоны are visible
        await tester.tap(find.text('Электрика ▾'));
        await tester.pump();
        await tester.tap(find.text('Одинарная розетка 220V'));
        await tester.pump();
        await tester.tap(find.text('Строительство ▾'));
        await tester.pump();
        expect(find.text('Коробка'), findsOneWidget);
        expect(find.text('Шаблоны'), findsOneWidget);
        await tester.tap(find.text('Строительство ▾'));
        await tester.pump();

        // QuickWallDimensionDialog renders cleanly without RenderFlex overflow (BUG-21)
        await drawWallSegment(tester, const Offset(450, 350), const Offset(650, 350));
        await tester.tapAt(const Offset(550, 350));
        await tester.pumpAndSettle();
        expect(find.text('Размер стены в свету'), findsOneWidget);
        expect(find.text('Настроить слои стены (пирог, материалы)...'), findsOneWidget);
        await tester.tap(find.text('Отмена'));
        await tester.pumpAndSettle();

        await drainAutosaveTimers(tester);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('8. Templates, 3D Mode, Grid Steps, Dimensions Layer & Light Theme (BUG-17, 19, 20-UI, 26, 27)', () {
    testWidgets('template areas, overwrite confirm, 3D gating, grid 20cm, dimensions edit/toggle & light theme', (tester) async {
      await pumpFloorPlanApp(tester);

      // Templates show exact areas
      await tester.tap(find.text('Строительство ▾'));
      await tester.pump();
      await tester.tap(find.text('Шаблоны'));
      await tester.pump();

      final templatesScrollable = find.descendant(
        of: find.ancestor(
          of: find.text('Шаблоны планировок'),
          matching: find.byType(Column),
        ).first,
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('8.16 м²'),
        200,
        scrollable: templatesScrollable,
      );
      expect(find.text('8.16 м²'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('20.8 м²'),
        200,
        scrollable: templatesScrollable,
      );
      expect(find.text('20.8 м²'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('18 м²'),
        200,
        scrollable: templatesScrollable,
      );
      expect(find.text('18 м²'), findsOneWidget);

      // Load bedroom (18 m²) template on empty canvas (no confirmation dialog)
      await tester.tap(find.text('18 м²'));
      await tester.pump();
      expect(find.text('Загрузить шаблон?'), findsNothing);

      // On non-empty canvas, loading another template prompts confirmation
      await tester.tap(find.text('Строительство ▾'));
      await tester.pump();
      await tester.tap(find.text('Шаблоны'));
      await tester.pump();
      await tester.tap(find.text('34.56 м²'));
      await tester.pumpAndSettle();
      expect(find.text('Загрузить шаблон?'), findsOneWidget);
      await tester.tap(find.text('Загрузить'));
      await tester.pumpAndSettle();
      expect(find.text('Загрузить шаблон?'), findsNothing);

      // 3D mode hides 2D-only buttons & double-Space stays consistent
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byTooltip('Фильтры и видимость слоёв (мебель, электрика, размеры)'), findsNothing);
      expect(find.byTooltip('Настройки САПР (единицы мм/м, сетка, стены)'), findsNothing);
      expect(find.byTooltip('Умная раскладка плитки и калькулятор'), findsNothing);

      // Rapid Space back to 2D
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 750));
      expect(find.text('Вид стен:'), findsNothing);
      expect(find.byTooltip('Настройки САПР (единицы мм/м, сетка, стены)'), findsOneWidget);

      // Grid 20 cm unified between Settings & Dock + Midpoints toggle
      await tester.tap(find.byTooltip('Настройки САПР (единицы мм/м, сетка, стены)'));
      await tester.pump();
      await tester.tap(find.text('200 мм'));
      await tester.pump();
      expect(find.text('Шаг: 20 см'), findsOneWidget);

      // Toggle 'Привязка к вершинам и серединам стен' off -> Snapping flyout 'К серединам стен (Midpoint)' also off
      await tester.tap(find.text('Привязка к вершинам и серединам стен'));
      await tester.pump();
      await tester.tap(find.byTooltip('Настройки САПР (единицы мм/м, сетка, стены)'));
      await tester.pump();

      await tester.tap(find.widgetWithText(ActionChip, 'Шаг: 20 см'));
      await tester.pump();
      expect(find.text('Шаг: 25 см'), findsOneWidget);

      await tester.tap(find.text('Привязки'));
      await tester.pump();
      final midpointSwitch = find.widgetWithText(SwitchListTile, 'К серединам стен (Midpoint)');
      expect(tester.widget<SwitchListTile>(midpointSwitch).value, isFalse);
      await tester.tap(find.text('Привязки'));
      await tester.pump();

      // Light theme updates ViewCube & Shortcuts FAB colors
      await tester.tap(find.byTooltip('Переключить на светлую тему'));
      await tester.pump();
      expect(isDarkThemeNotifier.value, isFalse);
      final fab = tester.widget<FloatingActionButton>(find.byType(FloatingActionButton).first);
      expect(fab.backgroundColor, Colors.white);

      // Dimensions layer toggle hides custom dimension hit-testing
      await tester.tap(find.text('Размер'));
      await tester.pump();
      await smoothDrag(tester, const Offset(450, 520), const Offset(650, 520));
      await tester.tap(find.text('Выделение'));
      await tester.pump();
      await tester.tapAt(const Offset(550, 520));
      await tester.pump();
      expect(find.text('Размерная линия'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();

      await tester.tap(find.byTooltip('Фильтры и видимость слоёв (мебель, электрика, размеры)'));
      await tester.pump();
      await tester.tap(find.textContaining('Размеры стен и выноски'));
      await tester.pump();
      await tester.tapAt(const Offset(550, 520));
      await tester.pump();
      expect(find.text('Размерная линия'), findsNothing);
      await drainAutosaveTimers(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('hidden wall and electrical dimension badges do not intercept taps when showDimensionsLayer is false (BUG-26)', (tester) async {
      await pumpFloorPlanApp(tester);

      await drawWallSegment(tester, const Offset(450, 350), const Offset(705, 350));
      await tester.tap(find.text('Электрика ▾'));
      await tester.pump();
      await tester.tap(find.text('Одинарная розетка 220V'));
      await tester.pump();
      await tester.tapAt(const Offset(530, 380));
      await tester.pump();

      // Confirm exact socket badge coordinates open quick distance dialog when showDimensionsLayer == true
      await tester.tapAt(const Offset(490, 383));
      await tester.pumpAndSettle();
      expect(find.text('Расстояние от начала стены'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close).last);
      await tester.pumpAndSettle();

      // Disable dimensions layer via Filter flyout
      await tester.tap(find.byTooltip('Фильтры и видимость слоёв (мебель, электрика, размеры)'));
      await tester.pump();
      await tester.tap(find.textContaining('Размеры стен и выноски'));
      await tester.pump();
      await tester.tap(find.byTooltip('Фильтры и видимость слоёв (мебель, электрика, размеры)'));
      await tester.pump();

      // Tapping hidden socket badge must NOT open quick distance dialog
      await tester.tapAt(const Offset(490, 383));
      await tester.pump();
      expect(find.text('Расстояние от начала стены'), findsNothing);

      // Tapping hidden wall midpoint badge must NOT open 'Размер стены в свету'; selects wall instead
      // Note: With BUG-24 fixed (zero kTouchSlop start lag), the drawn wall is 3.00 м.
      await tester.tapAt(const Offset(593, 350));
      await tester.pump();
      expect(find.text('Размер стены в свету'), findsNothing);
      expect(find.textContaining('Стена (3.'), findsOneWidget);

      await drainAutosaveTimers(tester);
      expect(tester.takeException(), isNull);
    });
  });
}
