import 'dart:ui' show Offset;
import 'package:flutter/foundation.dart';

import '../domain/models/editor_enums.dart';

typedef WindowPreset = ({
  double width,
  double height,
  double sill,
  String name,
});

typedef DoorPreset = ({
  double width,
  double height,
  String name,
});

typedef ElectricalPreset = ({
  ElectricalType type,
  String subType,
  String name,
  double defaultHeightMm,
});

typedef EngineeringPreset = ({
  EngineeringSystem system,
  EngineeringKind kind,
  String name,
  double diameterMm,
  double powerWatts,
});

class UiChromeStore extends ChangeNotifier {
  bool isLoading = true;
  EditorTool selectedTool = EditorTool.drawWall;
  double currentThicknessCm = 15.0;
  bool is3DMode = false;
  bool useWebGl3D = false;
  WallViewMode3D wallViewMode3D = WallViewMode3D.cutawaySims;
  bool showGrid = true;
  bool isDarkTheme = true;

  ActiveDockFlyout activeDockFlyout = ActiveDockFlyout.none;
  String activeTextureFlyoutCategory = 'Все';
  String activeFurnitureFlyoutCategory = 'Все';
  bool showEstimateFlyout = false;
  bool showFilterFlyout = false;
  bool showSettingsFlyout = false;
  bool showValidationFlyout = false;
  bool showUnderlayFlyout = false;
  bool showThicknessPopup = false;

  RenovationPhaseFilter renovationPhaseFilter = RenovationPhaseFilter.all;
  bool onboardingDismissed = false;
  BudgetTier selectedBudgetTier = BudgetTier.optimal;
  bool isCalibratingUnderlay = false;
  Offset? underlayCalibPointAWorld;
  Offset? underlayCalibPointBWorld;
  bool isMovingUnderlay = false;

  // ── Ergonomic Clearance Radar ───────────────────────────────────────────────
  /// When true: clearance lines/badges are drawn for every visible furniture
  /// object (not just the selected one) with traffic-light colour coding.
  bool showClearanceRadar = false;

  // ── 3D Day / Night lighting ─────────────────────────────────────────────────
  /// Quick toggle: false = daytime (sunTimeHours → 14.0), true = night (→ 22.0)
  bool is3DNightMode = false;

  bool isDraggingEntity = false;
  bool showPropertyInspector = true;

  // ── Freeform Sketch & Dimensioning Mode ────────────────────────────────────
  bool isFreeformSketchMode = false;
  bool isFreeformDimensioningMode = false;
  final Map<String, double> freeformWallLengths = {};

  WindowPreset? pendingWindowPreset;
  DoorPreset? pendingDoorPreset;
  bool isCustomDoorSelected = false;
  ElectricalPreset? pendingElectricalPreset;
  EngineeringPreset? pendingEngineeringPreset;

  ValueNotifier<bool>? _externalThemeNotifier;
  bool _syncingTheme = false;
  int _version = 0;

  int get version => _version;

  void bindExternalThemeNotifier(ValueNotifier<bool> notifier) {
    if (identical(_externalThemeNotifier, notifier)) return;
    _externalThemeNotifier?.removeListener(_onExternalThemeChanged);
    _externalThemeNotifier = notifier;
    isDarkTheme = notifier.value;
    notifier.addListener(_onExternalThemeChanged);
  }

  void _onExternalThemeChanged() {
    if (_syncingTheme || _externalThemeNotifier == null) return;
    if (isDarkTheme != _externalThemeNotifier!.value) {
      isDarkTheme = _externalThemeNotifier!.value;
      _version++;
      notifyListeners();
    }
  }

  void setLoading(bool value) {
    if (isLoading == value) return;
    isLoading = value;
    _version++;
    notifyListeners();
  }

  void setSelectedTool(EditorTool tool) {
    if (selectedTool == tool) return;
    selectedTool = tool;
    if (tool != EditorTool.overview) {
      pendingEngineeringPreset = null;
      pendingElectricalPreset = null;
    }
    _version++;
    notifyListeners();
  }

  void setCurrentThicknessCm(double cm) {
    if (currentThicknessCm == cm) return;
    currentThicknessCm = cm;
    _version++;
    notifyListeners();
  }

