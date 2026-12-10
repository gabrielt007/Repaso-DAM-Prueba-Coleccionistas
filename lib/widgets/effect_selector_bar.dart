import 'package:material_ui/material_ui.dart';

import '../models/photo_effect.dart';

/// Horizontal scrollable selector for choosing a live or post-capture photo effect.
class EffectSelectorBar extends StatelessWidget {
  const EffectSelectorBar({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final PhotoEffect selected;
  final ValueChanged<PhotoEffect> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SizedBox(
      height: 76,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: PhotoEffect.values.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final effect = PhotoEffect.values[index];
          final isSelected = effect == selected;

          return InkWell(
            onTap: () => onSelected(effect),
            borderRadius: BorderRadius.circular(14),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 72,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected
                    ? scheme.primary.withValues(alpha: 0.22)
                    : Colors.black.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isSelected
                      ? scheme.primary
                      : Colors.white.withValues(alpha: 0.18),
                  width: isSelected ? 2 : 1,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    effect.icon,
                    size: 22,
                    color: isSelected ? scheme.primary : Colors.white,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    effect.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected ? scheme.primary : Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
