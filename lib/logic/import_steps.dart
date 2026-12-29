import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../data/models.dart';
import 'dates.dart';
import 'history.dart';

const _maxDay = 200000;
const _maxFile = 200 << 20;

/// Reads the steps per day from another app's export: a CSV file, or a zip with
/// CSV files in it, such as those from Samsung Health and Google Takeout.
/// Throws [FormatException] with a message fit for the user.
Map<DateTime, int> readStepsFile(Uint8List bytes, {DateTime? now}) {
  final today = dayOf(now ?? DateTime.now());
  final days = <DateTime, int>{};
  void add(Map<DateTime, int> found) => found.forEach((d, n) {
    if (n > 0 && n <= _maxDay && !d.isAfter(today) && d.year >= 2000) {
      if (n > (days[d] ?? 0)) days[d] = n;
    }
  });
  if (bytes.length > 3 && bytes[0] == 0x50 && bytes[1] == 0x4B) {
    final Archive zip;
    try {
      zip = ZipDecoder().decodeBytes(bytes);
    } on Object {
      throw const FormatException('This zip file is damaged.');
    }
    var room = _maxFile;
    for (final f in zip.files) {
      final name = f.name.toLowerCase();
      if (!f.isFile || !name.endsWith('.csv')) continue;
      // Other files may hold steps of a single walk or minute.
      final known = _knownFiles.any(name.contains);
      if (zip.files.length > 3 && !known) continue;
      if ((room -= f.size) < 0) break;
      add(readStepsCsv(_text(f.readBytes() ?? Uint8List(0))));
    }
  } else {
    add(readStepsCsv(_text(bytes)));
  }
  if (days.isEmpty) {
    throw const FormatException(
      'No daily steps were found in this file. It needs a date and a steps '
      'column.',
    );
  }
  return days;
}

const _knownFiles = [
  'pedometer_day_summary',
  'step_daily_trend',
  'daily activity metrics.csv',
  'steps',
];

String _text(Uint8List b) {
  if (b.length > 1 && b[0] == 0xFF && b[1] == 0xFE) {
    return String.fromCharCodes([
      for (var i = 2; i + 1 < b.length; i += 2) b[i] | b[i + 1] << 8,
    ]);
  }
  final s = utf8.decode(b, allowMalformed: true);
  return s.startsWith('\uFEFF') ? s.substring(1) : s;
}

/// The steps per day in a CSV file; empty when it holds none.
Map<DateTime, int> readStepsCsv(String text) {
  final lines = const LineSplitter()
      .convert(text)
      .where((l) => l.trim().isNotEmpty)
      .toList();
  final samsung = lines.isNotEmpty && lines.first.startsWith('com.samsung');
  // Some exports start with a few lines about the file itself.
  for (var head = 0; head < lines.length && head < 10; head++) {
    for (final comma in const [',', ';', '\t']) {
      final names = [
        for (final n in _cells(lines[head], comma))
          n.toLowerCase().split('.').last.replaceAll('_', ' ').trim(),
      ];
      final steps = _find(names, _stepNames);
      final date = _find(names, _dateNames);
      if (steps < 0 || date < 0) continue;
      final rows = <(String, int)>[];
      for (final l in lines.skip(head + 1)) {
        final cells = _cells(l, comma);
        if (cells.length <= steps || cells.length <= date) continue;
        final n = _count(cells[steps]);
        if (n != null && cells[date].isNotEmpty) rows.add((cells[date], n));
      }
      return _perDay(rows, totals: samsung);
    }
  }
  return const {};
}

const _stepNames = [
  'steps', 'step count', 'total steps', 'steps count', 'stepcount', //
  'number of steps', 'schritte', 'pasos', 'pas', 'passi', 'passos', 'count',
];
const _dateNames = [
  'date', 'day', 'day time', 'start date', 'startdate', 'start time', 'time', //
  'start', 'timestamp', 'datum', 'fecha', 'data', 'tag',
];

int _find(List<String> names, List<String> wanted) {
  for (final w in wanted) {
    final i = names.indexOf(w);
    if (i >= 0) return i;
  }
  return -1;
}

List<String> _cells(String line, String comma) {
  final out = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (ch == '"') {
      if (quoted && i + 1 < line.length && line[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = !quoted;
      }
    } else if (ch == comma && !quoted) {
      out.add(cell.toString().trim());
      cell.clear();
    } else {
      cell.write(ch);
    }
  }
  return out..add(cell.toString().trim());
}

/// 8576, "8,576", "8.576" and 8576.0 are all the same number of steps.
int? _count(String s) {
  final plain = s.replaceAll(RegExp(r"[\s\u00A0\u202F']"), '');
  final grouped = RegExp(r'^\d{1,3}([.,]\d{3})+$').hasMatch(plain);
  final n = double.tryParse(
    grouped ? plain.replaceAll(RegExp('[.,]'), '') : plain,
  );
  return n == null || !n.isFinite || n < 0 ? null : n.round();
}

/// Rows at different times of one day are parts of it and are added up. Rows
/// with the same time, or from an app that repeats [totals] for each device,
/// describe the same walk, so the largest counts.
Map<DateTime, int> _perDay(List<(String, int)> rows, {required bool totals}) {
  final dates = _Dates([for (final (s, _) in rows) s]);
  final byTime = <DateTime, Map<DateTime, int>>{};
  for (final (s, n) in rows) {
    final at = dates.parse(s);
    if (at == null) continue;
    final day = byTime.putIfAbsent(dayOf(at), () => {});
    final key = totals ? dayOf(at) : at;
    if (n > (day[key] ?? -1)) day[key] = n;
  }
  return {
    for (final MapEntry(key: day, value: parts) in byTime.entries)
      day: parts.values.fold(0, (a, b) => a + b),
  };
}

