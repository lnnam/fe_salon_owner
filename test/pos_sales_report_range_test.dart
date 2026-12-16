import 'package:flutter_test/flutter_test.dart';
import 'package:salonapp/services/pos_sales_report_range.dart';

Map<String, dynamic> emptyReport() => {
      'totals': {'income': 0, 'cash': 0, 'card': 0},
      'weeks': [],
    };

void main() {
  test('orders weeks, days and sales oldest first without changing ties', () {
    final original = {
      'totals': {'income': 9},
      'weeks': [
        {
          'week_start': '2026-12-21',
          'days': [
            {'date': '2026-12-21', 'receipts': []},
          ],
        },
        {
          'week_start': '2026-12-14',
          'days': [
            {'date': '2026-12-15', 'receipts': []},
            {
              'date': '2026-12-14',
              'receipts': [
                {'sale_key': 'late', 'datetime': '2026-12-14T11:00:00Z'},
                {'sale_key': 'first', 'datetime': '2026-12-14T09:00:00Z'},
                {'sale_key': 'tie', 'datetime': '2026-12-14T10:00:00+01:00'},
              ],
            },
          ],
        },
      ],
    };

    final ordered = orderPosSalesReport(original);
    final weeks = ordered['weeks'] as List;
    expect(
        weeks.map((week) => week['week_start']), ['2026-12-14', '2026-12-21']);
    final days = weeks.first['days'] as List;
    expect(days.map((day) => day['date']), ['2026-12-14', '2026-12-15']);
    expect(
      (days.first['receipts'] as List).map((sale) => sale['sale_key']),
      ['first', 'tie', 'late'],
    );
    expect(ordered['totals'], original['totals']);
    expect((original['weeks'] as List).first['week_start'], '2026-12-21');
  });

  test('reports invalid sale dates instead of guessing their order', () {
    expect(
      () => orderPosSalesReport({
        'weeks': [
          {
            'week_start': '2026-12-14',
            'days': [
              {
                'date': '2026-12-14',
                'receipts': [
                  {'datetime': 'not-a-date'},
                ],
              },
            ],
          },
        ],
      }),
      throwsFormatException,
    );
  });

  test('loads 365 inclusive days in non-overlapping 100-day chunks', () async {
    final requests = <String>[];
    final result = await loadPosSalesReportRange(
      from: DateTime(2024, 3, 1),
      to: DateTime(2025, 2, 28),
      loadReport: ({required from, required to}) async {
        requests.add('$from/$to');
        return emptyReport();
      },
    );

    expect(requests, [
      '2024-03-01/2024-06-08',
      '2024-06-09/2024-09-16',
      '2024-09-17/2024-12-25',
      '2024-12-26/2025-02-28',
    ]);
    expect(result['date_from'], '2024-03-01');
    expect(result['date_to'], '2025-02-28');
    expect(result['totals'], {'income': 0.0, 'cash': 0.0, 'card': 0.0});
  });

  test('merges a week split across chunks without losing days or totals',
      () async {
    final result = await loadPosSalesReportRange(
      from: DateTime(2026, 1, 1),
      to: DateTime(2026, 4, 11),
      loadReport: ({required from, required to}) async {
        final first = from == '2026-01-01';
        final amount = first ? 10 : 20;
        return {
          'totals': {
            'income': amount,
            'cash': first ? 10 : 0,
            'card': first ? 0 : 20,
          },
          'weeks': [
            {
              'week_start': '2026-04-06',
              'total': amount,
              'days': [
                {
                  'date': first ? '2026-04-10' : '2026-04-11',
                  'total': amount,
                  'receipts': [
                    {'sale_key': first ? '1' : '2'},
                  ],
                },
              ],
            },
          ],
        };
      },
    );

    expect(result['totals'], {'income': 30.0, 'cash': 10.0, 'card': 20.0});
    final weeks = result['weeks'] as List;
    expect(weeks, hasLength(1));
    expect(weeks.single['total'], 30.0);
    final days = weeks.single['days'] as List;
    expect(days.map((day) => day['date']), ['2026-04-10', '2026-04-11']);
    expect(days.map((day) => day['receipts'][0]['sale_key']), ['1', '2']);
  });

  test('uses one request for 100 days and rejects 366 days', () async {
    final requests = <String>[];
    Future<Map<String, dynamic>> load(
        {required String from, required String to}) async {
      requests.add('$from/$to');
      return emptyReport();
    }

    await loadPosSalesReportRange(
      from: DateTime(2026, 1, 1),
      to: DateTime(2026, 4, 10),
      loadReport: load,
    );
    expect(requests, ['2026-01-01/2026-04-10']);
    await expectLater(
      loadPosSalesReportRange(
        from: DateTime(2024, 1, 1),
        to: DateTime(2024, 12, 31),
        loadReport: load,
      ),
      throwsFormatException,
    );
    expect(requests, hasLength(1));
  });

  test('does not return a partial report if a chunk fails', () async {
    await expectLater(
      loadPosSalesReportRange(
        from: DateTime(2026, 1, 1),
        to: DateTime(2026, 4, 11),
        loadReport: ({required from, required to}) async {
          if (from != '2026-01-01') throw StateError('API unavailable');
          return emptyReport();
        },
      ),
      throwsStateError,
    );
  });
}
