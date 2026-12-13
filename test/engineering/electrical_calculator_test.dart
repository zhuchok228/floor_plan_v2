import 'package:flutter_test/flutter_test.dart';

import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/electrical_item.dart';
import 'package:floor_plan/domain/models/electrical_panel_config.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/features/electrical_pro/electrical_pro_calculator.dart';
import 'package:floor_plan/services/persistence/project_serializer.dart';

void main() {
  group('Electrical Consumer & DIN Panel Models', () {
    test('ElectricalItem consumers round-trip and legacy JSON defaults cleanly', () {
      final item = ElectricalItem(
        name: 'Розетка кухни',
        type: ElectricalType.socket,
        subType: 'socket_kitchen',
        position: const Vec2(100, 200),
        consumers: [
          ElectricalConsumer(
            name: 'Чайник',
            powerWatts: 2200,
            cosPhi: 1.0,
          ),
          ElectricalConsumer(
            name: 'Холодильник',
            powerWatts: 350,
            isUninterruptible: true,
          ),
        ],
      );

      final restored = ElectricalItem.fromJson(item.toJson());
      expect(restored.consumers.length, 2);
      expect(restored.totalPowerWatts, 2550.0);
      expect(restored.hasUninterruptibleConsumer, isTrue);

      final legacy = ElectricalItem.fromJson({
        'name': 'Старая розетка',
        'type': 'socket',
        'subType': 'socket_single',
        'px': 10,
        'py': 20,
      });
      expect(legacy.consumers, isEmpty);
      expect(legacy.totalPowerWatts, 0.0);
    });

    test('ProjectDocument serializes and deserializes ElectricalPanelConfig', () {
      final doc = ProjectDocument(
        electricalPanelConfig: ElectricalPanelConfig(
          inputBreakerAmps: 50,
          demandFactor: 0.75,
          hasVoltageRelay: true,
          hasMasterSwitch: true,
          modulesPerRow: 18,
          customGroups: [
            ElectricalPanelGroup(
              code: 'Д1',
              name: 'Серверная',
              breakerAmps: 16,
              isUninterruptible: true,
              manualPowerWatts: 800,
            ),
          ],
        ),
      );

      final jsonStr = ProjectSerializer.encode(doc);
      final restored = ProjectSerializer.decodeDocument(jsonStr);
      expect(restored.electricalPanelConfig.inputBreakerAmps, 50);
      expect(restored.electricalPanelConfig.demandFactor, 0.75);
      expect(restored.electricalPanelConfig.modulesPerRow, 18);
      expect(restored.electricalPanelConfig.customGroups.length, 1);
      expect(restored.electricalPanelConfig.customGroups.first.name, 'Серверная');
    });
  });

  group('ElectricalProCalculator.calculateDetailedLoad (1-phase 230V)', () {
    test('assigns dedicated lines for hob/washer and puts 24/7 consumers before master switch', () {
      final doc = ProjectDocument(
        electricalItems: [
          ElectricalItem(
            name: 'Электрощиток',
            type: ElectricalType.socket,
            subType: 'electrical_panel',
            position: const Vec2(0, 0),
          ),
          ElectricalItem(
            name: 'Силовая плиты',
            type: ElectricalType.socket,
            subType: 'socket_power',
            position: const Vec2(400, 0),
            consumers: [
              ElectricalConsumer(
                name: 'Варочная панель',
                powerWatts: 7200,
                cosPhi: 1.0,
                requiresDedicatedLine: true,
              ),
            ],
          ),
          ElectricalItem(
            name: 'Розетка СМА',
            type: ElectricalType.socket,
            subType: 'socket_ip44',
            position: const Vec2(300, 200),
            consumers: [
              ElectricalConsumer(
                name: 'Стиральная машина',
                powerWatts: 2200,
                requiresDedicatedLine: true,
                isWetZone: true,
              ),
            ],
          ),
          ElectricalItem(
            name: 'Розетка холодильника',
            type: ElectricalType.socket,
            subType: 'socket_kitchen',
            position: const Vec2(350, 50),
            consumers: [
              ElectricalConsumer(
                name: 'Холодильник',
                powerWatts: 350,
                isUninterruptible: true,
              ),
            ],
          ),
          ElectricalItem(
            name: 'Роутер',
            type: ElectricalType.socket,
            subType: 'socket_single',
            position: const Vec2(80, 20),
            consumers: [
              ElectricalConsumer(
                name: 'Роутер',
                powerWatts: 30,
                isUninterruptible: true,
              ),
            ],
          ),
        ],
      );

      final report = ElectricalProCalculator.calculateDetailedLoad(doc);
      expect(report.hasExplicitPanel, isTrue);

      final hobLine = report.lines.firstWhere((l) => l.name.contains('Варочная'));
      expect(hobLine.cableGauge, '3×6');
      expect(hobLine.breakerAmps, 32);

      final washerLine =
          report.lines.firstWhere((l) => l.name.contains('Стиральная'));
      expect(washerLine.isWetZone, isTrue);
      expect(washerLine.isRcbo, isTrue);
      expect(washerLine.rcdMa, 10);

      final unintLine =
          report.lines.firstWhere((l) => l.isUninterruptible);
      expect(unintLine.name, contains('24/7'));

      // Verify DIN rail order: 24/7 tiles come BEFORE Master Switch ('QS')
      final allTiles = report.dinRails.expand((r) => r.tiles).toList();
      final idxUnint = allTiles.indexWhere((t) => t.isUninterruptible);
      final idxMaster = allTiles.indexWhere((t) => t.code == 'QS');
      expect(idxUnint, greaterThan(-1));
      expect(idxMaster, greaterThan(-1));
      expect(idxUnint, lessThan(idxMaster));

      // Enclosure guarantees >= 20% spare modules
      expect(report.enclosureModules, greaterThanOrEqualTo((report.usedModules * 1.2).floor()));
    });

    test('detects socket overload, PUE cable mismatch, voltage drop, and input breaker overload', () {
      final doc = ProjectDocument(
        electricalPanelConfig: ElectricalPanelConfig(
          inputBreakerAmps: 25, // 5.75 kW limit
          demandFactor: 1.0,
          customGroups: [
            ElectricalPanelGroup(
              id: 'cg1',
              code: 'Д1',
              name: 'Нарушение ПУЭ',
              breakerAmps: 25,
              cableGauge: '3×1.5',
              manualPowerWatts: 4000,
              isWetZone: true,
              rcdMa: 0,
            ),
          ],
        ),
        electricalItems: [
          ElectricalItem(
            name: 'Щиток',
            type: ElectricalType.socket,
            subType: 'electrical_panel',
            position: const Vec2(0, 0),
          ),
          ElectricalItem(
            name: 'Перегруженная розетка',
            type: ElectricalType.socket,
            subType: 'socket_single',
            position: const Vec2(4500, 0), // 45m away -> high voltage drop!
            consumers: [
              ElectricalConsumer(name: 'Обогреватель 1', powerWatts: 2000),
              ElectricalConsumer(name: 'Обогреватель 2', powerWatts: 2000),
            ],
          ),
        ],
      );

      final report = ElectricalProCalculator.calculateDetailedLoad(doc);
      expect(report.overallLevel, ElectricalAlertLevel.danger);
      expect(report.alerts.any((a) => a.title.contains('Перегруз розетки')), isTrue);
      expect(report.alerts.any((a) => a.title.contains('Нарушение ПУЭ')), isTrue);
      expect(report.alerts.any((a) => a.title.contains('Нет УЗО')), isTrue);
      expect(
        report.alerts
            .any((a) => a.title.toLowerCase().contains('падение напряжения')),
        isTrue,
      );
      expect(report.alerts.any((a) => a.title.contains('вводного автомата')), isTrue);
    });
  });
}
