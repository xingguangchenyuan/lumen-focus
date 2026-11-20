import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../app/settings.dart';
import '../../../core/ui.dart';
import '../providers/wallpaper_catalog.dart';

class BuiltinWallpaperGrid extends StatefulWidget {
  const BuiltinWallpaperGrid({
    super.key,
    this.selected,
    required this.onSelected,
    this.compact = false,
  });
  final WallpaperChoice? selected;
  final ValueChanged<WallpaperChoice> onSelected;
  final bool compact;
  @override
  State<BuiltinWallpaperGrid> createState() => _BuiltinWallpaperGridState();
}

class _BuiltinWallpaperGridState extends State<BuiltinWallpaperGrid> {
  WallpaperCategory? _category;
  @override
  Widget build(BuildContext context) {
    final visible = builtinWallpapers
        .where((w) => _category == null || w.category == _category)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!widget.compact) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip(context.l10n.copybafb97cd53, null),
                _chip(context.l10n.copy9ff135c083, WallpaperCategory.nature),
                _chip(context.l10n.copyeaf0395024, WallpaperCategory.city),
                _chip(context.l10n.copyb517f686b1, WallpaperCategory.minimal),
                _chip(context.l10n.copye97470cfea, WallpaperCategory.gradient),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: widget.compact
                ? 3
                : (MediaQuery.sizeOf(context).width > 700 ? 5 : 3),
            childAspectRatio: .72,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
          ),
          itemCount: widget.compact ? 6 : visible.length,
          itemBuilder: (context, index) {
            final wallpaper = visible[index];
            final selected =
                widget.selected?.kind == WallpaperKind.builtin &&
                widget.selected?.value == wallpaper.id;
            final label = context.t(wallpaper.titleZh, wallpaper.titleEn);
            return Semantics(
              button: true,
              selected: selected,
              label: label,
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.onSelected(wallpaper.choice);
                  },
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(
                        wallpaper.thumbnail,
                        fit: BoxFit.cover,
                        cacheWidth: 216,
                        excludeFromSemantics: true,
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.center,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Color(0x99090d20)],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 10,
                        right: 6,
                        bottom: 11,
                        child: Text(
                          label,
                          maxLines: 2,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (selected)
                        Positioned(
                          right: 8,
                          top: 8,
                          child: Container(
                            width: 25,
                            height: 25,
                            decoration: BoxDecoration(
                              color: context.accent,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              color: Color(0xff1a2039),
                              size: 17,
                            ),
                          ),
                        ),
                      if (selected)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: context.accent,
                                  width: 2.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _chip(String label, WallpaperCategory? category) => Padding(
    padding: const EdgeInsets.only(right: 7),
    child: ChoiceChip(
      label: Text(label),
      selected: _category == category,
      onSelected: (_) => setState(() => _category = category),
      visualDensity: VisualDensity.standard,
    ),
  );
}
