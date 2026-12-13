import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../app/ui_interop.dart';
import '../../../domain/commands/cad_command.dart';
import '../../../domain/commands/electrical_commands.dart';
import '../../../domain/models/editor_enums.dart';
import '../../../domain/models/electrical_item.dart';
import '../../../domain/models/wall.dart';
import '../../electrical_pro/electrical_pro_calculator.dart';
import '../utils/cad_ui_helpers.dart';
import 'dialog_controller_scope.dart';
import 'electrical_calculator_dialog.dart';

void toggleSwitchLightLink(
  AppController controller,
  ElectricalItem sw,
  ElectricalItem lt,
  bool link,
) {
  final nextSw = List<String>.from(sw.linkedSwitchIds);
  final nextLt = List<String>.from(lt.linkedSwitchIds);
  if (link) {
    if (!nextSw.contains(lt.id)) nextSw.add(lt.id);
    if (!nextLt.contains(sw.id)) nextLt.add(sw.id);
  } else {
    nextSw.remove(lt.id);
    nextLt.remove(sw.id);
  }
  controller.docStore.execute(
    CompositeCommand(
      [
        UpdateElectricalCommand(
          itemId: sw.id,
          linkedSwitchIds: nextSw,
        ),
        UpdateElectricalCommand(
          itemId: lt.id,
          linkedSwitchIds: nextLt,
        ),
      ],
      description: link
          ? 'Связать выключатель со светильником'
          : 'Разорвать связь выключателя и светильника',
    ),
  );
}

