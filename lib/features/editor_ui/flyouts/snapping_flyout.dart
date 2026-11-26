import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../domain/models/editor_enums.dart';
import '../utils/cad_ui_helpers.dart';

class SnappingFlyout extends StatelessWidget {
  final AppController controller;

  const SnappingFlyout({
    super.key,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller.docStore, controller.uiStore]),
      builder: (_, _) {
        final isDark = controller.uiStore.isDarkTheme;
        final snapConfig = controller.docStore.document.snapSettings;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.attractions_outlined,
                  color: Color(0xFF059669),
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Привязки CAD (Snapping)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(
                    Icons.close,
                    size: 18,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () => controller.uiStore
                      .setActiveDockFlyout(ActiveDockFlyout.none),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  'Шаг сетки:',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: kGridStepsCm.map((step) {
                        final isSel = snapConfig.gridStepCm == step;
                        return Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: ChoiceChip(
                            label: Text(
                              '${step.toInt()} см',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: isSel
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                            selected: isSel,
                            onSelected: (_) {
                              snapConfig.gridStepCm = step;
                              controller.docStore.mutateAndBump();
                            },
                            visualDensity: VisualDensity.compact,
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
            ),
            Divider(
              color: isDark ? Colors.white24 : const Color(0xFFE2E8F0),
              height: 12,
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Привязка к сетке (шаг ${snapConfig.gridStepCm.toInt()} см)',
                      style: const TextStyle(fontSize: 12),
                    ),
                    value: snapConfig.snapToGrid,
                    onChanged: (v) {
                      snapConfig.snapToGrid = v;
                      controller.uiStore.setShowGrid(v);
                      controller.docStore.mutateAndBump();
                    },
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'К краям (граням) стен (Face/Edge)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    subtitle: const Text(
                      'Для точной рулетки и чистовых размеров',
                      style: TextStyle(fontSize: 10),
                    ),
                    value: snapConfig.snapToWallFaces,
                    onChanged: (v) {
                      snapConfig.snapToWallFaces = v;
                      controller.docStore.mutateAndBump();
                    },
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'К концам и углам стен (Endpoint)',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: snapConfig.snapToEndpoints,
                    onChanged: (v) {
                      snapConfig.snapToEndpoints = v;
                      controller.docStore.mutateAndBump();
                    },
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'К линиям стен (Nearest)',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: snapConfig.snapToWallLines,
                    onChanged: (v) {
                      snapConfig.snapToWallLines = v;
                      controller.docStore.mutateAndBump();
                    },
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'К серединам стен (Midpoint)',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: snapConfig.snapToMidpoints,
                    onChanged: (v) {
                      snapConfig.snapToMidpoints = v;
                      controller.docStore.mutateAndBump();
                    },
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Линии выравнивания (Extension)',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: snapConfig.snapAlignmentLines,
                    onChanged: (v) {
                      snapConfig.snapAlignmentLines = v;
                      controller.docStore.mutateAndBump();
                    },
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Ортогональность 0° / 90° (Ortho)',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: snapConfig.snapOrtho90,
                    onChanged: (v) {
                      snapConfig.snapOrtho90 = v;
                      controller.docStore.mutateAndBump();
                    },
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
