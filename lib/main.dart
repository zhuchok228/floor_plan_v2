import 'package:flutter/material.dart';

import 'app/floor_plan_app.dart';

export 'app/floor_plan_app.dart' show FloorPlanApp, isDarkThemeNotifier;
export 'services/export/svg_exporter.dart' show escapeProjectHtmlText;

void main() {
  runApp(const FloorPlanApp());
}
