import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:universal_html/html.dart' as html;

import 'package:salonapp/config/app_config.dart';
import 'package:salonapp/constants.dart';
import 'package:salonapp/ui/common/app_drawer.dart';

// Full expense-recording screen ("Record Expenses"), wired to the test backend
// expense API (GET/POST/PUT/DELETE /api/expenses, /api/expenses/recurring,
// /api/expenses/categories). Admin token from SharedPreferences key 'token'.
// UI in English, currency £. No "nguoi chi" field anywhere.
// Income was removed from this screen on 2026-12-07 (owner's instruction):
// the backend /api/expenses/income endpoints and tblincome still exist,
// only the UI is gone.

const List<String> expenseCategories = [
  'Supplies',
  'Rent',
  'Utilities',
  'Staff wages',
  'Advertising',
  'Other',
];

const String sessionExpiredMessage =
    'Your login session has expired, please log in again.';

class ApiException implements Exception {
  final int statusCode;
  final String message;
  ApiException(this.statusCode, this.message);
  @override
  String toString() => message;
}

String _fmtMoney(num value) => '£${value.toStringAsFixed(2)}';

String _monthKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}';

String _dateKey(DateTime d) =>
    '${_monthKey(d)}-${d.day.toString().padLeft(2, '0')}';

String _displayDate(String iso) {
  // 'YYYY-MM-DD' -> 'dd/MM/yyyy'
  final parts = iso.split('-');
  if (parts.length != 3) return iso;
  return '${parts[2]}/${parts[1]}/${parts[0]}';
}

String _weekdayName(DateTime d) {
  const names = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  return names[d.weekday - 1];
}

String _monthName(DateTime d) {
  const names = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return names[d.month - 1];
}

