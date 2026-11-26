import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/app/app_controller.dart';
import 'package:floor_plan/app/document_store.dart';
import 'package:floor_plan/app/selection_store.dart';
import 'package:floor_plan/app/ui_chrome_store.dart';
import 'package:floor_plan/app/viewport_store.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/commands/wall_commands.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/platform/platform_adapter.dart';
import 'package:floor_plan/platform/platform_adapter_io.dart';
import 'package:floor_plan/services/persistence/autosave_service.dart';
import 'package:floor_plan/services/persistence/project_serializer.dart';

void main() {
  group('M3 Scoped Stores & AppController', () {
    setUp(() async {
      await PlatformAdapter.clearLocalStorage(AutosaveService.legacyKeyV5);
    });

    test('ViewportStore pan/zoom/orbit never bumps DocumentStore.revision', () {
      final docStore = DocumentStore();
      final viewportStore = ViewportStore();

      int docNotifications = 0;
      int vpNotifications = 0;
      docStore.addListener(() => docNotifications++);
      viewportStore.addListener(() => vpNotifications++);

      final startRev = docStore.revision;
      final startTick = viewportStore.viewportTick;

      viewportStore.pan2DBy(const Offset(24, -12));
      viewportStore.zoom2DAt(focalScreenPos: const Offset(300, 200), newScale: 1.5);
      viewportStore.orbit3DBy(const Offset(10, 5));
      viewportStore.setWallRiseProgress(0.6);
      viewportStore.setPreviewSegment(
        start: const Offset(10, 10),
        end: const Offset(110, 10),
      );

      expect(docStore.revision, startRev);
      expect(docNotifications, 0);
      expect(viewportStore.viewportTick, startTick + 5);
      expect(vpNotifications, 5);

      docStore.dispose();
      viewportStore.dispose();
    });

    test('DocumentStore memoizes computeEstimate by revision and invalidates on command/undo', () {
      final docStore = DocumentStore();
      final w1 = Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 20);
      docStore.execute(AddWallCommand(w1));

      final est1 = docStore.computeEstimate();
      final est2 = docStore.computeEstimate();
      expect(identical(est1, est2), isTrue);

      final estClear = docStore.computeEstimate(useClearInternalLength: true);
      expect(identical(est1, estClear), isFalse);

      final revBeforeAdd = docStore.revision;
      docStore.execute(
        AddWallCommand(Wall(const Vec2(400, 0), const Vec2(400, 300), thicknessCm: 20)),
      );
      expect(docStore.revision, revBeforeAdd + 1);
      final est3 = docStore.computeEstimate();
      expect(identical(est1, est3), isFalse);

      expect(docStore.undo(), isTrue);
      expect(docStore.revision, revBeforeAdd + 2);
      docStore.dispose();
    });

    test('DocumentStore deferred transaction flushes on commitTransaction', () async {
      final docStore = DocumentStore();
      final w = Wall(const Vec2(0, 0), const Vec2(300, 0));
      docStore.execute(AddWallCommand(w));

      docStore.beginTransaction('drag_corner');
      docStore.execute(
        MoveCornerCommand(
          oldCorner: const Vec2(300, 0),
          newCorner: const Vec2(450, 0),
          explicitHandles: MoveCornerCommand.findHandlesAtCorner(
            docStore.document,
            const Vec2(300, 0),
          ),
          mergeKey: 'drag_corner',
        ),
        deferAutosave: true,
      );
      docStore.commitTransaction(flushAutosave: true);
      await PlatformAdapterImpl.flushPendingSavesForTest();

      final saved = await PlatformAdapter.loadLocalStorage(
        AutosaveService.legacyKeyV5,
      );
      expect(saved, isNotNull);
      expect(saved, contains('450.0'));
      docStore.dispose();
    });

    test('SelectionStore resolves by UUID across clone and prunes missing IDs', () {
      final doc = ProjectDocument();
      final w1 = Wall(const Vec2(0, 0), const Vec2(300, 0));
      final w2 = Wall(const Vec2(300, 0), const Vec2(300, 300));
      doc.walls.addAll([w1, w2]);

      final sel = SelectionStore();
      sel.selectSingle(SelectionEntityType.wall, w1.id, wallSide: -1);

      final cloned = doc.clone();
      final resolvedOnClone = sel.resolvePrimaryWall(cloned);
      expect(resolvedOnClone, isNotNull);
      expect(resolvedOnClone!.id, w1.id);
      expect(sel.selectedWallSide, -1);

      doc.walls.removeWhere((w) => w.id == w1.id);
      sel.pruneMissing(doc);
      expect(sel.primaryWallId, isNull);
      expect(sel.selectedWallIds, isEmpty);
      expect(sel.selectedWallSide, isNull);
      sel.dispose();
    });

    test('UiChromeStore syncs bidirectionally with external theme notifier and closes flyouts in 3D', () {
      final notifier = ValueNotifier<bool>(true);
      final ui = UiChromeStore();
      ui.bindExternalThemeNotifier(notifier);

      ui.toggleDarkTheme();
      expect(ui.isDarkTheme, isFalse);
      expect(notifier.value, isFalse);

      notifier.value = true;
      expect(ui.isDarkTheme, isTrue);

      ui.setActiveDockFlyout(ActiveDockFlyout.textures);
      ui.toggleEstimateFlyout();
      expect(ui.showEstimateFlyout, isTrue);

      ui.set3DMode(true);
      expect(ui.activeDockFlyout, ActiveDockFlyout.none);
      expect(ui.showEstimateFlyout, isFalse);

      ui.dispose();
      notifier.dispose();
    });

    test('AppController deleteWalls executes DeleteWallsCommand, prunes selection, and supports undo', () {
      final ctrl = AppController();
      final w1 = Wall(const Vec2(0, 0), const Vec2(300, 0));
      final w2 = Wall(const Vec2(300, 0), const Vec2(300, 300));
      ctrl.docStore.execute(AddWallCommand(w1));
      ctrl.docStore.execute(AddWallCommand(w2));
      ctrl.selectionStore.selectSingle(SelectionEntityType.wall, w1.id);

      ctrl.deleteWalls({w1.id});
      expect(ctrl.docStore.document.walls.length, 1);
      expect(ctrl.selectionStore.primaryWallId, isNull);

      ctrl.undo();
      expect(ctrl.docStore.document.walls.length, 2);
      expect(ctrl.docStore.document.wallById(w1.id), isNotNull);
      ctrl.dispose();
    });

    test('AppController.importJsonFile pushes undoable command before notifying listeners', () async {
      final ctrl = AppController();
      ctrl.docStore.document.walls.add(Wall(const Vec2(0, 0), const Vec2(200, 0)));
      ctrl.docStore.document.unitFormat = UnitFormat.meters;

      final importedDoc = ProjectDocument(unitFormat: UnitFormat.millimeters);
      importedDoc.walls.addAll([
        Wall(const Vec2(0, 0), const Vec2(500, 0)),
        Wall(const Vec2(500, 0), const Vec2(500, 400)),
      ]);
      importedDoc.layerSettings.showDimensionsLayer = false;

      PlatformAdapterImpl.jsonPickerOverrideForTest =
          () async => ProjectSerializer.encode(importedDoc);
      addTearDown(() => PlatformAdapterImpl.jsonPickerOverrideForTest = null);

      bool? canUndoInsideListener;
      int? wallCountInsideListener;
      ctrl.docStore.addListener(() {
        canUndoInsideListener = ctrl.docStore.canUndo;
        wallCountInsideListener = ctrl.docStore.document.walls.length;
      });

      final ok = await ctrl.importJsonFile();
      expect(ok, isTrue);
      expect(canUndoInsideListener, isTrue);
      expect(wallCountInsideListener, 2);
      expect(ctrl.docStore.document.unitFormat, UnitFormat.millimeters);
      expect(ctrl.docStore.document.layerSettings.showDimensionsLayer, isFalse);

      ctrl.undo();
      expect(ctrl.docStore.document.walls.length, 1);
      expect(ctrl.docStore.document.unitFormat, UnitFormat.meters);
      expect(ctrl.docStore.document.layerSettings.showDimensionsLayer, isTrue);

      final encoded = jsonDecode(ProjectSerializer.encode(ctrl.docStore.document));
      expect(encoded['walls'], hasLength(1));
      ctrl.dispose();
    });
  });
}
