enum UnitFormat {
  meters,
  millimeters,
}

abstract final class UnitFormatter {
  static String formatLength(
    double meters,
    UnitFormat unit, {
    bool includeUnit = true,
    int? decimals,
  }) {
    if (unit == UnitFormat.millimeters) {
      final mm = (meters * 1000.0).round();
      return includeUnit ? '$mm мм' : '$mm';
    } else {
      final d = decimals ?? 2;
      final s = meters.toStringAsFixed(d);
      return includeUnit ? '$s м' : s;
    }
  }

  static String formatCm(
    double cm,
    UnitFormat unit, {
    bool includeUnit = true,
  }) {
    if (unit == UnitFormat.millimeters) {
      final mm = (cm * 10.0).round();
      return includeUnit ? '$mm мм' : '$mm';
    } else {
      final m = cm / 100.0;
      return includeUnit ? '${m.toStringAsFixed(2)} м' : m.toStringAsFixed(2);
    }
  }

  static String formatMm(
    double mm,
    UnitFormat unit, {
    bool includeUnit = true,
  }) {
    if (unit == UnitFormat.millimeters) {
      return includeUnit ? '${mm.round()} мм' : '${mm.round()}';
    } else {
      final m = mm / 1000.0;
      return includeUnit ? '${m.toStringAsFixed(2)} м' : m.toStringAsFixed(2);
    }
  }

  static double parseInputToMeters(String text, UnitFormat unit) {
    final clean = text
        .replaceAll(' ', '')
        .replaceAll(',', '.')
        .replaceAll('мм', '')
        .replaceAll('м', '');
    final val = double.tryParse(clean) ?? 0.0;
    if (unit == UnitFormat.millimeters) {
      return val / 1000.0;
    }
    return val;
  }
}
