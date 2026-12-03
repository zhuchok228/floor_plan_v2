import 'package:flutter/material.dart';

import '../../../services/assets/asset_catalog_service.dart';
import 'single_texture_preview.dart';

class VisualTextureSelectorGrid extends StatefulWidget {
  final AssetCatalogService assetCatalog;
  final bool isDarkTheme;
  final String? currentTextureId;
  final ValueChanged<String?> onSelect;

  const VisualTextureSelectorGrid({
    super.key,
    required this.assetCatalog,
    required this.isDarkTheme,
    required this.currentTextureId,
    required this.onSelect,
  });

  @override
  State<VisualTextureSelectorGrid> createState() =>
      _VisualTextureSelectorGridState();
}

class _VisualTextureSelectorGridState extends State<VisualTextureSelectorGrid> {
  String _selectedCat = 'Все';

  @override
  Widget build(BuildContext context) {
    final catalog = widget.assetCatalog.textures;
    final categories = ['Все', ...catalog.map((t) => t.category).toSet()];
    final filtered = _selectedCat == 'Все'
        ? catalog
        : catalog.where((t) => t.category == _selectedCat).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: 38,
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: widget.isDarkTheme
                ? const Color(0xFF1E293B)
                : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: widget.isDarkTheme
                  ? const Color(0xFF334155)
                  : const Color(0xFFCBD5E1),
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: categories.contains(_selectedCat) ? _selectedCat : 'Все',
              isExpanded: true,
              dropdownColor:
                  widget.isDarkTheme ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(8),
              icon: const Icon(
                Icons.arrow_drop_down_rounded,
                size: 24,
                color: Color(0xFF0D99FF),
              ),
              items: categories.map((cat) {
                final count = cat == 'Все'
                    ? catalog.length
                    : catalog.where((t) => t.category == cat).length;
                return DropdownMenuItem<String>(
                  value: cat,
                  child: Row(
                    children: [
                      Icon(
                        cat == 'Все'
                            ? Icons.category_rounded
                            : Icons.folder_open_rounded,
                        size: 16,
                        color: const Color(0xFF0D99FF),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          cat,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: cat == _selectedCat
                                ? FontWeight.bold
                                : FontWeight.w500,
                            color: widget.isDarkTheme
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: (widget.isDarkTheme
                                  ? Colors.white
                                  : Colors.black)
                              .withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$count',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: widget.isDarkTheme
                                ? Colors.white70
                                : const Color(0xFF64748B),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
              onChanged: (newCat) {
                if (newCat != null) setState(() => _selectedCat = newCat);
              },
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 220,
          width: double.infinity,
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 145,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.1,
            ),
            itemCount: filtered.length + 1,
            itemBuilder: (ctx, idx) {
              if (idx == 0) {
                final isNone = widget.currentTextureId == null;
                return InkWell(
                  onTap: () => widget.onSelect(null),
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isNone
                            ? const Color(0xFF0D99FF)
                            : Colors.grey.shade300,
                        width: isNone ? 2.5 : 1.0,
                      ),
                    ),
                    child: const Center(
                      child: Padding(
                        padding: EdgeInsets.all(6.0),
                        child: Text(
                          'Без текстуры\n(Базовый цвет)',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }

              final tex = filtered[idx - 1];
              final isSel = widget.currentTextureId == tex.id;
              widget.assetCatalog.ensureThumbnailLoaded(tex.id);
              return InkWell(
                onTap: () {
                  widget.assetCatalog.ensureFullResLoaded(tex.id);
                  widget.onSelect(tex.id);
                },
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isSel
                          ? const Color(0xFF0D99FF)
                          : Colors.grey.shade300,
                      width: isSel ? 3.0 : 1.2,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6),
                          ),
                          child: ListenableBuilder(
                            listenable: widget.assetCatalog,
                            builder: (_, _) {
                              final img = widget.assetCatalog
                                      .getThumbnailIfLoaded(tex.id) ??
                                  widget.assetCatalog
                                      .getFullResIfLoaded(tex.id);
                              if (img == null) {
                                return Container(
                                  color: Colors.grey.shade300,
                                  child: const Center(
                                    child: Icon(
                                      Icons.texture_rounded,
                                      size: 22,
                                      color: Colors.black38,
                                    ),
                                  ),
                                );
                              }
                              return CustomPaint(
                                painter: SingleTexturePreviewPainter(image: img),
                              );
                            },
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        color: isSel ? const Color(0xFFDBEAFE) : Colors.white,
                        child: Text(
                          '${tex.category}: ${tex.name}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF0F172A),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