  void set3DMode(bool value) {
    if (is3DMode == value &&
        (!value ||
            (activeDockFlyout == ActiveDockFlyout.none &&
                !showEstimateFlyout &&
                !showFilterFlyout &&
                !showSettingsFlyout &&
                !showValidationFlyout &&
                !showUnderlayFlyout &&
                !showThicknessPopup &&
                !isCalibratingUnderlay &&
                !isMovingUnderlay))) {
      return;
    }
    is3DMode = value;
    if (value) {
      showEstimateFlyout = false;
      showFilterFlyout = false;
      showSettingsFlyout = false;
      showValidationFlyout = false;
      showUnderlayFlyout = false;
      activeDockFlyout = ActiveDockFlyout.none;
      showThicknessPopup = false;
      isCalibratingUnderlay = false;
      underlayCalibPointAWorld = null;
      underlayCalibPointBWorld = null;
      isMovingUnderlay = false;
    }
    _version++;
    notifyListeners();
  }

  void setWallViewMode3D(WallViewMode3D mode) {
    if (wallViewMode3D == mode) return;
    wallViewMode3D = mode;
    _version++;
    notifyListeners();
  }

  void setUseWebGl3D(bool value) {
    if (useWebGl3D == value) return;
    useWebGl3D = value;
    _version++;
    notifyListeners();
  }

  void setShowGrid(bool value) {
    if (showGrid == value) return;
    showGrid = value;
    _version++;
    notifyListeners();
  }

  void setDarkTheme(bool value) {
    if (isDarkTheme == value) return;
    isDarkTheme = value;
    _syncingTheme = true;
    try {
      _externalThemeNotifier?.value = value;
    } finally {
      _syncingTheme = false;
    }
    _version++;
    notifyListeners();
  }

  void toggleDarkTheme([ValueNotifier<bool>? externalNotifier]) {
    final next = !isDarkTheme;
    isDarkTheme = next;
    _syncingTheme = true;
    try {
      _externalThemeNotifier?.value = next;
      if (externalNotifier != null &&
          !identical(externalNotifier, _externalThemeNotifier)) {
        externalNotifier.value = next;
      }
    } finally {
      _syncingTheme = false;
    }
    _version++;
    notifyListeners();
  }

  void setActiveDockFlyout(ActiveDockFlyout flyout) {
    if (activeDockFlyout == flyout) return;
    activeDockFlyout = flyout;
    _version++;
    notifyListeners();
  }

  void setActiveTextureCategory(String category) {
    if (activeTextureFlyoutCategory == category) return;
    activeTextureFlyoutCategory = category;
    _version++;
    notifyListeners();
  }

  void setActiveFurnitureCategory(String category) {
    if (activeFurnitureFlyoutCategory == category) return;
    activeFurnitureFlyoutCategory = category;
    _version++;
    notifyListeners();
  }

  void toggleEstimateFlyout() {
    showEstimateFlyout = !showEstimateFlyout;
    _version++;
    notifyListeners();
  }

  void toggleFilterFlyout() {
    showFilterFlyout = !showFilterFlyout;
    if (showFilterFlyout) {
      showSettingsFlyout = false;
      showValidationFlyout = false;
      showUnderlayFlyout = false;
    }
    _version++;
    notifyListeners();
  }

  void toggleSettingsFlyout() {
    showSettingsFlyout = !showSettingsFlyout;
    if (showSettingsFlyout) {
      showFilterFlyout = false;
      showValidationFlyout = false;
      showUnderlayFlyout = false;
    }
    _version++;
    notifyListeners();
  }

  void toggleValidationFlyout() {
    showValidationFlyout = !showValidationFlyout;
    if (showValidationFlyout) {
      showFilterFlyout = false;
      showSettingsFlyout = false;
      showUnderlayFlyout = false;
    }
    _version++;
    notifyListeners();
  }

  void toggleUnderlayFlyout() {
    showUnderlayFlyout = !showUnderlayFlyout;
    if (showUnderlayFlyout) {
      showFilterFlyout = false;
      showSettingsFlyout = false;
      showValidationFlyout = false;
    }
    _version++;
    notifyListeners();
  }

  void setRenovationPhaseFilter(RenovationPhaseFilter phase) {
    if (renovationPhaseFilter == phase) return;
    renovationPhaseFilter = phase;
    _version++;
    notifyListeners();
  }

  void dismissOnboarding() {
    if (onboardingDismissed) return;
    onboardingDismissed = true;
    _version++;
    notifyListeners();
  }

  void setSelectedBudgetTier(BudgetTier tier) {
    if (selectedBudgetTier == tier) return;
    selectedBudgetTier = tier;
    _version++;
    notifyListeners();
  }