String _csvEscape(String value) {
  if (value.contains(',') || value.contains('"') || value.contains('\n')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}

class ExpensesApi {
  static const String _base = '${AppConfig.api_url}/api/expenses';

  Future<Map<String, String>> _headers() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token') ?? '';
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
  }

  dynamic _decode(http.Response response) {
    dynamic body;
    try {
      body = jsonDecode(response.body);
    } catch (_) {
      body = null;
    }
    if (response.statusCode == 401) {
      throw ApiException(401, sessionExpiredMessage);
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }
    String message = 'Error ${response.statusCode}';
    if (body is Map && body['message'] != null) {
      message = body['message'].toString();
    }
    throw ApiException(response.statusCode, message);
  }

  Future<Map<String, dynamic>> getMonth(String month) async {
    final response = await http.get(
      Uri.parse('$_base?month=$month'),
      headers: await _headers(),
    );
    return (_decode(response) as Map).cast<String, dynamic>();
  }

  Future<List<Map<String, dynamic>>> getRecurring() async {
    final data = await _decode(await http.get(
      Uri.parse('$_base/recurring'),
      headers: await _headers(),
    )) as Map;
    final list = (data['recurring'] as List? ?? []);
    return list.map((e) => (e as Map).cast<String, dynamic>()).toList();
  }

  Future<Map<String, dynamic>> getExpense(int pkey) async {
    final data = await _decode(await http.get(
      Uri.parse('$_base/$pkey'),
      headers: await _headers(),
    ));
    if (data is Map) return data.cast<String, dynamic>();
    return {'pkey': pkey};
  }

  Future<void> createExpense(Map<String, dynamic> body) async {
    final response = await http.post(
      Uri.parse(_base),
      headers: await _headers(),
      body: jsonEncode(body),
    );
    _decode(response);
  }

  Future<void> updateExpense(int pkey, Map<String, dynamic> body) async {
    final response = await http.put(
      Uri.parse('$_base/$pkey'),
      headers: await _headers(),
      body: jsonEncode(body),
    );
    _decode(response);
  }

  Future<void> deleteExpense(int pkey) async {
    final response = await http.delete(
      Uri.parse('$_base/$pkey'),
      headers: await _headers(),
    );
    _decode(response);
  }

  Future<void> createRecurring(Map<String, dynamic> body) async {
    final response = await http.post(
      Uri.parse('$_base/recurring'),
      headers: await _headers(),
      body: jsonEncode(body),
    );
    _decode(response);
  }

  Future<void> updateRecurring(int pkey, Map<String, dynamic> body) async {
    final response = await http.put(
      Uri.parse('$_base/recurring/$pkey'),
      headers: await _headers(),
      body: jsonEncode(body),
    );
    _decode(response);
  }

  Future<void> deleteRecurring(int pkey) async {
    final response = await http.delete(
      Uri.parse('$_base/recurring/$pkey'),
      headers: await _headers(),
    );
    _decode(response);
  }

  Future<void> recordRecurring(int pkey, {String? expenseDate}) async {
    final response = await http.post(
      Uri.parse('$_base/recurring/$pkey/record'),
      headers: await _headers(),
      body: jsonEncode({
        if (expenseDate != null) 'expense_date': expenseDate,
      }),
    );
    _decode(response);
  }

  // ---- Expense categories (tblcategory) ----
  // Returns just the names, in id order. Throws ApiException on failure;
  // callers fall back to the built-in defaults.
  Future<List<String>> getCategories() async {
    final rows = await getCategoryRows();
    return rows.map((r) => r['name'].toString()).toList();
  }

  Future<List<Map<String, dynamic>>> getCategoryRows() async {
    final data = await _decode(await http.get(
      Uri.parse('$_base/categories'),
      headers: await _headers(),
    )) as Map;
    final list = (data['categories'] as List? ?? []);
    return list.map((e) => (e as Map).cast<String, dynamic>()).toList();
  }

  Future<Map<String, dynamic>> createCategory(String name) async {
    final data = await _decode(await http.post(
      Uri.parse('$_base/categories'),
      headers: await _headers(),
      body: jsonEncode({'name': name}),
    ));
    if (data is Map) return data.cast<String, dynamic>();
    return {'name': name};
  }

  Future<void> updateCategory(int id, String name) async {
    final response = await http.put(
      Uri.parse('$_base/categories/$id'),
      headers: await _headers(),
      body: jsonEncode({'name': name}),
    );
    _decode(response);
  }

  /// Returns the delete response ({message, usage_count}).
  Future<Map<String, dynamic>> deleteCategory(int id) async {
    final data = await _decode(await http.delete(
      Uri.parse('$_base/categories/$id'),
      headers: await _headers(),
    ));
    if (data is Map) return data.cast<String, dynamic>();
    return {};
  }
}

class ExpensesScreen extends StatefulWidget {
  /// Opening tab: 0 = Expenses, 1 = Recurring.
  final int initialTab;

  /// Shows only the monthly expense report (expense totals, expenses by
  /// category), no list tabs.
  final bool reportOnly;

  const ExpensesScreen(
      {super.key, this.initialTab = 0, this.reportOnly = false});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen>
    with SingleTickerProviderStateMixin {
  final _api = ExpensesApi();
  late final TabController _tabController;
  // Tab shown below the TabBar. Kept in sync with _tabController by the
  // listener in initState (the page has no TabBarView — see build).
  int _currentTab = 0;

  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month, 1);
  bool _loading = true;
  String? _error;

