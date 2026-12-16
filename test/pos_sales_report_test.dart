import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:salonapp/ui/pos/report_sales.dart';

void main() {
  final report = {
    'totals': {'income': 40, 'cash': 40, 'card': 0},
    'weeks': [
      {
        'week_start': '2026-12-14',
        'total': 40,
        'days': [
          {
            'date': '2026-12-14',
            'total': 40,
            'receipts': [
              {
                'sale_key': '1',
                'datetime': '2026-12-14 11:00:00',
                'label': 'Code 1',
                'payment_method': 'cash',
                'amount': 25
              },
              {
                'sale_key': '2',
                'datetime': '2026-12-14 09:00:00',
                'label': 'Code 2',
                'payment_method': 'card',
                'amount': 15
              },
            ],
          },
        ],
      },
    ],
  };

  Future<void> showAndLoad(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: SalesReportScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Load Report'));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'loads only on request and clears stale results after date changes',
      (tester) async {
    final requests = <Map<String, String>>[];
    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final tomorrow = DateTime(now.year, now.month, now.day + 1);

    String apiDate(DateTime date) => '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';

    Future<void> chooseDate(String label, DateTime date) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Switch to input'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        '${date.month}/${date.day}/${date.year}',
      );
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    bool canExport() =>
        tester
            .widget<TextButton>(find.ancestor(
              of: find.text('Export PDF'),
              matching:
                  find.byWidgetPredicate((widget) => widget is TextButton),
            ))
            .onPressed !=
        null;

    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: SalesReportScreen()));
      await tester.pumpAndSettle();
      expect(requests, isEmpty);
      expect(canExport(), isFalse);
      expect(find.text('Select dates and load the report'), findsOneWidget);

      await chooseDate('Date From', yesterday);
      await chooseDate('Date To', tomorrow);
      expect(requests, isEmpty);

      await tester.tap(find.text('Load Report'));
      await tester.pumpAndSettle();
      expect(requests, hasLength(1));
      expect(requests.single,
          {'from': apiDate(yesterday), 'to': apiDate(tomorrow)});
      expect(find.text('No sales in selected date range'), findsOneWidget);
      expect(canExport(), isTrue);

      await chooseDate('Date From', yesterday);
      expect(requests, hasLength(1));
      expect(canExport(), isTrue);

      await chooseDate('Date From', DateTime(now.year, now.month, now.day));
      expect(requests, hasLength(1));
      expect(canExport(), isFalse);
      expect(find.text('No sales in selected date range'), findsNothing);
      expect(find.text('Select dates and load the report'), findsOneWidget);

      await tester.tap(find.text('Load Report'));
      await tester.pumpAndSettle();
      expect(requests, hasLength(2));
      expect(requests.last, {'from': apiDate(now), 'to': apiDate(tomorrow)});
    },
        () => MockClient((request) async {
              requests
                  .add(Map<String, String>.from(request.url.queryParameters));
              return http.Response(
                  jsonEncode({
                    'totals': {'income': 0, 'cash': 0, 'card': 0},
                    'weeks': [],
                  }),
                  200);
            }));
  });

  testWidgets('disables load and date filters until the request finishes',
      (tester) async {
    final response = Completer<http.Response>();
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: SalesReportScreen()));
      await tester.tap(find.text('Load Report'));
      await tester.pump();

      final loadButton = find.ancestor(
        of: find.text('Load Report'),
        matching: find.byWidgetPredicate((widget) => widget is ElevatedButton),
      );
      expect(tester.widget<ElevatedButton>(loadButton).onPressed, isNull);
      for (final label in ['Date From', 'Date To']) {
        final tile =
            find.ancestor(of: find.text(label), matching: find.byType(InkWell));
        expect(tester.widget<InkWell>(tile.first).onTap, isNull);
      }

      response.complete(http.Response(
          jsonEncode({
            'totals': {'income': 0, 'cash': 0, 'card': 0},
            'weeks': [],
          }),
          200));
      await tester.pumpAndSettle();
      expect(tester.widget<ElevatedButton>(loadButton).onPressed, isNotNull);
    }, () => MockClient((request) => response.future));
  });

  testWidgets('shows service names and payment methods from all receipt pages',
      (tester) async {
    final pages = <String>[];
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await http.runWithClient(() async {
      await showAndLoad(tester);

      expect(pages, ['1', '2']);
      expect(find.text('Manicure, Nail art'), findsOneWidget);
      expect(find.text('Pedicure'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Pedicure')).dy,
          lessThan(tester.getTopLeft(find.text('Manicure, Nail art')).dy));
      expect(find.text('Code 1'), findsNothing);
      expect(find.text('Payment Method'), findsOneWidget);
      expect(find.text('cash'), findsOneWidget);
      expect(find.text('card'), findsOneWidget);
      final salesTable = find.ancestor(
        of: find.text('Daily Total'),
        matching: find.byType(Table),
      );
      expect(find.descendant(of: salesTable, matching: find.text('£40.00')),
          findsOneWidget);
    },
        () => MockClient((request) async {
              if (request.url.path.endsWith('/report/daily')) {
                return http.Response(jsonEncode(report), 200);
              }
              expect(request.url.path, endsWith('/receipt'));
              expect(request.url.queryParameters['date'], '2026-12-14');
              expect(request.url.queryParameters['limit'], '100');
              final page = request.url.queryParameters['page']!;
              pages.add(page);
              return http.Response(
                jsonEncode({
                  'pagination': {'total_pages': 2},
                  'receipts': page == '1'
                      ? [
                          {
                            'pkey': '1',
                            'services': [
                              {'name': 'Manicure'},
                              {'name': 'Nail art'},
                            ],
                          }
                        ]
                      : [
                          {
                            'pkey': '2',
                            'services': [
                              {'name': 'Pedicure'},
                            ],
                          }
                        ],
                }),
                200,
              );
            }));
  });

  testWidgets('reports a receipt loading failure instead of displaying codes',
      (tester) async {
    await http.runWithClient(() async {
      await showAndLoad(tester);

      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Code 1'), findsNothing);
    },
        () => MockClient((request) async {
              if (request.url.path.endsWith('/report/daily')) {
                return http.Response(jsonEncode(report), 200);
              }
              return http.Response('Receipt service unavailable', 500);
            }));
  });

  testWidgets('marks missing receipt service names explicitly', (tester) async {
    await http.runWithClient(() async {
      await showAndLoad(tester);
      expect(find.text('Service name unavailable'), findsNWidgets(2));
      expect(find.text('Code 1'), findsNothing);
    },
        () => MockClient((request) async {
              if (request.url.path.endsWith('/report/daily')) {
                return http.Response(jsonEncode(report), 200);
              }
              return http.Response(
                jsonEncode({
                  'pagination': {'total_pages': 1},
                  'receipts': [],
                }),
                200,
              );
            }));
  });

  testWidgets('keeps date filters available after a report error',
      (tester) async {
    var requests = 0;
    await http.runWithClient(() async {
      await showAndLoad(tester);
      expect(find.text('Retry'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(requests, 2);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Date From'), findsOneWidget);
      expect(find.text('Date To'), findsOneWidget);
      expect(find.text('Maximum 365 days'), findsOneWidget);
      await tester.tap(find.text('Date From'));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
    },
        () => MockClient((request) async {
              requests++;
              return http.Response('Error', 500);
            }));
  });

  testWidgets('date pickers allow exactly 365 inclusive days', (tester) async {
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: SalesReportScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Date From'));
      await tester.pumpAndSettle();

      final picker =
          tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));
      final to = picker.lastDate;
      final earliest = DateTime(to.year, to.month, to.day - 364);
      expect(picker.firstDate,
          earliest.isBefore(DateTime(2020)) ? DateTime(2020) : earliest);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Date To'));
      await tester.pumpAndSettle();
      final endPicker =
          tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));
      final from = endPicker.firstDate;
      final latest = DateTime(from.year, from.month, from.day + 364);
      expect(endPicker.lastDate,
          latest.isAfter(DateTime(2100)) ? DateTime(2100) : latest);
    },
        () => MockClient((request) async => http.Response(
            jsonEncode({
              'totals': {'income': 0, 'cash': 0, 'card': 0},
              'weeks': [],
            }),
            200)));
  });

  testWidgets('shows each daily total, including zero sales', (tester) async {
    await http.runWithClient(() async {
      await showAndLoad(tester);
      final tables = find.byType(Table);
      expect(tables, findsNWidgets(2));
      expect(find.text('Daily Total'), findsNWidgets(2));
      expect(find.descendant(of: tables.at(0), matching: find.text('£12.50')),
          findsOneWidget);
      expect(find.descendant(of: tables.at(1), matching: find.text('£0.00')),
          findsOneWidget);
    },
        () => MockClient((request) async => http.Response(
            jsonEncode({
              'totals': {'income': 12.5, 'cash': 12.5, 'card': 0},
              'weeks': [
                {
                  'week_start': '2026-12-14',
                  'total': 12.5,
                  'days': [
                    {'date': '2026-12-14', 'total': 12.5, 'receipts': []},
                    {'date': '2026-12-15', 'total': 0, 'receipts': []},
                  ],
                },
              ],
            }),
            200)));
  });

  testWidgets('reports an invalid daily total instead of displaying zero',
      (tester) async {
    await http.runWithClient(() async {
      await showAndLoad(tester);
      expect(find.textContaining('Invalid daily total'), findsOneWidget);
      expect(find.text('Daily Total'), findsNothing);
    },
        () => MockClient((request) async => http.Response(
            jsonEncode({
              'totals': {'income': 0, 'cash': 0, 'card': 0},
              'weeks': [
                {
                  'week_start': '2026-12-14',
                  'total': 0,
                  'days': [
                    {'date': '2026-12-14', 'receipts': []},
                  ],
                },
              ],
            }),
            200)));
  });
}
