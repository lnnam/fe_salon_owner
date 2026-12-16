typedef DailyReportLoader = Future<Map<String, dynamic>> Function({
  required String from,
  required String to,
});

String _dateString(DateTime date) => '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

double _amount(Object? value, String field) {
  final number = value is num ? value.toDouble() : double.tryParse('$value');
  if (number == null || !number.isFinite) {
    throw FormatException('Invalid report amount: $field');
  }
  return number;
}

List<Map<String, dynamic>> _sortByDate(
    Object? value, String field, String description) {
  if (value is! List) {
    throw FormatException('Invalid $description list');
  }
  final entries = <({int index, DateTime date, Map<String, dynamic> item})>[];
  for (var index = 0; index < value.length; index++) {
    final item = value[index];
    if (item is! Map) throw FormatException('Invalid $description');
    final rawDate = item[field];
    final date = rawDate is String
        ? DateTime.tryParse(rawDate.replaceFirst(' ', 'T'))
        : null;
    if (date == null) throw FormatException('Invalid $description date');
    entries
        .add((index: index, date: date, item: Map<String, dynamic>.from(item)));
  }
  entries.sort((a, b) {
    final comparison = a.date.compareTo(b.date);
    return comparison != 0 ? comparison : a.index.compareTo(b.index);
  });
  return entries.map((entry) => entry.item).toList();
}

Map<String, dynamic> orderPosSalesReport(Map<String, dynamic> report) {
  final weeks = _sortByDate(report['weeks'], 'week_start', 'report week');
  for (final week in weeks) {
    final days = _sortByDate(week['days'], 'date', 'report day');
    for (final day in days) {
      day['receipts'] = _sortByDate(day['receipts'], 'datetime', 'sale');
    }
    week['days'] = days;
  }
  return {...report, 'weeks': weeks};
}

Future<Map<String, dynamic>> loadPosSalesReportRange({
  required DateTime from,
  required DateTime to,
  required DailyReportLoader loadReport,
}) async {
  final start = DateTime.utc(from.year, from.month, from.day);
  final end = DateTime.utc(to.year, to.month, to.day);
  final days = end.difference(start).inDays + 1;
  if (days < 1 || days > 365) {
    throw const FormatException('Select a date range of up to 365 days');
  }

  final requests = <Future<Map<String, dynamic>>>[];
  for (var offset = 0; offset < days; offset += 100) {
    final chunkStart = start.add(Duration(days: offset));
    final remaining = days - offset;
    final chunkEnd =
        chunkStart.add(Duration(days: remaining < 100 ? remaining - 1 : 99));
    requests.add(
        loadReport(from: _dateString(chunkStart), to: _dateString(chunkEnd)));
  }
  final reports = await Future.wait(requests);
  if (reports.length == 1) return reports.single;

  final totals = <String, double>{'income': 0, 'cash': 0, 'card': 0};
  final weeks = <String, Map<String, dynamic>>{};
  final seenDates = <String>{};

  for (final report in reports) {
    final chunkTotals = report['totals'];
    final chunkWeeks = report['weeks'];
    if (chunkTotals is! Map || chunkWeeks is! List) {
      throw const FormatException('Invalid daily report response');
    }
    for (final key in totals.keys) {
      totals[key] = totals[key]! + _amount(chunkTotals[key], key);
    }
    for (final rawWeek in chunkWeeks) {
      if (rawWeek is! Map) {
        throw const FormatException('Invalid report week');
      }
      final weekStart = rawWeek['week_start'];
      final weekDays = rawWeek['days'];
      if (weekStart is! String || weekStart.isEmpty || weekDays is! List) {
        throw const FormatException('Invalid report week');
      }
      final week = weeks.putIfAbsent(
          weekStart,
          () => {
                'week_start': weekStart,
                'total': 0.0,
                'days': <Map<String, dynamic>>[],
              });
      week['total'] =
          (week['total'] as double) + _amount(rawWeek['total'], 'week total');
      final mergedDays = week['days'] as List<Map<String, dynamic>>;
      for (final rawDay in weekDays) {
        if (rawDay is! Map || rawDay['date'] is! String) {
          throw const FormatException('Invalid report day');
        }
        final date = rawDay['date'] as String;
        if (!seenDates.add(date)) {
          throw FormatException('Duplicate report day: $date');
        }
        mergedDays.add(Map<String, dynamic>.from(rawDay));
      }
    }
  }

  final sortedWeeks = weeks.values.toList()
    ..sort((a, b) =>
        (a['week_start'] as String).compareTo(b['week_start'] as String));
  for (final week in sortedWeeks) {
    (week['days'] as List<Map<String, dynamic>>).sort(
      (a, b) => (a['date'] as String).compareTo(b['date'] as String),
    );
  }
  return {
    'date_from': _dateString(start),
    'date_to': _dateString(end),
    'totals': totals,
    'weeks': sortedWeeks,
  };
}