  void startUnderlayCalibration() {
    isCalibratingUnderlay = true;
    underlayCalibPointAWorld = null;
    underlayCalibPointBWorld = null;
    isMovingUnderlay = false;
    selectedTool = EditorTool.calibrateUnderlay;
    activeDockFlyout = ActiveDockFlyout.none;
    _version++;
    notifyListeners();
  }

  void setUnderlayCalibPointA(Offset pt) {
    underlayCalibPointAWorld = pt;
    _version++;
    notifyListeners();
  }

  void setUnderlayCalibPointB(Offset pt) {
    underlayCalibPointBWorld = pt;
    _version++;
    notifyListeners();
  }

  void cancelUnderlayCalibration() {
    if (!isCalibratingUnderlay &&
        underlayCalibPointAWorld == null &&
        underlayCalibPointBWorld == null) {
      return;
    }
    isCalibratingUnderlay = false;
    underlayCalibPointAWorld = null;
    underlayCalibPointBWorld = null;
    if (selectedTool == EditorTool.calibrateUnderlay) {
      selectedTool = EditorTool.overview;
    }
    _version++;
    notifyListeners();
  }

  void setMovingUnderlay(bool value) {
    if (isMovingUnderlay == value) return;
    isMovingUnderlay = value;
    _version++;
    notifyListeners();
  }

  void setShowThicknessPopup(bool value) {
    if (showThicknessPopup == value) return;
    showThicknessPopup = value;
    _version++;
    notifyListeners();
  }

  void closeAllFlyouts() {
    final changed = activeDockFlyout != ActiveDockFlyout.none ||
        showEstimateFlyout ||
        showFilterFlyout ||
        showSettingsFlyout ||
        showValidationFlyout ||
        showUnderlayFlyout ||
        showThicknessPopup;
    activeDockFlyout = ActiveDockFlyout.none;
    showEstimateFlyout = false;
    showFilterFlyout = false;
    showSettingsFlyout = false;
    showValidationFlyout = false;
    showUnderlayFlyout = false;
    showThicknessPopup = false;
    if (changed) {
      _version++;
      notifyListeners();
    }
  }

  void setPendingElectricalPreset(ElectricalPreset? preset) {
    pendingElectricalPreset = preset;
    if (preset != null) pendingEngineeringPreset = null;
    _version++;
    notifyListeners();
  }

  void setPendingEngineeringPreset(EngineeringPreset? preset) {
    pendingEngineeringPreset = preset;
    if (preset != null) pendingElectricalPreset = null;
    _version++;
    notifyListeners();
  }

  void setPendingWindowPreset(WindowPreset? preset) {
    pendingWindowPreset = preset;
    _version++;
    notifyListeners();
  }

  void setPendingDoorPreset(DoorPreset? preset, {required bool isCustom}) {
    pendingDoorPreset = preset;
    isCustomDoorSelected = isCustom;
    _version++;
    notifyListeners();
  }

  void toggleClearanceRadar() {
    showClearanceRadar = !showClearanceRadar;
    _version++;
    notifyListeners();
  }

  void toggle3DNightMode() {
    is3DNightMode = !is3DNightMode;
    _version++;
    notifyListeners();
  }

  void setIsDraggingEntity(bool v) {
    if (isDraggingEntity == v) return;
    isDraggingEntity = v;
    _version++;
    notifyListeners();
  }

  void setShowPropertyInspector(bool v) {
    if (showPropertyInspector == v) return;
    showPropertyInspector = v;
    _version++;
    notifyListeners();
  }

  void startFreeformSketch() {
    isFreeformSketchMode = true;
    isFreeformDimensioningMode = false;
    freeformWallLengths.clear();
    selectedTool = EditorTool.drawWall;
    activeDockFlyout = ActiveDockFlyout.none;
    _version++;
    notifyListeners();
  }

  void proceedToFreeformDimensioning() {
    isFreeformSketchMode = false;
    isFreeformDimensioningMode = true;
    freeformWallLengths.clear();
    selectedTool = EditorTool.overview;
    _version++;
    notifyListeners();
  }

  void setFreeformWallLength(String wallId, double lengthMm) {
    freeformWallLengths[wallId] = lengthMm;
    _version++;
    notifyListeners();
  }

  void cancelFreeformMode() {
    isFreeformSketchMode = false;
    isFreeformDimensioningMode = false;
    freeformWallLengths.clear();
    _version++;
    notifyListeners();
  }

  void bumpVersion() {
    _version++;
    notifyListeners();
  }

  @override
  void dispose() {
    _externalThemeNotifier?.removeListener(_onExternalThemeChanged);
    _externalThemeNotifier = null;
    super.dispose();
  }
}
