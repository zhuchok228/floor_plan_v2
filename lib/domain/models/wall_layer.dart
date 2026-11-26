class WallLayer {
  final String id;
  String name;
  double thicknessMm;
  bool enabled;
  int colorArgb;
  String? materialCode;

  WallLayer({
    required this.id,
    required this.name,
    required this.thicknessMm,
    this.enabled = true,
    this.colorArgb = 0xFFE2E8F0,
    this.materialCode,
  });

  WallLayer clone() => WallLayer(
        id: id,
        name: name,
        thicknessMm: thicknessMm,
        enabled: enabled,
        colorArgb: colorArgb,
        materialCode: materialCode,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'thMm': thicknessMm,
        'en': enabled,
        'color': colorArgb,
        'mat': materialCode,
      };

  factory WallLayer.fromJson(Map<String, dynamic> json) => WallLayer(
        id: json['id'] as String? ?? 'layer',
        name: json['name'] as String? ?? 'Слой',
        thicknessMm: (json['thMm'] as num?)?.toDouble() ?? 10.0,
        enabled: json['en'] as bool? ?? true,
        colorArgb: (json['color'] as num?)?.toInt() ?? 0xFFE2E8F0,
        materialCode: json['mat'] as String?,
      );
}
