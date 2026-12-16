import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class SalesPdfSale {
  const SalesPdfSale({
    required this.serviceName,
    required this.paymentMethod,
    required this.total,
  });

  final String serviceName;
  final String paymentMethod;
  final double total;
}

class SalesPdfDay {
  const SalesPdfDay({
    required this.label,
    required this.total,
    required this.sales,
  });

  final String label;
  final double total;
  final List<SalesPdfSale> sales;
}

class SalesPdfWeek {
  const SalesPdfWeek({
    required this.label,
    required this.total,
    required this.days,
  });

  final String label;
  final double total;
  final List<SalesPdfDay> days;
}

Future<Uint8List> buildSalesReportPdf({
  required String dateFrom,
  required String dateTo,
  required double income,
  required double cash,
  required double card,
  required List<SalesPdfWeek> weeks,
  required ByteData fontData,
}) async {
  final font = pw.Font.ttf(fontData);
  final document = pw.Document();
  final style = pw.TextStyle(font: font, fontSize: 7);
  final headingStyle = pw.TextStyle(font: font, fontSize: 8);

  pw.Widget cell(String text, {bool right = false, pw.TextStyle? textStyle}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 1, vertical: 2),
      child: pw.Text(
        text,
        style: textStyle ?? style,
        textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
      ),
    );
  }

  pw.Widget saleCells(List<String> values) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 3),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(width: 15, child: cell(values[0])),
          pw.Expanded(child: cell(values[1])),
          pw.SizedBox(width: 36, child: cell(values[2])),
          pw.SizedBox(width: 39, child: cell(values[3], right: true)),
        ],
      ),
    );
  }

  pw.Table dayGroup(List<SalesPdfDay> days) {
    final maxSales = days.fold<int>(
      0,
      (maximum, day) => math.max(maximum, day.sales.length),
    );
    return pw.Table(
      defaultColumnWidth: const pw.FlexColumnWidth(),
      border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(color: PdfColors.grey300, width: 0.3),
        verticalInside: pw.BorderSide(color: PdfColors.grey300, width: 0.3),
      ),
      children: [
        pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: [
            for (var i = 0; i < 3; i++)
              cell(i < days.length ? days[i].label : '',
                  textStyle: headingStyle),
          ],
        ),
        pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(color: PdfColors.grey100),
          children: [
            for (var i = 0; i < 3; i++)
              i < days.length
                  ? saleCells(['No', 'Servicename', 'Payment\nMethod', 'Total'])
                  : pw.SizedBox(),
          ],
        ),
        for (var row = 0; row <= maxSales; row++)
          pw.TableRow(
            verticalAlignment: days.any((day) => day.sales.length == row)
                ? pw.TableCellVerticalAlignment.full
                : null,
            children: [
              for (var i = 0; i < 3; i++)
                if (i < days.length && row < days[i].sales.length)
                  saleCells([
                    '${row + 1}',
                    days[i].sales[row].serviceName,
                    days[i].sales[row].paymentMethod,
                    '£${days[i].sales[row].total.toStringAsFixed(2)}',
                  ])
                else if (i < days.length && row == days[i].sales.length)
                  pw.Container(
                    color: PdfColors.grey200,
                    child: saleCells([
                      '',
                      'Daily Total',
                      '',
                      '£${days[i].total.toStringAsFixed(2)}',
                    ]),
                  )
                else
                  pw.SizedBox(),
            ],
          ),
      ],
    );
  }

  document.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(24),
      maxPages: 10000,
      theme: pw.ThemeData.withFont(base: font),
      footer: (context) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: cell('Page ${context.pageNumber} of ${context.pagesCount}'),
      ),
      build: (context) => [
        pw.Text('USA NAILS Sales Report', style: pw.TextStyle(font: font, fontSize: 16)),
        pw.SizedBox(height: 4),
        pw.Text('$dateFrom - $dateTo', style: headingStyle),
        pw.SizedBox(height: 4),
        pw.Text(
          'Total Income: £${income.toStringAsFixed(2)}   '
          'Cash: £${cash.toStringAsFixed(2)}   '
          'Card: £${card.toStringAsFixed(2)}',
          style: headingStyle,
        ),
        pw.SizedBox(height: 12),
        if (weeks.isEmpty) pw.Text('No sales in selected date range'),
        for (final week in weeks) ...[
          pw.Text(week.label, style: headingStyle),
          pw.SizedBox(height: 4),
          for (var start = 0; start < week.days.length; start += 3) ...[
            dayGroup(week.days.skip(start).take(3).toList()),
            pw.SizedBox(height: 8),
          ],
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'Week Total: £${week.total.toStringAsFixed(2)}',
              style: headingStyle,
            ),
          ),
          pw.SizedBox(height: 12),
        ],
      ],
    ),
  );
  return document.save();
}
