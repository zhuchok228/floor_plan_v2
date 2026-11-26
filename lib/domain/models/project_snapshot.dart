import 'package:uuid/uuid.dart';

class ProjectSnapshot {
  static const Uuid _uuid = Uuid();

  final String id;
  String name;
  DateTime createdAt;
  final Map<String, dynamic> documentJson;
  double livingAreaSqM;
  double budgetOptimalRub;
  double storageVolumeCuM;
  int collisionsCount;

  ProjectSnapshot({
    String? id,
    required this.name,
    DateTime? createdAt,
    required this.documentJson,
    this.livingAreaSqM = 0.0,
    this.budgetOptimalRub = 0.0,
    this.storageVolumeCuM = 0.0,
    this.collisionsCount = 0,
  })  : id = (id != null && id.isNotEmpty) ? id : _uuid.v4(),
        createdAt = createdAt ?? DateTime.now().toUtc();

  ProjectSnapshot clone() => ProjectSnapshot(
        id: id,
        name: name,
        createdAt: createdAt,
        documentJson: Map<String, dynamic>.from(documentJson),
        livingAreaSqM: livingAreaSqM,
        budgetOptimalRub: budgetOptimalRub,
        storageVolumeCuM: storageVolumeCuM,
        collisionsCount: collisionsCount,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
        'doc': documentJson,
        'livingAreaSqM': livingAreaSqM,
        'budgetOptimalRub': budgetOptimalRub,
        'storageVolumeCuM': storageVolumeCuM,
        'collisionsCount': collisionsCount,
      };

  factory ProjectSnapshot.fromJson(Map<String, dynamic> m) => ProjectSnapshot(
        id: m['id'] as String?,
        name: m['name'] as String? ?? 'Вариант планировки',
        createdAt: m['createdAt'] is String
            ? DateTime.tryParse(m['createdAt'] as String)?.toUtc()
            : null,
        documentJson: m['doc'] is Map
            ? Map<String, dynamic>.from(m['doc'] as Map)
            : <String, dynamic>{},
        livingAreaSqM: (m['livingAreaSqM'] as num?)?.toDouble() ?? 0.0,
        budgetOptimalRub: (m['budgetOptimalRub'] as num?)?.toDouble() ?? 0.0,
        storageVolumeCuM: (m['storageVolumeCuM'] as num?)?.toDouble() ?? 0.0,
        collisionsCount: (m['collisionsCount'] as num?)?.toInt() ?? 0,
      );
}
