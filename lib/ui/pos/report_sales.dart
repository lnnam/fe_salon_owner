import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:salonapp/api/api_manager.dart';
import 'package:salonapp/services/pos_pdf_export.dart';
import 'package:salonapp/services/pos_report_service_names.dart';
import 'package:salonapp/services/pos_sales_report_pdf.dart';
import 'package:salonapp/services/pos_sales_report_range.dart';
import 'package:salonapp/ui/common/app_drawer.dart';

class SalesReportScreen extends StatefulWidget {
  const SalesReportScreen({super.key});

  @override
  State<SalesReportScreen> createState() => _SalesReportScreenState();
}

class _SalesReportScreenState extends State<SalesReportScreen> {
  late DateTime _fromDate;
  late DateTime _toDate;
  bool _isLoading = false;
  bool _isExporting = false;
  String? _error;
  Map<String, dynamic>? _report;
  Map<String, Map<String, String>> _serviceNames = {};

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _toDate = DateTime(now.year, now.month, now.day);
    _fromDate = _toDate;
  }

  String _formatDate(DateTime date) {
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  double _dayTotal(Map day) {
    final value = day['total'];
    final total = value is num ? value.toDouble() : double.tryParse('$value');
    if (total == null || !total.isFinite) {
      throw const FormatException('Invalid daily total in sales report');
    }
    return total;
  }

  String _formatDayLabel(dynamic value) {
    final date =
        DateTime.tryParse(value?.toString().replaceAll(' ', 'T') ?? '');
    if (date == null) return value?.toString() ?? '';

    const weekdays = <String>[
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return '${weekdays[date.weekday - 1]} '
        '${date.day.toString().padLeft(2, '0')} '
        '${date.month.toString().padLeft(2, '0')} '
        '${date.year.toString().padLeft(4, '0')}';
  }

  Future<void> _loadReport() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final response = await loadPosSalesReportRange(
        from: _fromDate,
        to: _toDate,
        loadReport: apiManager.pos.getPosReportDaily,
      );
      final data = orderPosSalesReport(response);
      for (final week
          in (data['weeks'] as List<dynamic>? ?? []).whereType<Map>()) {
        for (final day
            in (week['days'] as List<dynamic>? ?? []).whereType<Map>()) {
          _dayTotal(day);
        }
      }
      final serviceNames = await loadPosReportServiceNames(
        data,
        apiManager.pos.getPosReceipts,
      );
      if (!mounted) return;
      setState(() {
        _report = data;
        _serviceNames = serviceNames;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _pickFromDate() async {
    final earliest = DateTime(_toDate.year, _toDate.month, _toDate.day - 364);
    final picked = await showDatePicker(
      context: context,
      initialDate: _fromDate,
      firstDate: earliest.isBefore(DateTime(2020)) ? DateTime(2020) : earliest,
      lastDate: _toDate,
    );
    if (picked == null || !mounted || DateUtils.isSameDay(picked, _fromDate)) {
      return;
    }
    setState(() {
      _fromDate = picked;
      _clearReport();
    });
  }

  Future<void> _pickToDate() async {
    final latest =
        DateTime(_fromDate.year, _fromDate.month, _fromDate.day + 364);
    final picked = await showDatePicker(
      context: context,
      initialDate: _toDate,
      firstDate: _fromDate,
      lastDate: latest.isAfter(DateTime(2100)) ? DateTime(2100) : latest,
    );
    if (picked == null || !mounted || DateUtils.isSameDay(picked, _toDate)) {
      return;
    }
    setState(() {
      _toDate = picked;
      _clearReport();
    });
  }

  void _clearReport() {
    _report = null;
    _serviceNames = {};
    _error = null;
  }

  List<Map<String, dynamic>> _weeks() {
    final weeks = (_report?['weeks'] as List<dynamic>? ?? const <dynamic>[]);
    return weeks
        .whereType<Map>()
        .map((week) => Map<String, dynamic>.from(week))
        .toList();
  }

  List<Map<String, dynamic>> _weekDays(Map<String, dynamic> week) {
    final days = (week['days'] as List<dynamic>? ?? const <dynamic>[]);
    return days
        .whereType<Map>()
        .map((day) => Map<String, dynamic>.from(day))
        .toList();
  }

  double _weekTotal(Map<String, dynamic> week) {
    final total = week['total'];
    if (total != null) return _toDouble(total);
    return _weekDays(week)
        .fold<double>(0, (sum, day) => sum + _toDouble(day['total']));
  }

  List<dynamic> _receipts(Map<String, dynamic> day) {
    return (day['receipts'] as List<dynamic>? ?? const <dynamic>[]);
  }

  String _receiptServiceName(Map<String, dynamic> day, Map receipt) {
    final date = day['date']?.toString() ?? '';
    final key = receipt['sale_key']?.toString().trim() ?? '';
    return _serviceNames[date]?[key] ?? 'Service name unavailable';
  }

  String _paymentMethod(Map receipt) {
    final value = receipt['payment_method']?.toString().trim() ?? '';
    return value.isEmpty ? 'Unknown' : value;
  }

  String _weekTitle(Map<String, dynamic> week) {
    final weekDays = _weekDays(week);
    final startDate = week['week_start'] ??
        (weekDays.isNotEmpty ? weekDays.first['date'] : '');
    return 'Week of ${_formatDayLabel(startDate)}';
  }

  Map<String, dynamic> _totals() {
    return Map<String, dynamic>.from(
      (_report?['totals'] as Map?) ?? const <String, dynamic>{},
    );
  }

  Future<void> _exportPdf() async {
    if (_report == null) return;
    setState(() => _isExporting = true);
    try {
      final totals = _totals();
      final from = _formatDate(_fromDate);
      final to = _formatDate(_toDate);
      final weeks = _weeks().map((week) {
        return SalesPdfWeek(
          label: _weekTitle(week),
          total: _weekTotal(week),
          days: _weekDays(week).map((day) {
            return SalesPdfDay(
              label: _formatDayLabel(day['date']),
              total: _dayTotal(day),
              sales: _receipts(day).whereType<Map>().map((receipt) {
                return SalesPdfSale(
                  serviceName: _receiptServiceName(day, receipt),
                  paymentMethod: _paymentMethod(receipt),
                  total: _toDouble(receipt['amount']),
                );
              }).toList(),
            );
          }).toList(),
        );
      }).toList();
      final fontData = await rootBundle.load('fonts/Roboto.ttf');
      final bytes = await buildSalesReportPdf(
        dateFrom: from,
        dateTo: to,
        income: _toDouble(totals['income']),
        cash: _toDouble(totals['cash']),
        card: _toDouble(totals['card']),
        weeks: weeks,
        fontData: fontData,
      );
      final filename = 'sales-report-$from-to-$to.pdf';
      await exportPosPdf(bytes, filename);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to export PDF: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canExport =
        !_isLoading && !_isExporting && _error == null && _report != null;
    final exportColor = canExport ? Colors.white : Colors.white38;
    return Scaffold(
      drawer: const AppDrawer(section: 'pos'),
      appBar: AppBar(
        title: const Text('Sales Report'),
        actions: [
          TextButton.icon(
            onPressed: canExport ? _exportPdf : null,
            icon: Icon(Icons.picture_as_pdf, color: exportColor),
            label: Text(
              'Export PDF',
              style: TextStyle(color: exportColor),
            ),
          ),
        ],
      ),
      body: Container(
        color: const Color(0xFFF4F6FA),
        child: Column(
          children: [
            _buildDateFilters(),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.error_outline,
                                    color: Colors.red, size: 42),
                                const SizedBox(height: 10),
                                Text(_error!,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: Colors.red)),
                                ElevatedButton(
                                  onPressed: _loadReport,
                                  child: const Text('Retry'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : _report == null
                          ? const Center(
                              child: Text('Select dates and load the report'),
                            )
                          : _buildContent(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateFilters() {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: _DateTile(
                    label: 'Date From',
                    value: _formatDate(_fromDate),
                    onTap: _isLoading || _isExporting ? null : _pickFromDate,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _DateTile(
                    label: 'Date To',
                    value: _formatDate(_toDate),
                    onTap: _isLoading || _isExporting ? null : _pickToDate,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Expanded(
                  child: Text('Maximum 365 days',
                      style: TextStyle(fontSize: 12, color: Colors.grey)),
                ),
                ElevatedButton.icon(
                  onPressed: _isLoading || _isExporting ? null : _loadReport,
                  icon: const Icon(Icons.search),
                  label: const Text('Load Report'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent() {
    final totals = _totals();
    final weeks = _weeks();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(
                child: _MetricCard(
                  title: 'Total Income',
                  value: '£${_toDouble(totals['income']).toStringAsFixed(2)}',
                  color: const Color(0xFF3E66C5),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricCard(
                  title: 'Cash',
                  value: '£${_toDouble(totals['cash']).toStringAsFixed(2)}',
                  color: const Color(0xFF2E7D32),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricCard(
                  title: 'Card',
                  value: '£${_toDouble(totals['card']).toStringAsFixed(2)}',
                  color: const Color(0xFF1565C0),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: weeks.isEmpty
              ? const Center(
                  child: Text(
                    'No sales in selected date range',
                    style: TextStyle(color: Colors.grey),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  itemCount: weeks.length,
                  itemBuilder: (context, index) {
                    final week = weeks[index];
                    final days = _weekDays(week);

                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _weekTitle(week),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold),
                                ),
                              ),
                              Text(
                                'Week Total: £${_weekTotal(week).toStringAsFixed(2)}',
                                style: const TextStyle(
                                  color: Color(0xFF2E7D32),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          for (final day in days) ...[
                            const Divider(height: 20),
                            Text(
                              _formatDayLabel(day['date']),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            _buildSalesTable(day),
                          ],
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildSalesTable(Map<String, dynamic> day) {
    final receipts = _receipts(day);
    return Table(
      columnWidths: const <int, TableColumnWidth>{
        0: FixedColumnWidth(44),
        1: FlexColumnWidth(2),
        2: FlexColumnWidth(1.3),
        3: FixedColumnWidth(82),
      },
      border: const TableBorder(
        horizontalInside: BorderSide(color: Color(0xFFE8EEF8)),
      ),
      children: [
        const TableRow(
          decoration: BoxDecoration(color: Color(0xFFF4F6FA)),
          children: [
            _SalesCell('No', isHeader: true),
            _SalesCell('Servicename', isHeader: true),
            _SalesCell('Payment Method', isHeader: true),
            _SalesCell('Total', isHeader: true, alignRight: true),
          ],
        ),
        for (var index = 0; index < receipts.length; index++)
          if (receipts[index] is Map)
            TableRow(
              children: [
                _SalesCell('${index + 1}'),
                _SalesCell(
                  _receiptServiceName(day, receipts[index] as Map),
                ),
                _SalesCell(_paymentMethod(receipts[index] as Map)),
                _SalesCell(
                  '£${_toDouble((receipts[index] as Map)['amount']).toStringAsFixed(2)}',
                  alignRight: true,
                ),
              ],
            ),
        TableRow(
          decoration: const BoxDecoration(color: Color(0xFFF4F6FA)),
          children: [
            const _SalesCell(''),
            const _SalesCell('Daily Total', isHeader: true),
            const _SalesCell(''),
            _SalesCell(
              '£${_dayTotal(day).toStringAsFixed(2)}',
              isHeader: true,
              alignRight: true,
            ),
          ],
        ),
      ],
    );
  }
}

class _DateTile extends StatelessWidget {
  const _DateTile({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xFFD8E1F0)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(height: 2),
            Row(
              children: [
                Expanded(
                  child: Text(value,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
                const Icon(Icons.date_range_rounded,
                    size: 18, color: Color(0xFF3E66C5)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.value,
    required this.color,
  });

  final String title;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(fontWeight: FontWeight.bold, color: color),
          ),
        ],
      ),
    );
  }
}

class _SalesCell extends StatelessWidget {
  const _SalesCell(
    this.text, {
    this.isHeader = false,
    this.alignRight = false,
  });

  final String text;
  final bool isHeader;
  final bool alignRight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: Text(
        text,
        textAlign: alignRight ? TextAlign.right : TextAlign.left,
        style: TextStyle(
          fontWeight: isHeader ? FontWeight.bold : FontWeight.normal,
        ),
      ),
    );
  }
}
