import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'touch.dart';

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    this.title,
    this.icon,
    this.color,
    this.trailing,
    this.onTap,
    required this.child,
  });

  final String? title;
  final IconData? icon;

  /// Colours the icon.
  final Color? color;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final tint = color ?? c.primary;
    final card = Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: c.surfaceContainerLow,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (title != null) ...[
                  Row(
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: 24, color: tint),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Text(
                          title!,
                          style: t.textTheme.titleMedium?.copyWith(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      ?trailing,
                    ],
                  ),
                  const SizedBox(height: 14),
                ],
                child,
              ],
            ),
          ),
        ),
      ),
    );
    return onTap == null ? card : Bouncy(scale: .98, child: card);
  }
}

class IconBubble extends StatelessWidget {
  const IconBubble(this.icon, this.color, {super.key, this.size = 36});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color.withValues(alpha: .18),
      borderRadius: BorderRadius.circular(size * .32),
    ),
    child: Icon(icon, size: size * .58, color: color),
  );
}

/// A big number with its unit, on a block in the colour of what it counts.
class MetricTile extends StatelessWidget {
  const MetricTile(this.icon, this.color, this.value, this.label, {super.key});

  final IconData icon;
  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: color,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: onAccent, size: 22),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: t.textTheme.headlineSmall?.copyWith(
                  color: onAccent,
                  fontVariations: wide,
                ),
              ),
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.textTheme.bodySmall?.copyWith(
                color: onAccent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lays tiles out in rows of equal height. A short last row fills the width.
class TileGrid extends StatelessWidget {
  const TileGrid(this.tiles, {super.key, this.columns = 3});

  final List<Widget> tiles;
  final int columns;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 10,
    children: [
      for (var i = 0; i < tiles.length; i += columns)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              for (final tile in tiles.skip(i).take(columns))
                Expanded(child: tile),
            ],
          ),
        ),
    ],
  );
}

/// The main action on a screen, a solid block of the accent.
class MainButton extends StatelessWidget {
  const MainButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final on = onPressed != null;
    return Opacity(
      opacity: on ? 1 : .5,
      child: Bouncy(
        scale: on ? .95 : 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: look.accent.color,
            borderRadius: BorderRadius.circular(18),
          ),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.transparent,
              disabledBackgroundColor: Colors.transparent,
              foregroundColor: onAccent,
              disabledForegroundColor: onAccent,
              shadowColor: Colors.transparent,
              minimumSize: const Size(48, 54),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            onPressed: onPressed,
            icon: icon == null ? null : Icon(icon),
            label: Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ),
    );
  }
}

/// A thick rounded progress bar in the accent.
class ProgressBar extends StatelessWidget {
  const ProgressBar(this.fraction, {super.key, this.height = 10, this.color});

  final double fraction;
  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Semantics(
      value: '${(fraction.clamp(0, 1) * 100).round()}%',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: Container(
          height: height,
          alignment: Alignment.centerLeft,
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: FractionallySizedBox(
            widthFactor: fraction.clamp(0, 1).toDouble(),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(height),
                color: color ?? look.accent.color,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }
}

class Pill extends StatelessWidget {
  const Pill(this.icon, this.text, this.color, {super.key});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .16),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 5),
        Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    ),
  );
}

/// A number with its name underneath.
class Stat extends StatelessWidget {
  const Stat(this.value, this.label, {super.key});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return MergeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: t.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: t.textTheme.bodySmall?.copyWith(
              color: t.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class StatRow extends StatelessWidget {
  const StatRow(this.stats, {super.key});

  final List<Stat> stats;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [for (final s in stats) Expanded(child: s)],
  );
}

/// A padded scrolling page with even gaps between its children.
///
/// All of them are laid out at once. A lazy list only guesses its length until
/// it has seen every card, and each new guess makes a fast scroll stutter.
class PageList extends StatelessWidget {
  const PageList({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    // Pulling down to refresh works on short pages too.
    physics: const AlwaysScrollableScrollPhysics(),
    padding: EdgeInsets.fromLTRB(
      16,
      8,
      16,
      24 + MediaQuery.paddingOf(context).bottom,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [for (final child in children) RepaintBoundary(child: child)],
    ),
  );
}

/// Pages stop firmly at their ends instead of stretching.
class FirmScroll extends MaterialScrollBehavior {
  const FirmScroll();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

class Note extends StatelessWidget {
  const Note(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
  );
}

/// Shows a short message. With [undo], it offers to take the action back.
void toast(BuildContext context, String message, {VoidCallback? undo}) =>
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 4),
          persist: false,
          action: undo == null
              ? null
              : SnackBarAction(label: 'Undo', onPressed: undo),
        ),
      );

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// Asks for a number between [min] and [max]; returns null when cancelled.
Future<double?> askNumber(
  BuildContext context, {
  required String title,
  required double min,
  required double max,
  double? initial,
  String? unit,
  String? help,
  int digits = 0,
}) => showDialog<double>(
  context: context,
  builder: (_) => _NumberDialog(title, min, max, initial, unit, help, digits),
);

class _NumberDialog extends StatefulWidget {
  const _NumberDialog(
    this.title,
    this.min,
    this.max,
    this.initial,
    this.unit,
    this.help,
    this.digits,
  );

  final String title;
  final double min, max;
  final double? initial;
  final String? unit, help;
  final int digits;

  @override
  State<_NumberDialog> createState() => _NumberDialogState();
}

class _NumberDialogState extends State<_NumberDialog> {
  late final _text = TextEditingController(
    text: widget.initial?.toStringAsFixed(widget.digits) ?? '',
  );
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final v = double.tryParse(_text.text.trim().replaceAll(',', '.'));
    if (v == null || v < widget.min || v > widget.max) {
      setState(
        () => _error =
            'Enter a number from ${widget.min.toStringAsFixed(0)} '
            'to ${widget.max.toStringAsFixed(0)}',
      );
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _text,
      autofocus: true,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        suffixText: widget.unit,
        helperText: widget.help,
        helperMaxLines: 3,
        errorText: _error,
      ),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Save')),
    ],
  );
}
