class FurniturePreset {
  final String category;
  final String name;
  final double widthM;
  final double depthM;
  final double heightM;
  final String? model3dPath;

  const FurniturePreset({
    required this.category,
    required this.name,
    required this.widthM,
    required this.depthM,
    required this.heightM,
    this.model3dPath,
  });
}

const Map<String, String> kModelCategoryNamesRu = {
  'living_room': 'Мягкая мебель',
  'bedroom': 'Спальня',
  'tables_chairs': 'Столы и стулья',
  'storage': 'Шкафы и хранение',
  'kitchen': 'Кухня и техника',
  'plumbing': 'Сантехника',
  'decor': 'Декор и свет',
  'electrical': 'Электрика и отопление',
};

const Map<String, (double, double, double)> kDefaultModelDimensions = {
  'living_room': (2.10, 0.95, 0.85),
  'bedroom': (1.80, 2.05, 0.90),
  'tables_chairs': (1.40, 0.85, 0.75),
  'storage': (1.20, 0.50, 2.00),
  'kitchen': (2.40, 0.60, 0.85),
  'plumbing': (1.70, 0.75, 0.60),
  'decor': (0.60, 0.60, 1.20),
  'electrical': (0.80, 0.15, 0.55),
};

const List<FurniturePreset> kBuiltInFurniturePresets = [
  FurniturePreset(category: 'Мягкая мебель', name: 'Диван прямой', widthM: 2.20, depthM: 0.95, heightM: 0.85),
  FurniturePreset(category: 'Мягкая мебель', name: 'Диван угловой', widthM: 2.60, depthM: 1.60, heightM: 0.85),
  FurniturePreset(category: 'Мягкая мебель', name: 'Кресло', widthM: 0.85, depthM: 0.85, heightM: 0.80),
  FurniturePreset(category: 'Спальня', name: 'Кровать двуспальная', widthM: 1.80, depthM: 2.05, heightM: 0.90),
  FurniturePreset(category: 'Спальня', name: 'Кровать односпальная', widthM: 0.95, depthM: 2.05, heightM: 0.85),
  FurniturePreset(category: 'Спальня', name: 'Тумба прикроватная', widthM: 0.50, depthM: 0.45, heightM: 0.55),
  FurniturePreset(category: 'Столы и стулья', name: 'Стол обеденный', widthM: 1.50, depthM: 0.85, heightM: 0.75),
  FurniturePreset(category: 'Столы и стулья', name: 'Стол рабочий', widthM: 1.20, depthM: 0.65, heightM: 0.75),
  FurniturePreset(category: 'Шкафы и хранение', name: 'Стеллаж открытый', widthM: 1.20, depthM: 0.45, heightM: 2.00),
  FurniturePreset(category: 'Шкафы и хранение', name: 'Шкаф-купе', widthM: 2.00, depthM: 0.60, heightM: 2.40),
  FurniturePreset(category: 'Шкафы и хранение', name: 'Комод', widthM: 1.00, depthM: 0.50, heightM: 0.85),
  FurniturePreset(category: 'Кухня и техника', name: 'Кухонный гарнитур', widthM: 2.40, depthM: 0.60, heightM: 0.85),
  FurniturePreset(category: 'Кухня и техника', name: 'Холодильник', widthM: 0.60, depthM: 0.65, heightM: 1.95),
  FurniturePreset(category: 'Кухня и техника', name: 'Плита / Духовка', widthM: 0.60, depthM: 0.60, heightM: 0.85),
  FurniturePreset(category: 'Сантехника', name: 'Ванна акриловая', widthM: 1.70, depthM: 0.75, heightM: 0.60),
  FurniturePreset(category: 'Сантехника', name: 'Душевая кабина', widthM: 0.90, depthM: 0.90, heightM: 2.10),
  FurniturePreset(category: 'Сантехника', name: 'Унитаз-инсталляция', widthM: 0.40, depthM: 0.65, heightM: 0.80),
  FurniturePreset(category: 'Сантехника', name: 'Раковина с тумбой', widthM: 0.70, depthM: 0.50, heightM: 0.85),
  FurniturePreset(category: 'Сантехника', name: 'Стиральная машина', widthM: 0.60, depthM: 0.60, heightM: 0.85),
  FurniturePreset(category: 'Электрика и отопление', name: 'Радиатор отопления', widthM: 1.00, depthM: 0.12, heightM: 0.55),
  FurniturePreset(category: 'Электрика и отопление', name: 'Электрощиток', widthM: 0.40, depthM: 0.15, heightM: 0.50),
];