  List<Map<String, dynamic>> _expenses = [];
  List<Map<String, dynamic>> _recurring = [];
  // Expense categories from the API (tblcategory). Falls back to the
  // built-in defaults when the categories request fails.
  List<String> _expenseCategories = expenseCategories;
  num _totalExpenseMonth = 0;
  num _totalExpenseYear = 0;
  List<Map<String, dynamic>> _byCategory = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
        length: 2, vsync: this, initialIndex: widget.initialTab.clamp(0, 1));
    _currentTab = _tabController.index;
    _tabController.addListener(() {
      if (_currentTab != _tabController.index) {
        setState(() => _currentTab = _tabController.index);
      }
    });
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  num _asNum(dynamic value) {
    if (value is num) return value;
    return num.tryParse(value?.toString() ?? '') ?? 0;
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final month = _monthKey(_month);
      final results = await Future.wait([
        _api.getMonth(month),
        _api.getRecurring(),
      ]);
      final expenseData = results[0] as Map<String, dynamic>;
      final recurring = results[1] as List<Map<String, dynamic>>;
      // Categories load separately: a failure here must not blank the
      // whole screen — the built-in defaults stay in that case.
      List<String> expenseCats = _expenseCategories;
      try {
        final cats = await _api.getCategories();
        if (cats.isNotEmpty) expenseCats = cats;
      } catch (_) {
        // Keep the previous/default list.
      }
      if (!mounted) return;
      setState(() {
        _expenseCategories = expenseCats;
        _expenses = ((expenseData['expenses'] as List? ?? [])
            .map((e) => (e as Map).cast<String, dynamic>())).toList();
        _totalExpenseMonth = _asNum(expenseData['total_month']);
        _totalExpenseYear = _asNum(expenseData['total_year']);
        _byCategory = ((expenseData['by_category'] as List? ?? [])
            .map((e) => (e as Map).cast<String, dynamic>())).toList();
        _recurring = recurring;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load data: $e';
      });
    }
  }

  void _changeMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta, 1);
    });
    _loadAll();
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : null,
      ),
    );
  }

  Future<bool> _confirmDelete(String title, String content) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _deleteExpense(Map<String, dynamic> item) async {
    final ok = await _confirmDelete(
      'Delete expense',
      'Delete "${item['name']}" (${_fmtMoney(_asNum(item['amount']))})?',
    );
    if (!ok) return;
    try {
      await _api.deleteExpense(item['pkey'] as int);
      _showSnack('Expense deleted.');
      await _loadAll();
    } on ApiException catch (e) {
      _showSnack(e.message, isError: true);
    } catch (e) {
      _showSnack('Delete failed: $e', isError: true);
    }
  }

  Future<void> _deleteRecurring(Map<String, dynamic> item) async {
    final ok = await _confirmDelete(
      'Delete recurring expense',
      'Delete "${item['name']}" (${_fmtMoney(_asNum(item['amount']))}/month)?',
    );
    if (!ok) return;
    try {
      await _api.deleteRecurring(item['pkey'] as int);
      _showSnack('Recurring expense deleted.');
      await _loadAll();
    } on ApiException catch (e) {
      _showSnack(e.message, isError: true);
    } catch (e) {
      _showSnack('Delete failed: $e', isError: true);
    }
  }

  Future<void> _recordRecurring(Map<String, dynamic> item) async {
    try {
      await _api.recordRecurring(
        item['pkey'] as int,
        expenseDate: _dateKey(DateTime.now()),
      );
      _showSnack('Recorded "${item['name']}" in this month\'s expenses.');
      await _loadAll();
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        _showSnack('This has already been recorded this month.', isError: true);
      } else {
        _showSnack(e.message, isError: true);
      }
    } catch (e) {
      _showSnack('Record failed: $e', isError: true);
    }
  }

  Future<void> _toggleRecurringActive(
      Map<String, dynamic> item, bool active) async {
    try {
      await _api.updateRecurring(item['pkey'] as int, {
        'name': item['name'],
        'amount': _asNum(item['amount']),
        'category': item['category'],
        'day_of_month': item['day_of_month'],
        'note': item['note'],
        'active': active ? 1 : 0,
      });
      await _loadAll();
    } on ApiException catch (e) {
      _showSnack(e.message, isError: true);
    } catch (e) {
      _showSnack('Update failed: $e', isError: true);
    }
  }

  Future<void> _openExpenseDialog({Map<String, dynamic>? existing}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _ExpenseFormDialog(
        api: _api,
        existing: existing,
        defaultDate: DateTime.now(),
        categories: _expenseCategories,
      ),
    );
    if (saved == true) {
      _showSnack(
          existing == null ? 'Expense added.' : 'Expense updated.');
      await _loadAll();
    }
  }

  Future<void> _openRecurringDialog({Map<String, dynamic>? existing}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _RecurringFormDialog(
        api: _api,
        existing: existing,
        categories: _expenseCategories,
      ),
    );
    if (saved == true) {
      _showSnack(existing == null
          ? 'Recurring expense added.'
          : 'Recurring expense updated.');
      await _loadAll();
    }
  }

  void _exportCsv() {
    final month = _monthKey(_month);
    final buffer = StringBuffer();
    buffer.writeln('Type,Date,Name,Category,Amount (£),Note');
    for (final e in _expenses) {
      buffer.writeln([
        'Expense',
        _csvEscape(e['expense_date']?.toString() ?? ''),
        _csvEscape(e['name']?.toString() ?? ''),
        _csvEscape(e['category']?.toString() ?? ''),
        _asNum(e['amount']).toStringAsFixed(2),
        _csvEscape(e['note']?.toString() ?? ''),
      ].join(','));
    }
    buffer.writeln('');
    buffer.writeln('Total expenses (month),${_totalExpenseMonth.toStringAsFixed(2)}');
    buffer.writeln('Total expenses (year),${_totalExpenseYear.toStringAsFixed(2)}');
    final blob = html.Blob([buffer.toString()], 'text/csv;charset=utf-8');
    final url = html.Url.createObjectUrlFromBlob(blob);
    final anchor = html.AnchorElement(href: url)
      ..download = 'expenses-$month.csv'
      ..click();
    anchor.remove();
    html.Url.revokeObjectUrl(url);
    _showSnack('Downloaded expenses-$month.csv.');
  }

  void _exportPdf() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Monthly report — ${_monthName(_month)} ${_month.year}'),
        content: SizedBox(
          width: 600,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Total expenses (month): ${_fmtMoney(_totalExpenseMonth)}'),
                Text(
                    'Total expenses (${_month.year}): ${_fmtMoney(_totalExpenseYear)}'),
                const SizedBox(height: 12),
                const Text('Expenses by category',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                ..._byCategory.map((c) =>
                    Text('${c['category']}: ${_fmtMoney(_asNum(c['total']))}')),
                const SizedBox(height: 12),
                const Text('Expenses',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                if (_expenses.isEmpty) const Text('No expenses.'),
                ..._expenses.map((e) => Text(
                    '${_displayDate(e['expense_date']?.toString() ?? '')} — ${e['name']} (${e['category']}): ${_fmtMoney(_asNum(e['amount']))}')),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              html.window.print();
            },
            icon: const Icon(Icons.print),
            label: const Text('Print / Save PDF'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const color = Color(COLOR_PRIMARY);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.reportOnly ? 'Expense report' : 'Expenses'),
        backgroundColor: color,
      ),
      drawer: const AppDrawer(section: 'expenses'),
      floatingActionButton: widget.reportOnly || _loading || _error != null
          ? null
          : FloatingActionButton(
              backgroundColor: color,
              onPressed: () {
                if (_tabController.index == 1) {
                  _openRecurringDialog();
                } else {
                  _openExpenseDialog();
                }
              },
              child: const Icon(Icons.add, color: Colors.white),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.red)),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _loadAll,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : widget.reportOnly
                  ? SingleChildScrollView(
                      child: Column(
                        children: [
                          _buildReportSection(),
                          _buildBackButton(),
                        ],
                      ),
                    )
                  : SingleChildScrollView(
                      child: Column(
                        children: [
                          _buildReportSection(),
                          const SizedBox(height: 8),
                          TabBar(
                            controller: _tabController,
                            labelColor: color,
                            tabs: const [
                              Tab(text: 'Expenses'),
                              Tab(text: 'Recurring'),
                            ],
                          ),
                          _buildCurrentTab(),
                          _buildBackButton(),
                        ],
                      ),
                    ),
    );
  }

  /// Monthly report: month picker, expense totals, expenses by category,
  /// Excel/PDF export. Shared by the Expenses screen and the report view.
  Widget _buildReportSection() {
    return Column(
      children: [
        // Month navigator
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left),
                onPressed: () => _changeMonth(-1),
              ),
              Text(
                '${_monthName(_month)} ${_month.year}',
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right),
                onPressed: () => _changeMonth(1),
              ),
            ],
          ),
        ),
        // Summary cards
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12.0),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _summaryCard('Total expenses (month)',
                  _fmtMoney(_totalExpenseMonth), Colors.red),
              _summaryCard('Total expenses (${_month.year})',
                  _fmtMoney(_totalExpenseYear), Colors.black87),
            ],
          ),
        ),
        // Category totals
        Padding(
          padding: const EdgeInsets.all(12.0),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Expenses by category',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 6),
                  if (_byCategory.isEmpty)
                    const Text('No expenses this month.'),
                  ..._byCategory.map((c) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(c['category']?.toString() ?? ''),
                            Text(_fmtMoney(_asNum(c['total'])),
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                          ],
                        ),
                      )),
                ],
              ),
            ),
          ),
        ),
        // Export buttons
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12.0),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _exportCsv,
                  icon: const Icon(Icons.file_download),
                  label: const Text('Export Excel (CSV)'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _exportPdf,
                  icon: const Icon(Icons.picture_as_pdf),
                  label: const Text('Export PDF'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBackButton() {
    return Padding(
      padding: const EdgeInsets.all(12.0),
      child: OutlinedButton(
        onPressed: () {
          Navigator.pushReplacementNamed(context, '/dashboard');
        },
        child: const Text('Back to Dashboard'),
      ),
    );
  }

  Widget _summaryCard(String label, String value, Color valueColor) {
    return Card(
      child: Container(
        width: 150,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Colors.grey)),
            const SizedBox(height: 4),
            Text(value,
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: valueColor)),
          ],
        ),
      ),
    );
  }

  /// The tab content shown below the TabBar. The whole page is one
  /// SingleChildScrollView (see build), so the tab lists render fully and
  /// must not scroll on their own — the page scrolls as one unit. This is
  /// the fix for phones: before, only the small list strip under the tall,
  /// fixed report section could scroll, so dragging on most of the screen
  /// did nothing.
  Widget _buildCurrentTab() {
    if (_currentTab == 1) return _buildRecurringTab();
    return _buildExpensesTab();
  }

  Widget _buildExpensesTab() {
    if (_expenses.isEmpty) {
      return const Center(
          child: Text('No expenses this month.'));
    }
    final sorted = List<Map<String, dynamic>>.from(_expenses)
      ..sort((a, b) => (b['expense_date']?.toString() ?? '')
          .compareTo(a['expense_date']?.toString() ?? ''));
    final Map<String, List<Map<String, dynamic>>> byDay = {};
    for (final e in sorted) {
      final day = (e['expense_date']?.toString() ?? '').substring(0, 10);
      byDay.putIfAbsent(day, () => []).add(e);
    }
    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: days.length,
      itemBuilder: (context, index) {
        final day = days[index];
        final items = byDay[day]!;
        final date = DateTime.tryParse(day);
        final dayTotal =
            items.fold<num>(0, (sum, e) => sum + _asNum(e['amount']));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              color: Colors.grey.shade200,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    date == null
                        ? _displayDate(day)
                        : '${_weekdayName(date)}, ${_displayDate(day)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(_fmtMoney(dayTotal),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            ...items.map((e) => ListTile(
                  leading: e['has_receipt'] == 1
                      ? const Icon(Icons.receipt, color: Colors.grey)
                      : const Icon(Icons.money_off, color: Colors.grey),
                  title: Text(e['name']?.toString() ?? ''),
                  subtitle: Text(
                      '${e['category'] ?? ''}${(e['note']?.toString().isNotEmpty ?? false) ? ' — ${e['note']}' : ''}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_fmtMoney(_asNum(e['amount'])),
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      IconButton(
                        icon:
                            const Icon(Icons.delete_outline, color: Colors.red),
                        onPressed: () => _deleteExpense(e),
                      ),
                    ],
                  ),
                  onTap: () => _openExpenseDialog(existing: e),
                )),
          ],
        );
      },
    );
  }

  Widget _buildRecurringTab() {
    if (_recurring.isEmpty) {
      return const Center(child: Text('No recurring expenses.'));
    }
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _recurring.length,
      itemBuilder: (context, index) {
        final r = _recurring[index];
        final active = r['active'] == 1 || r['active'] == true;
        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Column(
            children: [
              ListTile(
                title: Text(r['name']?.toString() ?? ''),
                subtitle: Text(
                    'Day ${r['day_of_month']} of every month • ${r['category'] ?? ''}'
                    '${(r['note']?.toString().isNotEmpty ?? false) ? ' • ${r['note']}' : ''}'
                    '${r['last_recorded'] != null ? '\nLast recorded: ${_displayDate(r['last_recorded'].toString().substring(0, 10))}' : ''}'),
                isThreeLine: r['last_recorded'] != null,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_fmtMoney(_asNum(r['amount'])),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    Switch(
                      value: active,
                      onChanged: (value) => _toggleRecurringActive(r, value),
                    ),
                  ],
                ),
                onTap: () => _openRecurringDialog(existing: r),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Row(
                  children: [
                    ElevatedButton.icon(
                      onPressed: active ? () => _recordRecurring(r) : null,
                      icon: const Icon(Icons.check),
                      label: const Text('Record now'),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () => _deleteRecurring(r),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Delete'),
                      style:
                          OutlinedButton.styleFrom(foregroundColor: Colors.red),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Add / edit expense dialog (with receipt attach)
// ---------------------------------------------------------------------------

class _ExpenseFormDialog extends StatefulWidget {
  final ExpensesApi api;
  final Map<String, dynamic>? existing;
  final DateTime defaultDate;

  /// Expense categories from the API (tblcategory).
  final List<String> categories;

  const _ExpenseFormDialog({
    required this.api,
    this.existing,
    required this.defaultDate,
    required this.categories,
  });

  @override
  State<_ExpenseFormDialog> createState() => _ExpenseFormDialogState();
}

class _ExpenseFormDialogState extends State<_ExpenseFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  late List<String> _categories;
  late String _category;
  late DateTime _date;
  bool _saving = false;
  String? _error;

  // Receipt state: 'keep' | 'clear' | 'replace'
  String _receiptAction = 'keep';
  String? _receiptDataUrl;
  bool _loadingReceipt = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?['name']?.toString() ?? '');
    final amount = e?['amount'];
    _amountController = TextEditingController(
        text: amount == null ? '' : (amount as num).toString());
    _noteController = TextEditingController(text: e?['note']?.toString() ?? '');
    _categories = List.of(widget.categories);
    _category = e?['category']?.toString() ?? _categories.first;
    if (!_categories.contains(_category)) {
      _category = _categories.last;
    }
    final dateStr = e?['expense_date']?.toString();
    _date = dateStr != null && dateStr.length >= 10
        ? DateTime.tryParse(dateStr.substring(0, 10)) ?? widget.defaultDate
        : widget.defaultDate;
    if (widget.existing != null) {
      _loadExistingReceipt();
    }
  }

  Future<void> _loadExistingReceipt() async {
    setState(() => _loadingReceipt = true);
    try {
      final full = await widget.api.getExpense(widget.existing!['pkey'] as int);
      if (!mounted) return;
      final receipt = full['receipt']?.toString();
      setState(() {
        _receiptDataUrl =
            (receipt != null && receipt.isNotEmpty) ? receipt : null;
        _loadingReceipt = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingReceipt = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _attachReceipt() {
    final input = html.FileUploadInputElement()
      ..accept = 'image/jpeg,image/png,image/webp';
    input.click();
    input.onChange.listen((_) {
      final file = input.files?.first;
      if (file == null) return;
      if (file.size > 5 * 1024 * 1024) {
        setState(
            () => _error = 'Receipt photo is over 5MB, please choose a smaller image.');
        return;
      }
      final reader = html.FileReader();
      reader.readAsDataUrl(file);
      reader.onLoadEnd.listen((_) {
        setState(() {
          _receiptDataUrl = reader.result as String?;
          _receiptAction = 'replace';
          _error = null;
        });
      });
    });
  }

  void _showReceiptViewer() {
    final dataUrl = _receiptDataUrl;
    if (dataUrl == null) return;
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(8),
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4.0,
                child: Image.network(
                  dataUrl,
                  errorBuilder: (context, error, stackTrace) =>
                      const Text('Could not load the receipt.',
                          style: TextStyle(color: Colors.white)),
                ),
              ),
            ),
            Positioned(
              right: 8,
              top: 8,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 32),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Open the category manager, then refresh this dialog's list so a
  /// category added there is immediately available in the dropdown.
  Future<void> _openCategoryManager() async {
    await Navigator.of(context).pushNamed('/expenses/categories');
    if (!mounted) return;
    try {
      final cats = await widget.api.getCategories();
      if (!mounted || cats.isEmpty) return;
      setState(() {
        _categories = cats;
        if (!_categories.contains(_category)) {
          _category = _categories.last;
        }
      });
    } catch (_) {
      // Keep the current list.
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Amount must be greater than 0.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final body = <String, dynamic>{
      'name': _nameController.text.trim(),
      'amount': amount,
      'expense_date': _dateKey(_date),
      'category': _category,
      'note': _noteController.text.trim(),
    };
    if (widget.existing == null) {
      if (_receiptDataUrl != null) body['receipt'] = _receiptDataUrl;
    } else {
      // receipt key absent = keep, null = clear, string = replace
      if (_receiptAction == 'clear') {
        body['receipt'] = null;
      } else if (_receiptAction == 'replace' && _receiptDataUrl != null) {
        body['receipt'] = _receiptDataUrl;
      }
    }
    try {
      if (widget.existing == null) {
        await widget.api.createExpense(body);
      } else {
        await widget.api.updateExpense(widget.existing!['pkey'] as int, body);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Save failed: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return AlertDialog(
      title: Text(isEdit ? 'Edit expense' : 'Add expense'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _nameController,
                  decoration:
                      const InputDecoration(labelText: 'Expense name *'),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Enter an expense name'
                      : null,
                ),
                TextFormField(
                  controller: _amountController,
                  decoration: const InputDecoration(labelText: 'Amount (£) *'),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  validator: (v) {
                    final n = double.tryParse(v?.trim() ?? '');
                    if (n == null || n <= 0) return 'Enter a valid amount';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text('Date: ${_displayDate(_dateKey(_date))}'),
                    ),
                    TextButton.icon(
                      onPressed: _pickDate,
                      icon: const Icon(Icons.calendar_today),
                      label: const Text('Pick a date'),
                    ),
                  ],
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _category,
                        decoration:
                            const InputDecoration(labelText: 'Category'),
                        items: _categories
                            .map((c) =>
                                DropdownMenuItem(value: c, child: Text(c)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _category = v);
                        },
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.settings_outlined),
                      tooltip: 'Manage categories',
                      onPressed: _openCategoryManager,
                    ),
                  ],
                ),
                TextFormField(
                  controller: _noteController,
                  decoration: const InputDecoration(labelText: 'Note'),
                  maxLines: 2,
                ),
                const SizedBox(height: 12),
                const Text('Receipt (JPG/PNG/WebP, max 5MB)',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                if (_loadingReceipt)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: LinearProgressIndicator(),
                  ),
                if (_receiptDataUrl != null)
                  Stack(
                    children: [
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: _showReceiptViewer,
                          child: Stack(
                            children: [
                              Image.network(
                                _receiptDataUrl!,
                                height: 120,
                                fit: BoxFit.contain,
                                errorBuilder: (context, error, stackTrace) =>
                                    const Text('Could not preview the receipt.'),
                              ),
                              const Positioned(
                                right: 4,
                                bottom: 4,
                                child: Icon(Icons.zoom_in,
                                    color: Colors.grey, size: 20),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        right: 0,
                        top: 0,
                        child: IconButton(
                          icon: const Icon(Icons.close, color: Colors.red),
                          onPressed: () {
                            setState(() {
                              _receiptDataUrl = null;
                              _receiptAction = 'clear';
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                if (_receiptDataUrl != null)
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text('Tap the photo to view it larger',
                        style: TextStyle(fontSize: 12, color: Colors.grey)),
                  ),
                OutlinedButton.icon(
                  onPressed: _attachReceipt,
                  icon: const Icon(Icons.attach_file),
                  label: Text(_receiptDataUrl == null
                      ? 'Attach receipt photo'
                      : 'Change receipt photo'),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_error!,
                        style: const TextStyle(color: Colors.red)),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Save'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Add / edit recurring expense dialog
// ---------------------------------------------------------------------------

class _RecurringFormDialog extends StatefulWidget {
  final ExpensesApi api;
  final Map<String, dynamic>? existing;

  /// Expense categories from the API (tblcategory).
  final List<String> categories;

  const _RecurringFormDialog(
      {required this.api, this.existing, required this.categories});

  @override
  State<_RecurringFormDialog> createState() => _RecurringFormDialogState();
}

class _RecurringFormDialogState extends State<_RecurringFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late final TextEditingController _dayController;
  late final TextEditingController _noteController;
  late List<String> _categories;
  late String _category;
  late bool _active;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?['name']?.toString() ?? '');
    final amount = e?['amount'];
    _amountController = TextEditingController(
        text: amount == null ? '' : (amount as num).toString());
    _dayController =
        TextEditingController(text: e?['day_of_month']?.toString() ?? '1');
    _noteController = TextEditingController(text: e?['note']?.toString() ?? '');
    _categories = List.of(widget.categories);
    _category = e?['category']?.toString() ?? _categories.first;
    if (!_categories.contains(_category)) {
      _category = _categories.last;
    }
    _active = e == null ? true : (e['active'] == 1 || e['active'] == true);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _dayController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  /// Open the category manager, then refresh this dialog's list so a
  /// category added there is immediately available in the dropdown.
  Future<void> _openCategoryManager() async {
    await Navigator.of(context).pushNamed('/expenses/categories');
    if (!mounted) return;
    try {
      final cats = await widget.api.getCategories();
      if (!mounted || cats.isEmpty) return;
      setState(() {
        _categories = cats;
        if (!_categories.contains(_category)) {
          _category = _categories.last;
        }
      });
    } catch (_) {
      // Keep the current list.
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final amount = double.tryParse(_amountController.text.trim());
    final day = int.tryParse(_dayController.text.trim());
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Amount must be greater than 0.');
      return;
    }
    if (day == null || day < 1 || day > 31) {
      setState(() => _error = 'Day of month must be from 1 to 31.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final body = <String, dynamic>{
      'name': _nameController.text.trim(),
      'amount': amount,
      'category': _category,
      'day_of_month': day,
      'note': _noteController.text.trim(),
      'active': _active ? 1 : 0,
    };
    try {
      if (widget.existing == null) {
        await widget.api.createRecurring(body);
      } else {
        await widget.api.updateRecurring(widget.existing!['pkey'] as int, body);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Save failed: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return AlertDialog(
      title: Text(isEdit ? 'Edit recurring expense' : 'Add recurring expense'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _nameController,
                  decoration:
                      const InputDecoration(labelText: 'Expense name *'),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Enter an expense name'
                      : null,
                ),
                TextFormField(
                  controller: _amountController,
                  decoration: const InputDecoration(labelText: 'Amount (£) *'),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  validator: (v) {
                    final n = double.tryParse(v?.trim() ?? '');
                    if (n == null || n <= 0) return 'Enter a valid amount';
                    return null;
                  },
                ),
                TextFormField(
                  controller: _dayController,
                  decoration: const InputDecoration(
                      labelText: 'Day of month to record (1–31) *'),
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    final n = int.tryParse(v?.trim() ?? '');
                    if (n == null || n < 1 || n > 31) {
                      return 'Enter a day from 1 to 31';
                    }
                    return null;
                  },
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _category,
                        decoration:
                            const InputDecoration(labelText: 'Category'),
                        items: _categories
                            .map((c) =>
                                DropdownMenuItem(value: c, child: Text(c)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _category = v);
                        },
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.settings_outlined),
                      tooltip: 'Manage categories',
                      onPressed: _openCategoryManager,
                    ),
                  ],
                ),
                TextFormField(
                  controller: _noteController,
                  decoration: const InputDecoration(labelText: 'Note'),
                  maxLines: 2,
                ),
                SwitchListTile(
                  title: const Text('Active'),
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_error!,
                        style: const TextStyle(color: Colors.red)),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Save'),
        ),
      ],
    );
  }
}
