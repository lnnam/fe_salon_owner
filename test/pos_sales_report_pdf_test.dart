import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salonapp/services/pos_sales_report_pdf.dart';

void main() {
  test('generates an A4 report with long, multi-page weeks', () async {
    final font =
        ByteData.sublistView(await File('fonts/Roboto.ttf').readAsBytes());
    final weeks = [
      SalesPdfWeek(
        label: 'Week of Monday 14 12 2026',
        total: 1234.56,
        days: List.generate(
          4,
          (day) => SalesPdfDay(
            label: '${['Monday', 'Tuesday', 'Wednesday', 'Thursday'][day]} '
                '${14 + day} 12 2026',
            total: [1234.56, 37.02, 0.0, 37.02][day],
            sales: List.generate(
              day == 0
                  ? 100
                  : day == 2
                      ? 0
                      : 3,
              (sale) => SalesPdfSale(
                serviceName: 'Service $day-$sale Vietnamese Nguyễn',
                paymentMethod: sale.isEven ? 'Cash' : 'Card',
                total: 12.34,
              ),
            ),
          ),
        ),
      ),
    ];
    final pdf = await buildSalesReportPdf(
      dateFrom: '2026-12-14',
      dateTo: '2026-12-17',
      income: 1234.56,
      cash: 1000,
      card: 234.56,
      weeks: weeks,
      fontData: font,
    );

    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    final output = Platform.environment['SALES_REPORT_TEST_PDF'];
    if (output != null) await File(output).writeAsBytes(pdf);
  });
}
