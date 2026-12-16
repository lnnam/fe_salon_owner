import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:salonapp/ui/pos/report_daily.dart';

void main() {
  testWidgets('loads 365 days and preserves weekly payment totals',
      (tester) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = DateTime(today.year, today.month, today.day - 364);
    final firstBoundary = DateTime(start.year, start.month, start.day + 99);
    final boundaryIndex = firstBoundary.weekday == DateTime.sunday ? 1 : 0;
    final boundary =
        DateTime(start.year, start.month, start.day + boundaryIndex * 100 + 99);
    final nextDay = DateTime(boundary.year, boundary.month, boundary.day + 1);
    final monday = DateTime(
        boundary.year, boundary.month, boundary.day - boundary.weekday + 1);
    final requests = <Map<String, String>>[];

    String format(DateTime date) => '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';

    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: ReportDailyScreen()));
      await tester.pumpAndSettle();
      expect(requests, hasLength(1));

      await tester.tap(find.text('Date From'));
      await tester.pumpAndSettle();
      final fromPicker =
          tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));
      expect(fromPicker.firstDate, start);
      await tester.tap(find.byTooltip('Switch to input'));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byType(TextField), '${start.month}/${start.day}/${start.year}');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(requests, hasLength(5));
      final chunks = requests.skip(1).toList();
      for (var i = 0; i < 4; i++) {
        final chunkStart =
            DateTime(start.year, start.month, start.day + i * 100);
        final chunkEnd = i == 3
            ? today
            : DateTime(chunkStart.year, chunkStart.month, chunkStart.day + 99);
        expect(chunks[i], {'from': format(chunkStart), 'to': format(chunkEnd)});
      }
      expect(find.text('Week ${format(monday)}'), findsOneWidget);
      expect(find.text('Total: £30.00'), findsOneWidget);
      expect(find.text('Cash: £13.00'), findsOneWidget);
      expect(find.text('Card: £17.00'), findsOneWidget);

      await tester.tap(find.text('Date To'));
      await tester.pumpAndSettle();
      final toPicker =
          tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));
      expect(toPicker.lastDate, today);
    },
        () => MockClient((request) async {
              final params =
                  Map<String, String>.from(request.url.queryParameters);
              requests.add(params);
              final first = params['to'] == format(boundary);
              final second = params['from'] == format(nextDay);
              final amount = first
                  ? 10
                  : second
                      ? 20
                      : 0;
              return http.Response(
                jsonEncode({
                  'date_from': params['from'],
                  'date_to': params['to'],
                  'totals': {
                    'income': amount,
                    'cash': first
                        ? 9
                        : second
                            ? 4
                            : 0,
                    'card': first
                        ? 1
                        : second
                            ? 16
                            : 0,
                  },
                  'weeks': first || second
                      ? [
                          {
                            'week_start': format(monday),
                            'total': amount,
                            if (first) ...{'cash_total': 9, 'card_total': 1},
                            'days': [
                              {
                                'date': format(first ? boundary : nextDay),
                                'total': amount,
                                'cash_total': first ? 1 : 4,
                                'card_total': first ? 9 : 16,
                                'receipts': [],
                              },
                            ],
                          },
                        ]
                      : [],
                }),
                200,
              );
            }));
  });

  testWidgets('reports a failed chunk and retries the whole range',
      (tester) async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day - 364);
    var requests = 0;
    var fail = true;

    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: ReportDailyScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Date From'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Switch to input'));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byType(TextField), '${start.month}/${start.day}/${start.year}');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(requests, 5);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('No sales in selected date range'), findsNothing);

      fail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(requests, 9);
      expect(find.text('Retry'), findsNothing);
      expect(find.text('No sales in selected date range'), findsOneWidget);
    },
        () => MockClient((request) async {
              requests++;
              if (fail && requests == 3) {
                return http.Response('Report unavailable', 500);
              }
              return http.Response(
                jsonEncode({
                  'date_from': request.url.queryParameters['from'],
                  'date_to': request.url.queryParameters['to'],
                  'totals': {'income': 0, 'cash': 0, 'card': 0},
                  'weeks': [],
                }),
                200,
              );
            }));
  });
}