/// Works out how a file writes its dates by looking at all of them.
class _Dates {
  _Dates(List<String> all) {
    final numbers = [for (final s in all) ?int.tryParse(s)]
        .where((n) => n > 100000000)
        .toList();
    _utcDays =
        numbers.isNotEmpty &&
        numbers.every((n) => _ms(n) % Duration.millisecondsPerDay == 0);
    var first = 0, second = 0;
    final monthFirst = <int>{}, dayFirst = <int>{};
    for (final s in all) {
      final m = _slashed.firstMatch(s);
      if (m == null) continue;
      final a = int.parse(m[1]!), b = int.parse(m[2]!), y = _year(m[3]!);
      if (a > first) first = a;
      if (b > second) second = b;
      if (a <= 12) monthFirst.add(_index(DateTime(y, a, b)));
      if (b <= 12) dayFirst.add(_index(DateTime(y, b, a)));
    }
    int runs(Set<int> days) => days.where((d) => days.contains(d + 1)).length;
    // When every number is 12 or less, days in a row settle it.
    _monthFirst =
        second > 12 || first <= 12 && runs(monthFirst) > runs(dayFirst);
  }

  static final _slashed = RegExp(
    r'^(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{4}|\d{2})(?!\d)(.*)$',
  );
  static final _yearFirst = RegExp(
    r'^(\d{4})[/.\-](\d{1,2})[/.\-](\d{1,2})(?!\d)(.*)$',
  );
  static final _clock = RegExp(r'(\d{1,2}):(\d{2})(?::(\d{2}))?\s*([ap]m)?');
  static final _word = RegExp(r'[a-z]{3,}');
  static const _months = [
    'jan', 'feb', 'mar', 'apr', 'may', 'jun', //
    'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
  ];

  static int _index(DateTime d) => daysBetween(DateTime(2000), d);

  late final bool _utcDays, _monthFirst;

  static int _year(String s) =>
      s.length == 2 ? 2000 + int.parse(s) : int.parse(s);
  static int _ms(int n) => n < 100000000000 ? n * 1000 : n;

  DateTime? parse(String s) {
    final n = int.tryParse(s);
    if (n != null) {
      if (n >= 20000101 && n <= 21001231) {
        return _date(n ~/ 10000, n ~/ 100 % 100, n % 100, '');
      }
      if (n < 100000000 || n > 9999999999999) return null;
      final at = DateTime.fromMillisecondsSinceEpoch(_ms(n), isUtc: _utcDays);
      return _utcDays ? DateTime(at.year, at.month, at.day) : at;
    }
    if (_yearFirst.firstMatch(s) case final m?) {
      return _date(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!), m[4]!);
    }
    if (_slashed.firstMatch(s) case final m?) {
      final a = int.parse(m[1]!), b = int.parse(m[2]!);
      return _date(
        _year(m[3]!),
        _monthFirst ? a : b,
        _monthFirst ? b : a,
        m[4]!,
      );
    }
    // "29 Dec 2026", "Tue, December 29, 2026".
    final lower = s.toLowerCase();
    for (final w in _word.allMatches(lower)) {
      final month = _months.indexOf(w[0]!.substring(0, 3)) + 1;
      if (month == 0) continue;
      final year = RegExp(r'\b(\d{4})\b').firstMatch(lower);
      final day = RegExp(r'\b(\d{1,2})\b(?!:)').firstMatch(lower);
      if (year == null || day == null) return null;
      return _date(int.parse(year[1]!), month, int.parse(day[1]!), lower);
    }
    return null;
  }

  static DateTime? _date(int y, int m, int d, String rest) {
    if (m < 1 || m > 12 || d < 1 || d > DateTime(y, m + 1, 0).day) return null;
    final t = _clock.firstMatch(rest.toLowerCase());
    if (t == null) return DateTime(y, m, d);
    var h = int.parse(t[1]!);
    if (t[4] != null) h = h % 12 + (t[4] == 'pm' ? 12 : 0);
    return DateTime(y, m, d, h, int.parse(t[2]!), int.parse(t[3] ?? '0'));
  }
}

/// What has to be added so each day reaches its imported total. A day that
/// already has more is left alone, and so is today, which is still counting.
/// Only the total is known, so it is spread evenly from 8:00 to 20:00.
List<HourStat> hoursToAdd(
  StepHistory history,
  Map<DateTime, int> days,
  DateTime now,
) {
  const from = 8, hours = 12;
  final out = <HourStat>[];
  days.forEach((d, total) {
    final missing = total - history.day(d).steps;
    if (missing <= 0 || !d.isBefore(dayOf(now))) return;
    final had = history.hoursOf(d);
    for (var i = 0; i < hours; i++) {
      final share = missing * (i + 1) ~/ hours - missing * i ~/ hours;
      if (share == 0) continue;
      final steps = had[from + i] + share;
      out.add(
        HourStat(
          DateTime(d.year, d.month, d.day, from + i),
          steps,
          // Active time is unknown, so assume an ordinary cadence.
          (steps * 545).clamp(0, 3600000),
        ),
      );
    }
  });
  return out;
}
