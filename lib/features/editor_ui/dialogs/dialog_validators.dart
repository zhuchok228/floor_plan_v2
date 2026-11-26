String? validateOpeningWidthM(String? text) {
  final v = double.tryParse((text ?? '').replaceAll(',', '.').trim());
  if (v == null || v < 0.30 || v > 4.00) {
    return 'От 0.30 до 4.00 м';
  }
  return null;
}

String? validateOpeningHeightM(String? text) {
  final v = double.tryParse((text ?? '').replaceAll(',', '.').trim());
  if (v == null || v < 0.30 || v > 4.00) {
    return 'От 0.30 до 4.00 м';
  }
  return null;
}

String? validateSillHeightM(String? text) {
  final v = double.tryParse((text ?? '').replaceAll(',', '.').trim());
  if (v == null || v < 0.0 || v > 3.00) {
    return 'От 0.00 до 3.00 м';
  }
  return null;
}

String? validateObjectDimensionM(String? text) {
  final v = double.tryParse((text ?? '').replaceAll(',', '.').trim());
  if (v == null || !v.isFinite || v <= 0.1 || v > 50.0) {
    return '> 0.1 и ≤ 50 м';
  }
  return null;
}