void showQuickEditElectricalDistanceDialog(
  BuildContext context,
  AppController controller,
  ElectricalItem item,
) {
  final doc = controller.docStore.document;
  final binding = getElectricalWallBinding(
    item,
    doc.walls,
    controller.viewportStore.canvasScale,
  );
  if (binding == null) return;

  final isMm = doc.unitFormat == UnitFormat.millimeters;
  final double curVal =
      isMm ? (binding.distCm * 10.0).roundToDouble() : (binding.distCm / 100.0);
  final String unitSuffix = isMm ? 'мм' : 'м';
  final String wallLenStr = isMm
      ? '${(binding.wallLenCm * 10.0).round()} мм'
      : '${(binding.wallLenCm / 100.0).toStringAsFixed(2)} м';
  final String cornerName = binding.fromStart ? 'начала стены' : 'конца стены';

  showDialog(
    context: context,
    builder: (ctx) => DialogControllerScope(
      createControllers: () => [
        TextEditingController(
          text: isMm ? '${curVal.round()}' : curVal.toStringAsFixed(2),
        ),
      ],
      builder: (ctx, ctrls) {
        final textCtrl = ctrls[0];
        final isDark = controller.uiStore.isDarkTheme;
        final Color textColor =
            isDark ? Colors.white : const Color(0xFF0F172A);
        final Color subTextColor =
            isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
        final Color inputBg =
            isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
        final Color inputBorder =
            isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);

        void applyDistance(String text) {
          final val = double.tryParse(text.replaceAll(',', '.').trim());
          if (val != null && val > 0) {
            final newDistCm = isMm ? (val / 10.0) : (val * 100.0);
            setElectricalItemDistanceAlongWall(
              controller,
              item,
              newDistCm,
              fromStart: binding.fromStart,
            );
          }
          Navigator.pop(ctx);
        }

        return Dialog(
          insetPadding: adaptiveDialogInsetPadding(context),
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
            ),
          ),
          child: Container(
            width: adaptiveDialogWidth(context, 340),
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0D99FF)
                            .withValues(alpha: isDark ? 0.2 : 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        item.type == ElectricalType.socket
                            ? Icons.power
                            : (item.type == ElectricalType.switchItem
                                ? Icons.toggle_on_outlined
                                : Icons.lightbulb_outline),
                        size: 20,
                        color: const Color(0xFF0D99FF),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.name,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: textColor,
                            ),
                          ),
                          Text(
                            'Расстояние от $cornerName',
                            style: TextStyle(fontSize: 11.5, color: subTextColor),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close, size: 18, color: subTextColor),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Введите точное расстояние ($unitSuffix):',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: subTextColor,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: textCtrl,
                        autofocus: true,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: textColor,
                        ),
                        decoration: InputDecoration(
                          suffixText: unitSuffix,
                          suffixStyle: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: subTextColor,
                          ),
                          isDense: true,
                          filled: true,
                          fillColor: inputBg,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(color: inputBorder),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(color: inputBorder),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(
                              color: Color(0xFF0D99FF),
                              width: 2,
                            ),
                          ),
                        ),
                        onSubmitted: applyDistance,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final delta in isMm
                        ? [-100.0, -50.0, 50.0, 100.0]
                        : [-0.1, -0.05, 0.05, 0.1])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            onPressed: () {
                              final cur = double.tryParse(
                                    textCtrl.text.replaceAll(',', '.').trim(),
                                  ) ??
                                  curVal;
                              final next = math.max(0.0, cur + delta);
                              textCtrl.text = isMm
                                  ? '${next.round()}'
                                  : next.toStringAsFixed(2);
                            },
                            child: Text(
                              '${delta > 0 ? '+' : ''}${isMm ? delta.round() : delta}',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Text(
                      'Длина стены: $wallLenStr',
                      style: TextStyle(fontSize: 11, color: subTextColor),
                    ),
                    const Spacer(),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF0D99FF),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () => applyDistance(textCtrl.text),
                      child: const Text(
                        'Применить',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

void showQuickEditLightDistanceDialog(
  BuildContext context,
  AppController controller,
  ElectricalItem item,
  ({Wall wall, Offset proj, double distCm}) wInfo,
) {
  final doc = controller.docStore.document;
  final isMm = doc.unitFormat == UnitFormat.millimeters;
  final double curVal =
      isMm ? (wInfo.distCm * 10.0).roundToDouble() : (wInfo.distCm / 100.0);
  final String unitSuffix = isMm ? 'мм' : 'м';

  showDialog(
    context: context,
    builder: (ctx) => DialogControllerScope(
      createControllers: () => [
        TextEditingController(
          text: isMm ? '${curVal.round()}' : curVal.toStringAsFixed(2),
        ),
      ],
      builder: (ctx, ctrls) {
        final textCtrl = ctrls[0];
        final isDark = controller.uiStore.isDarkTheme;
        final Color textColor =
            isDark ? Colors.white : const Color(0xFF0F172A);
        final Color subTextColor =
            isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
        final Color inputBg =
            isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
        final Color inputBorder =
            isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);

        void applyDistance(String text) {
          final val = double.tryParse(text.replaceAll(',', '.').trim());
          if (val != null && val > 0) {
            final newDistCm = isMm ? (val / 10.0) : (val * 100.0);
            final vec = item.position.toOffset - wInfo.proj;
            final curD = vec.distance;
            if (curD > 0.001) {
              final dir = vec / curD;
              final halfThick = wInfo.wall.thicknessCm / 2.0;
              final newPos = wInfo.proj + dir * (newDistCm + halfThick);
              controller.docStore.execute(
                MoveElectricalCommand(
                  itemId: item.id,
                  newPosition: newPos.toVec2,
                  newRotationDeg: item.rotationDeg,
                  newHostWallId: item.hostWallId,
                  newTAlongWall: item.tAlongWall,
                  newSideSign: item.sideSign,
                ),
              );
            }
          }
          Navigator.pop(ctx);
        }

        return Dialog(
          insetPadding: adaptiveDialogInsetPadding(context),
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
            ),
          ),
          child: Container(
            width: adaptiveDialogWidth(context, 340),
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0D99FF)
                            .withValues(alpha: isDark ? 0.2 : 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.lightbulb_outline,
                        size: 20,
                        color: Color(0xFF0D99FF),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.name,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: textColor,
                            ),
                          ),
                          Text(
                            'Расстояние от светильника до стены',
                            style: TextStyle(fontSize: 11.5, color: subTextColor),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close, size: 18, color: subTextColor),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Введите точное расстояние ($unitSuffix):',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: subTextColor,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: textCtrl,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                  decoration: InputDecoration(
                    suffixText: unitSuffix,
                    suffixStyle: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: subTextColor,
                    ),
                    isDense: true,
                    filled: true,
                    fillColor: inputBg,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: inputBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: inputBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                        color: Color(0xFF0D99FF),
                        width: 2,
                      ),
                    ),
                  ),
                  onSubmitted: applyDistance,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final delta in isMm
                        ? [-100.0, -50.0, 50.0, 100.0]
                        : [-0.1, -0.05, 0.05, 0.1])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            onPressed: () {
                              final cur = double.tryParse(
                                    textCtrl.text.replaceAll(',', '.').trim(),
                                  ) ??
                                  curVal;
                              final next = math.max(0.0, cur + delta);
                              textCtrl.text = isMm
                                  ? '${next.round()}'
                                  : next.toStringAsFixed(2);
                            },
                            child: Text(
                              '${delta > 0 ? '+' : ''}${isMm ? delta.round() : delta}',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF0D99FF),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () => applyDistance(textCtrl.text),
                      child: const Text(
                        'Применить',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

void showElectricalItemConfigDialog(
  BuildContext context,
  AppController controller,
  ElectricalItem item,
) {
  final doc = controller.docStore.document;
  final isMm = doc.unitFormat == UnitFormat.millimeters;
  final unitSuffix = isMm ? 'мм' : 'м';
  final binding = getElectricalWallBinding(
    item,
    doc.walls,
    controller.viewportStore.canvasScale,
  );

  double initialDist = 0.0;
  if (binding != null) {
    initialDist =
        isMm ? (binding.distCm * 10.0).roundToDouble() : (binding.distCm / 100.0);
  }
  bool tempShowLabel = item.showLabel;
  bool showCustomConsumerForm = false;
  bool customUnint = false;
  bool customWet = false;

  showDialog(
    context: context,
    builder: (ctx) => DialogControllerScope(
      createControllers: () => [
        TextEditingController(text: item.groupLabel),
        TextEditingController(text: '${item.heightFromFloorMm.round()}'),
        TextEditingController(
          text: binding != null
              ? (isMm ? '${initialDist.round()}' : initialDist.toStringAsFixed(2))
              : '',
        ),
        TextEditingController(),
        TextEditingController(),
      ],
      builder: (ctx, ctrls) {
        final groupCtrl = ctrls[0];
        final heightCtrl = ctrls[1];
        final distCtrl = ctrls[2];
        final customNameCtrl = ctrls[3];
        final customWattsCtrl = ctrls[4];
        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            final isDark = controller.uiStore.isDarkTheme;
            final Color textColor =
                isDark ? Colors.white : const Color(0xFF0F172A);
            final Color subTextColor =
                isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
            final Color labelColor =
                isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);
            final Color inputBg =
                isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
            final Color inputBorder =
                isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);

            return Dialog(
              backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: isDark
                      ? const Color(0xFF334155)
                      : const Color(0xFFCBD5E1),
                ),
              ),
              insetPadding: adaptiveDialogInsetPadding(context),
              child: Container(
                width: adaptiveDialogWidth(context, 380),
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0D99FF)
                                .withValues(alpha: isDark ? 0.2 : 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            item.type == ElectricalType.socket
                                ? Icons.power
                                : (item.type == ElectricalType.switchItem
                                    ? Icons.toggle_on_outlined
                                    : Icons.lightbulb_outline),
                            size: 22,
                            color: const Color(0xFF0D99FF),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.name,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  color: textColor,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                item.type == ElectricalType.light
                                    ? 'Потолочный светильник'
                                    : (item.type == ElectricalType.socket
                                        ? 'Розетка'
                                        : 'Выключатель'),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: subTextColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.close,
                            size: 20,
                            color: subTextColor,
                          ),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Divider(
                      color: isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFE2E8F0),
                      height: 1,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Группа электрики / Назначение:',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                        color: labelColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: groupCtrl,
                      style: TextStyle(
                        fontSize: 13,
                        color: textColor,
                        fontWeight: FontWeight.w500,
                      ),
                      decoration: InputDecoration(
                        hintText: 'например: кухня, ТВ, рабочая зона...',
                        hintStyle: TextStyle(
                          fontSize: 12,
                          color: subTextColor.withValues(alpha: 0.8),
                        ),
                        isDense: true,
                        filled: true,
                        fillColor: inputBg,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: inputBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: inputBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                            color: Color(0xFF0D99FF),
                            width: 1.5,
                          ),
                        ),
                      ),
                      onChanged: (val) {
                        controller.docStore.execute(
                          UpdateElectricalCommand(
                            itemId: item.id,
                            groupLabel: val.trim(),
                            mergeKey: 'elec_group_${item.id}',
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    if (item.subType == 'electrical_panel') ...[
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFF59E0B),
                            foregroundColor: Colors.black,
                          ),
                          icon: const Icon(Icons.electric_bolt_rounded, size: 18),
                          label: const Text(
                            'Собрать щиток и рассчитать нагрузки',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          onPressed: () {
                            Navigator.pop(ctx);
                            showElectricalCalculatorDialog(context, controller);
                          },
                        ),
                      ),
                      const SizedBox(height: 10),
                    ] else if (item.type == ElectricalType.socket) ...[
                      Builder(
                        builder: (_) {
                          final totalW = item.totalPowerWatts;
                          final amps = totalW / 230.0;
                          final isOver =
                              item.subType != 'socket_power' && totalW > 3520.0;
                          return Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: inputBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isOver ? Colors.redAccent : inputBorder,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Потребители (нагрузка):',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                        color: labelColor,
                                      ),
                                    ),
                                    Text(
                                      '${totalW.round()} Вт (${amps.toStringAsFixed(1)} А)',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                        color: isOver
                                            ? Colors.redAccent
                                            : const Color(0xFF0D99FF),
                                      ),
                                    ),
                                  ],
                                ),
                                if (isOver) ...[
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Превышен лимит обычной розетки 16 А (3520 Вт)!',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: Colors.redAccent,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                                if (item.consumers.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      for (final c in item.consumers)
                                        InputChip(
                                          visualDensity: VisualDensity.compact,
                                          label: Text(
                                            '${c.name} · ${c.powerWatts.round()} Вт${c.isUninterruptible ? " (24/7)" : ""}',
                                            style:
                                                const TextStyle(fontSize: 10.5),
                                          ),
                                          onDeleted: () {
                                            final next = item.consumers
                                                .where((x) => x.id != c.id)
                                                .map((x) => x.clone())
                                                .toList();
                                            controller.docStore.execute(
                                              UpdateElectricalCommand(
                                                itemId: item.id,
                                                consumers: next,
                                              ),
                                            );
                                            setDlgState(() {});
                                          },
                                        ),
                                    ],
                                  ),
                                ],
                                const SizedBox(height: 8),
                                DropdownButtonFormField<String>(
                                  key: ValueKey(
                                      'add_consumer_${item.id}_${item.consumers.length}_$showCustomConsumerForm'),
                                  isExpanded: true,
                                  initialValue: showCustomConsumerForm
                                      ? '__custom__'
                                      : null,
                                  hint: Text(
                                    '+ Добавить прибор к розетке...',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: subTextColor,
                                    ),
                                  ),
                                  dropdownColor: isDark
                                      ? const Color(0xFF1E293B)
                                      : Colors.white,
                                  decoration: InputDecoration(
                                    isDense: true,
                                    filled: true,
                                    fillColor: isDark
                                        ? const Color(0xFF1E293B)
                                        : Colors.white,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8),
                                      borderSide:
                                          BorderSide(color: inputBorder),
                                    ),
                                  ),
                                  items: [
                                    for (final p in kElectricalConsumerPresets)
                                      DropdownMenuItem<String>(
                                        value: p.id,
                                        child: Text(
                                          '${p.name} (${p.powerWatts.round()} Вт)',
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: textColor,
                                          ),
                                        ),
                                      ),
                                    const DropdownMenuItem<String>(
                                      value: '__custom__',
                                      child: Text(
                                        '+ Другое (ввести вручную)...',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF0D99FF),
                                        ),
                                      ),
                                    ),
                                  ],
                                  onChanged: (val) {
                                    if (val == null) return;
                                    if (val == '__custom__') {
                                      setDlgState(
                                        () => showCustomConsumerForm = true,
                                      );
                                      return;
                                    }
                                    final preset = kElectricalConsumerPresets
                                        .where((p) => p.id == val)
                                        .firstOrNull;
                                    if (preset == null) return;
                                    final next = [
                                      ...item.consumers.map((x) => x.clone()),
                                      ElectricalConsumer(
                                        name: preset.name,
                                        powerWatts: preset.powerWatts,
                                        cosPhi: preset.cosPhi,
                                        requiresDedicatedLine:
                                            preset.requiresDedicatedLine,
                                        isWetZone: preset.isWetZone,
                                        isUninterruptible:
                                            preset.isUninterruptible,
                                      ),
                                    ];
                                    controller.docStore.execute(
                                      UpdateElectricalCommand(
                                        itemId: item.id,
                                        consumers: next,
                                      ),
                                    );
                                    setDlgState(() {
                                      showCustomConsumerForm = false;
                                    });
                                  },
                                ),
                                if (showCustomConsumerForm) ...[
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        flex: 3,
                                        child: TextField(
                                          controller: customNameCtrl,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: textColor,
                                          ),
                                          decoration: const InputDecoration(
                                            labelText: 'Название прибора',
                                            isDense: true,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        flex: 2,
                                        child: TextField(
                                          controller: customWattsCtrl,
                                          keyboardType: TextInputType.number,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: textColor,
                                          ),
                                          decoration: const InputDecoration(
                                            labelText: 'Мощность (Вт)',
                                            isDense: true,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      FilterChip(
                                        visualDensity: VisualDensity.compact,
                                        label: const Text(
                                          'Неотключаемая (24/7)',
                                          style: TextStyle(fontSize: 10.5),
                                        ),
                                        selected: customUnint,
                                        onSelected: (v) => setDlgState(
                                            () => customUnint = v),
                                      ),
                                      FilterChip(
                                        visualDensity: VisualDensity.compact,
                                        label: const Text(
                                          'Влажная зона',
                                          style: TextStyle(fontSize: 10.5),
                                        ),
                                        selected: customWet,
                                        onSelected: (v) =>
                                            setDlgState(() => customWet = v),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      TextButton(
                                        onPressed: () => setDlgState(() {
                                          showCustomConsumerForm = false;
                                        }),
                                        child: const Text('Скрыть'),
                                      ),
                                      const SizedBox(width: 6),
                                      FilledButton(
                                        onPressed: () {
                                          final cName =
                                              customNameCtrl.text.trim();
                                          final cWatts = double.tryParse(
                                            customWattsCtrl.text
                                                .replaceAll(',', '.')
                                                .trim(),
                                          );
                                          if (cName.isEmpty ||
                                              cWatts == null ||
                                              cWatts <= 0) {
                                            return;
                                          }
                                          final next = [
                                            ...item.consumers
                                                .map((x) => x.clone()),
                                            ElectricalConsumer(
                                              name: cName,
                                              powerWatts: cWatts,
                                              requiresDedicatedLine:
                                                  cWatts >= 2000.0,
                                              isWetZone: customWet,
                                              isUninterruptible: customUnint,
                                            ),
                                          ];
                                          controller.docStore.execute(
                                            UpdateElectricalCommand(
                                              itemId: item.id,
                                              consumers: next,
                                            ),
                                          );
                                          customNameCtrl.clear();
                                          customWattsCtrl.clear();
                                          setDlgState(() {
                                            showCustomConsumerForm = false;
                                            customUnint = false;
                                            customWet = false;
                                          });
                                        },
                                        child: const Text('Добавить прибор'),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                    ],
                    Text(
                      'Группа автомата (Щит DIN / Кабель):',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                        color: labelColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final preset in kElectricalCircuitPresets)
                          ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              preset.labelRu,
                              style: const TextStyle(fontSize: 10.5),
                            ),
                            selected:
                                ElectricalProCalculator.inferCircuitGroupCode(
                                        item) ==
                                    preset.code,
                            onSelected: (_) {
                              controller.docStore.execute(
                                UpdateElectricalCommand(
                                  itemId: item.id,
                                  circuitGroupId: preset.code,
                                ),
                              );
                              setDlgState(() {});
                            },
                          ),
                      ],
                    ),
                    if (item.type == ElectricalType.switchItem) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Управление светильниками (связи на плане):',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                          color: labelColor,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Builder(
                        builder: (_) {
                          final lights = controller
                              .docStore.document.electricalItems
                              .where((e) => e.type == ElectricalType.light)
                              .toList();
                          if (lights.isEmpty) {
                            return Text(
                              'Светильники ещё не размещены',
                              style: TextStyle(fontSize: 11, color: subTextColor),
                            );
                          }
                          return Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final lt in lights)
                                FilterChip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    lt.groupLabel.isNotEmpty
                                        ? '${lt.name} (${lt.groupLabel})'
                                        : lt.name,
                                    style: const TextStyle(fontSize: 10.5),
                                  ),
                                  selected: item.linkedSwitchIds
                                          .contains(lt.id) ||
                                      lt.linkedSwitchIds.contains(item.id),
                                  onSelected: (sel) {
                                    toggleSwitchLightLink(
                                      controller,
                                      item,
                                      lt,
                                      sel,
                                    );
                                    setDlgState(() {});
                                  },
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                    if (item.type == ElectricalType.light) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Управляющие выключатели (связи на плане):',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                          color: labelColor,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Builder(
                        builder: (_) {
                          final switches = controller
                              .docStore.document.electricalItems
                              .where((e) => e.type == ElectricalType.switchItem)
                              .toList();
                          if (switches.isEmpty) {
                            return Text(
                              'Выключатели ещё не размещены',
                              style: TextStyle(fontSize: 11, color: subTextColor),
                            );
                          }
                          return Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final sw in switches)
                                FilterChip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    sw.groupLabel.isNotEmpty
                                        ? '${sw.name} (${sw.groupLabel})'
                                        : sw.name,
                                    style: const TextStyle(fontSize: 10.5),
                                  ),
                                  selected: item.linkedSwitchIds
                                          .contains(sw.id) ||
                                      sw.linkedSwitchIds.contains(item.id),
                                  onSelected: (sel) {
                                    toggleSwitchLightLink(
                                      controller,
                                      sw,
                                      item,
                                      sel,
                                    );
                                    setDlgState(() {});
                                  },
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                    const SizedBox(height: 10),
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      activeColor: const Color(0xFF0D99FF),
                      checkColor: Colors.white,
                      title: Text(
                        'Показать подпись над компонентом',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: textColor,
                        ),
                      ),
                      value: tempShowLabel,
                      onChanged: (val) {
                        final next = val ?? true;
                        setDlgState(() => tempShowLabel = next);
                        controller.docStore.execute(
                          UpdateElectricalCommand(
                            itemId: item.id,
                            showLabel: next,
                          ),
                        );
                      },
                    ),
                    if (item.type != ElectricalType.light &&
                        binding != null) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Расстояние от угла стены:',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                              color: labelColor,
                            ),
                          ),
                          Text(
                            binding.fromStart
                                ? '(от начала стены)'
                                : '(от конца стены)',
                            style: TextStyle(fontSize: 11, color: subTextColor),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          IconButton(
                            icon: Icon(
                              Icons.remove_circle_outline,
                              size: 22,
                              color: subTextColor,
                            ),
                            onPressed: () {
                              final cur = double.tryParse(
                                    distCtrl.text.replaceAll(',', '.').trim(),
                                  ) ??
                                  initialDist;
                              final step = isMm ? 50.0 : 0.05;
                              final next =
                                  math.max(isMm ? 50.0 : 0.05, cur - step);
                              distCtrl.text = isMm
                                  ? '${next.round()}'
                                  : next.toStringAsFixed(2);
                              final newDistCm =
                                  isMm ? (next / 10.0) : (next * 100.0);
                              setElectricalItemDistanceAlongWall(
                                controller,
                                item,
                                newDistCm,
                                fromStart: binding.fromStart,
                              );
                              setDlgState(() {});
                            },
                          ),
                          Expanded(
                            child: TextField(
                              controller: distCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: textColor,
                              ),
                              decoration: InputDecoration(
                                suffixText: unitSuffix,
                                suffixStyle: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: subTextColor,
                                  fontSize: 12,
                                ),
                                isDense: true,
                                filled: true,
                                fillColor: inputBg,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: BorderSide(color: inputBorder),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: BorderSide(color: inputBorder),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: const BorderSide(
                                    color: Color(0xFF0D99FF),
                                    width: 1.5,
                                  ),
                                ),
                              ),
                              onSubmitted: (val) {
                                final d = double.tryParse(
                                  val.replaceAll(',', '.').trim(),
                                );
                                if (d != null && d > 0) {
                                  final newDistCm =
                                      isMm ? (d / 10.0) : (d * 100.0);
                                  setElectricalItemDistanceAlongWall(
                                    controller,
                                    item,
                                    newDistCm,
                                    fromStart: binding.fromStart,
                                  );
                                  setDlgState(() {});
                                }
                              },
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              Icons.add_circle_outline,
                              size: 22,
                              color: subTextColor,
                            ),
                            onPressed: () {
                              final cur = double.tryParse(
                                    distCtrl.text.replaceAll(',', '.').trim(),
                                  ) ??
                                  initialDist;
                              final step = isMm ? 50.0 : 0.05;
                              final next = cur + step;
                              distCtrl.text = isMm
                                  ? '${next.round()}'
                                  : next.toStringAsFixed(2);
                              final newDistCm =
                                  isMm ? (next / 10.0) : (next * 100.0);
                              setElectricalItemDistanceAlongWall(
                                controller,
                                item,
                                newDistCm,
                                fromStart: binding.fromStart,
                              );
                              setDlgState(() {});
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Высота от пола:',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                              color: labelColor,
                            ),
                          ),
                          SizedBox(
                            width: 110,
                            child: TextField(
                              controller: heightCtrl,
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: textColor,
                              ),
                              decoration: InputDecoration(
                                suffixText: 'мм',
                                suffixStyle: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: subTextColor,
                                  fontSize: 12,
                                ),
                                isDense: true,
                                filled: true,
                                fillColor: inputBg,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: BorderSide(color: inputBorder),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: BorderSide(color: inputBorder),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: const BorderSide(
                                    color: Color(0xFF0D99FF),
                                    width: 1.5,
                                  ),
                                ),
                              ),
                              onSubmitted: (val) {
                                final h = double.tryParse(val);
                                if (h != null && h >= 0) {
                                  controller.docStore.execute(
                                    UpdateElectricalCommand(
                                      itemId: item.id,
                                      heightFromFloorMm: h,
                                    ),
                                  );
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (item.type == ElectricalType.light) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: inputBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: inputBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Привязка к ближайшим стенам:',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: textColor,
                              ),
                            ),
                            const SizedBox(height: 6),
                            ...findNearestWallsForLightOnWalls(
                              item.position.toOffset,
                              doc.walls,
                            ).map((wInfo) {
                              final distM = wInfo.distCm / 100.0;
                              final distStr =
                                  doc.unitFormat == UnitFormat.millimeters
                                      ? '${(distM * 1000).round()} мм'
                                      : '${distM.toStringAsFixed(2)} м';
                              return Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Text(
                                  '• До стены: $distStr',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: subTextColor,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFFEF4444),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                          ),
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text(
                            'Удалить',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onPressed: () {
                            controller.docStore.execute(
                              DeleteElectricalCommand({item.id}),
                            );
                            controller.selectionStore
                                .clearAll(keepBoundaryZone: true);
                            Navigator.pop(ctx);
                          },
                        ),
                        FilledButton(
                          onPressed: () {
                            if (binding != null) {
                              final d = double.tryParse(
                                distCtrl.text.replaceAll(',', '.').trim(),
                              );
                              if (d != null && d > 0) {
                                final newDistCm =
                                    isMm ? (d / 10.0) : (d * 100.0);
                                setElectricalItemDistanceAlongWall(
                                  controller,
                                  item,
                                  newDistCm,
                                  fromStart: binding.fromStart,
                                );
                              }
                            }
                            final h = double.tryParse(
                              heightCtrl.text.replaceAll(',', '.').trim(),
                            );
                            if (h != null &&
                                h >= 0 &&
                                h != item.heightFromFloorMm) {
                              controller.docStore.execute(
                                UpdateElectricalCommand(
                                  itemId: item.id,
                                  heightFromFloorMm: h,
                                ),
                              );
                            }
                            Navigator.pop(ctx);
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF0D99FF),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: const Text(
                            'Готово',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              ),
              ),
            );
          },
        );
      },
    ),
  );
}
