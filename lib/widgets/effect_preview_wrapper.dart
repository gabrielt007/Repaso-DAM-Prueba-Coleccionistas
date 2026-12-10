import 'package:material_ui/material_ui.dart';

import '../models/photo_effect.dart';

/// Wraps any preview widget (camera viewfinder or captured photo) with the
/// selected [PhotoEffect] color matrix and optional vignette overlay.
class EffectPreviewWrapper extends StatelessWidget {
  const EffectPreviewWrapper({
    super.key,
    required this.effect,
    required this.child,
  });

  final PhotoEffect effect;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    Widget content = effect == PhotoEffect.original
        ? child
        : ColorFiltered(
            colorFilter: effect.colorFilter,
            child: child,
          );

    if (!effect.hasVignette) return content;

    return Stack(
      fit: StackFit.passthrough,
      children: [
        content,
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  radius: 0.95,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.45),
                  ],
                  stops: const [0.48, 1.0],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
