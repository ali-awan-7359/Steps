import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Picks one of a few choices; a solid block slides to the chosen one.
class Segments<T> extends StatelessWidget {
  const Segments({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
  });

  final Map<T, String> items;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final time = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 320);
    final at = items.keys.toList().indexOf(value);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.surfaceContainerHighest.withValues(alpha: .6),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              duration: time,
              curve: Curves.easeOutCubic,
              alignment: Alignment(
                items.length < 2 ? 0 : -1 + 2 * at / (items.length - 1),
                0,
              ),
              child: FractionallySizedBox(
                widthFactor: 1 / items.length,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: c.onSurface,
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final MapEntry(:key, value: label) in items.entries)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: key == value,
                    inMutuallyExclusiveGroup: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        if (key == value) return;
                        HapticFeedback.selectionClick();
                        onChanged(key);
                      },
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: AnimatedDefaultTextStyle(
                            duration: time,
                            style: DefaultTextStyle.of(context).style.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: key == value
                                  ? c.surface
                                  : c.onSurfaceVariant,
                            ),
                            child: Text(label),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
