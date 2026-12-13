import 'package:uuid/uuid.dart';

class ElectricalPanelGroup {
  static const Uuid _uuid = Uuid();

  final String id;
  String code;
  String name;
  int breakerAmps;
  String breakerCurve;
  String cableGauge;
  int rcdMa;
  bool isRcbo;
  bool isUninterruptible;
  bool isWetZone;
  double manualPowerWatts;
  List<String> assignedItemIds;

  ElectricalPanelGroup({
    String? id,
    required this.code,
    required this.name,
    this.breakerAmps = 16,
    this.breakerCurve = 'C',
    this.cableGauge = '3×2.5',
    this.rcdMa = 30,
    this.isRcbo = false,
    this.isUninterruptible = false,
    this.isWetZone = false,
    this.manualPowerWatts = 0.0,
    List<String>? assignedItemIds,
  })  : id = (id != null && id.isNotEmpty) ? id : _uuid.v4(),
        assignedItemIds = assignedItemIds ?? [];

  ElectricalPanelGroup clone() => ElectricalPanelGroup(
        id: id,
        code: code,
        name: name,
        breakerAmps: breakerAmps,
        breakerCurve: breakerCurve,
        cableGauge: cableGauge,
        rcdMa: rcdMa,
        isRcbo: isRcbo,
        isUninterruptible: isUninterruptible,
        isWetZone: isWetZone,
        manualPowerWatts: manualPowerWatts,
        assignedItemIds: List<String>.from(assignedItemIds),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'name': name,
        'breakerAmps': breakerAmps,
        'breakerCurve': breakerCurve,
        'cableGauge': cableGauge,
        'rcdMa': rcdMa,
        'isRcbo': isRcbo,
        'isUninterruptible': isUninterruptible,
        'isWetZone': isWetZone,
        'manualPowerWatts': manualPowerWatts,
        if (assignedItemIds.isNotEmpty) 'assignedItemIds': assignedItemIds,
      };

  factory ElectricalPanelGroup.fromJson(Map<String, dynamic> m) =>
      ElectricalPanelGroup(
        id: m['id'] as String?,
        code: m['code'] as String? ?? 'Л1',
        name: m['name'] as String? ?? 'Линия',
        breakerAmps: (m['breakerAmps'] as num?)?.toInt() ?? 16,
        breakerCurve: m['breakerCurve'] as String? ?? 'C',
        cableGauge: m['cableGauge'] as String? ?? '3×2.5',
        rcdMa: (m['rcdMa'] as num?)?.toInt() ?? 30,
        isRcbo: m['isRcbo'] as bool? ?? false,
        isUninterruptible: m['isUninterruptible'] as bool? ?? false,
        isWetZone: m['isWetZone'] as bool? ?? false,
        manualPowerWatts: (m['manualPowerWatts'] as num?)?.toDouble() ?? 0.0,
        assignedItemIds: ((m['assignedItemIds'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
      );
}

class ElectricalPanelConfig {
  int inputBreakerAmps;
  double demandFactor;
  bool hasVoltageRelay;
  bool hasMasterSwitch;
  int modulesPerRow;
  List<ElectricalPanelGroup> customGroups;

  ElectricalPanelConfig({
    this.inputBreakerAmps = 40,
    this.demandFactor = 0.70,
    this.hasVoltageRelay = true,
    this.hasMasterSwitch = true,
    this.modulesPerRow = 12,
    List<ElectricalPanelGroup>? customGroups,
  }) : customGroups = customGroups ?? [];

  ElectricalPanelConfig clone() => ElectricalPanelConfig(
        inputBreakerAmps: inputBreakerAmps,
        demandFactor: demandFactor,
        hasVoltageRelay: hasVoltageRelay,
        hasMasterSwitch: hasMasterSwitch,
        modulesPerRow: modulesPerRow,
        customGroups: customGroups.map((g) => g.clone()).toList(),
      );

  Map<String, dynamic> toJson() => {
        'inputBreakerAmps': inputBreakerAmps,
        'demandFactor': demandFactor,
        'hasVoltageRelay': hasVoltageRelay,
        'hasMasterSwitch': hasMasterSwitch,
        'modulesPerRow': modulesPerRow,
        if (customGroups.isNotEmpty)
          'customGroups': customGroups.map((g) => g.toJson()).toList(),
      };

  factory ElectricalPanelConfig.fromJson(Map<String, dynamic> m) =>
      ElectricalPanelConfig(
        inputBreakerAmps: (m['inputBreakerAmps'] as num?)?.toInt() ?? 40,
        demandFactor: (m['demandFactor'] as num?)?.toDouble() ?? 0.70,
        hasVoltageRelay: m['hasVoltageRelay'] as bool? ?? true,
        hasMasterSwitch: m['hasMasterSwitch'] as bool? ?? true,
        modulesPerRow: (m['modulesPerRow'] as num?)?.toInt() ?? 12,
        customGroups: ((m['customGroups'] as List?) ?? const [])
            .map(
              (e) => ElectricalPanelGroup.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList(),
      );
}
