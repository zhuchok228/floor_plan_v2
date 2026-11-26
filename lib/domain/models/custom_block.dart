import 'package:uuid/uuid.dart';
import 'electrical_item.dart';
import 'engineering_item.dart';
import 'interior_object.dart';

class CustomBlock {
  static const Uuid _uuid = Uuid();

  final String id;
  String name;
  final List<InteriorObject> objects;
  final List<ElectricalItem> electricalItems;
  final List<EngineeringItem> engineeringItems;

  CustomBlock({
    String? id,
    required this.name,
    List<InteriorObject>? objects,
    List<ElectricalItem>? electricalItems,
    List<EngineeringItem>? engineeringItems,
  })  : id = (id != null && id.isNotEmpty) ? id : _uuid.v4(),
        objects = objects ?? [],
        electricalItems = electricalItems ?? [],
        engineeringItems = engineeringItems ?? [];

  int get totalItemsCount =>
      objects.length + electricalItems.length + engineeringItems.length;

  CustomBlock clone() => CustomBlock(
        id: id,
        name: name,
        objects: objects.map((o) => o.clone()).toList(),
        electricalItems: electricalItems.map((e) => e.clone()).toList(),
        engineeringItems: engineeringItems.map((n) => n.clone()).toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'objects': objects.map((o) => o.toJson()).toList(),
        'electrical': electricalItems.map((e) => e.toJson()).toList(),
        if (engineeringItems.isNotEmpty)
          'engineering': engineeringItems.map((n) => n.toJson()).toList(),
      };

  factory CustomBlock.fromJson(Map<String, dynamic> m) => CustomBlock(
        id: m['id'] as String?,
        name: m['name'] as String? ?? 'Сборка',
        objects: ((m['objects'] as List?) ?? const [])
            .map(
              (e) => InteriorObject.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList(),
        electricalItems: ((m['electrical'] as List?) ?? const [])
            .map(
              (e) => ElectricalItem.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList(),
        engineeringItems: ((m['engineering'] as List?) ?? const [])
            .map(
              (e) => EngineeringItem.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList(),
      );
}
