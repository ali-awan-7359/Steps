import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../logic/dates.dart';
import '../../logic/metrics.dart';
import '../theme.dart';
import 'common.dart';

/// Lets the user correct the steps of any hour: date, time, steps.
Future<void> editSteps(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => const EditStepsSheet(),
);

class EditStepsSheet extends StatefulWidget {
  const EditStepsSheet({super.key});

  @override
  State<EditStepsSheet> createState() => _EditStepsSheetState();
}

class _EditStepsSheetState extends State<EditStepsSheet> {
  static const _most = 30000;

  late DateTime _hour = hourOf(DateTime.now());
  final _text = TextEditingController();

  /// What the hour had when it was picked. Steps walked since then are kept.
  int _shown = 0;
  bool _started = false;
  String? _error;

  bool get _today => dayOf(_hour) == dayOf(DateTime.now());

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _pick(_hour);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _pick(DateTime hour) {
    final now = hourOf(DateTime.now());
    _hour = hour.isAfter(now) ? now : hour;
    _shown = AppScope.of(context).history.stepsAt(_hour);
    _text.text = '$_shown';
    _error = null;
  }

  Future<void> _date() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _hour,
      firstDate: DateTime(2010),
      lastDate: now,
    );
    if (d == null || !mounted) return;
    setState(() => _pick(DateTime(d.year, d.month, d.day, _hour.hour)));
  }

  void _add(int n) => setState(() {
    final v = (int.tryParse(_text.text) ?? 0) + n;
    _text.text = '${v.clamp(0, _most)}';
    _error = null;
  });

  Future<void> _save(AppState app) async {
    final v = int.tryParse(_text.text);
    if (v == null || v > _most) {
      setState(() => _error = 'Enter a number from 0 to ${fmtInt(_most)}');
      return;
    }
    final by = v - _shown, hour = _hour;
    if (by != 0) {
      HapticFeedback.mediumImpact();
      toast(
        context,
        by > 0 ? '${fmtInt(by)} steps added' : '${fmtInt(-by)} steps removed',
        undo: () => app.adjustSteps(hour, -by),
      );
    }
    Navigator.pop(context);
    if (by != 0) await app.adjustSteps(hour, by);
  }

  Future<void> _undo(AppState app) async {
    await app.undoEdit(_hour);
    if (mounted) setState(() => _pick(_hour));
  }

  static String _span(int h) =>
      '${h.toString().padLeft(2, '0')}:00 – '
      '${((h + 1) % 24).toString().padLeft(2, '0')}:00';

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final now = DateTime.now();
    final edited = app.history.isEdited(_hour);
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            const Text(
              'Edit steps',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontVariations: wide),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: _date,
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Date',
                  suffixIcon: Icon(Icons.calendar_month),
                ),
                child: Text(
                  _today ? 'Today' : '${shortDay(_hour)} ${_hour.year}',
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ),
            DropdownButtonFormField<int>(
              key: ValueKey(_hour),
              initialValue: _hour.hour,
              isExpanded: true,
              menuMaxHeight: 320,
              decoration: const InputDecoration(labelText: 'Time'),
              items: [
                for (var h = 0; h <= (_today ? now.hour : 23); h++)
                  DropdownMenuItem(value: h, child: Text(_span(h))),
              ],
              onChanged: (h) => setState(
                () => _pick(DateTime(_hour.year, _hour.month, _hour.day, h!)),
              ),
            ),
            TextField(
              controller: _text,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(5),
              ],
              decoration: InputDecoration(
                labelText: 'Steps in this hour',
                errorText: _error,
                helperText: edited
                    ? 'Your phone counted '
                          '${fmtInt(app.history.countedAt(_hour))}.'
                    : null,
              ),
              onSubmitted: (_) => _save(app),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final n in const [100, 500, 1000])
                  ActionChip(
                    label: Text('+${fmtInt(n)}'),
                    onPressed: () => _add(n),
                  ),
                if (edited)
                  ActionChip(
                    avatar: const Icon(Icons.undo),
                    label: const Text('Undo my edit'),
                    onPressed: () => _undo(app),
                  ),
              ],
            ),
            MainButton(label: 'Save', onPressed: () => _save(app)),
          ],
        ),
      ),
    );
  }
}
