import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:salonapp/config/app_config.dart';
import 'package:salonapp/constants.dart';
import 'package:salonapp/ui/common/app_drawer.dart';
import 'package:salonapp/ui/expenses.dart' show ApiException;

// Notes screen ("Note"), wired to the test backend notes API
// (GET/POST/PUT/DELETE /api/notes). Admin token from SharedPreferences
// key 'token'. UI in English.
// A note has: title, amount, note text, category, date.
// Category is a combobox of the managed note categories (tblnote_category,
// GET/POST/PUT/DELETE /api/notes/categories) with its own manager screen
// ("Categories", same pattern as the expense Categories manager). A rename
// cascades to existing notes; a delete leaves existing notes with the
// category name as stored text.
// The list can be filtered by category: the dropdown offers "All
// categories" plus the managed note categories. Filtering is client-side;
// week and day totals reflect the filtered list. A note whose category was
// deleted still shows under "All categories".

String _fmtAmount(num value) => value.toStringAsFixed(2);

String _monthKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}';

String _dateKey(DateTime d) =>
    '${_monthKey(d)}-${d.day.toString().padLeft(2, '0')}';

String _weekStartKey(DateTime d) =>
    _dateKey(DateTime(d.year, d.month, d.day - d.weekday + 1));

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

class NotesApi {
  static const String _base = '${AppConfig.api_url}/api/notes';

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
      throw ApiException(
          401, 'Your login session has expired, please log in again.');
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

  Future<List<Map<String, dynamic>>> listNotes() async {
    final data = await _decode(await http.get(
      Uri.parse(_base),
      headers: await _headers(),
    )) as Map;
    final list = (data['notes'] as List? ?? []);
    return list.map((e) => (e as Map).cast<String, dynamic>()).toList();
  }

  Future<void> createNote(Map<String, dynamic> body) async {
    final response = await http.post(
      Uri.parse(_base),
      headers: await _headers(),
      body: jsonEncode(body),
    );
    _decode(response);
  }

  Future<void> updateNote(int pkey, Map<String, dynamic> body) async {
    final response = await http.put(
      Uri.parse('$_base/$pkey'),
      headers: await _headers(),
      body: jsonEncode(body),
    );
    _decode(response);
  }

  Future<void> deleteNote(int pkey) async {
    final response = await http.delete(
      Uri.parse('$_base/$pkey'),
      headers: await _headers(),
    );
    _decode(response);
  }

  // ---- Note categories (tblnote_category) ----
  // Returns just the names, in id order. Throws ApiException on failure.
  Future<List<String>> getNoteCategories() async {
    final rows = await getNoteCategoryRows();
    return rows.map((r) => r['name'].toString()).toList();
  }

  Future<List<Map<String, dynamic>>> getNoteCategoryRows() async {
    final data = await _decode(await http.get(
      Uri.parse('$_base/categories'),
      headers: await _headers(),
    )) as Map;
    final list = (data['categories'] as List? ?? []);
    return list.map((e) => (e as Map).cast<String, dynamic>()).toList();
  }

  Future<Map<String, dynamic>> createNoteCategory(String name) async {
    final data = await _decode(await http.post(
      Uri.parse('$_base/categories'),
      headers: await _headers(),
      body: jsonEncode({'name': name}),
    ));
    if (data is Map) return data.cast<String, dynamic>();
    return {'name': name};
  }

  Future<void> updateNoteCategory(int id, String name) async {
    final response = await http.put(
      Uri.parse('$_base/categories/$id'),
      headers: await _headers(),
      body: jsonEncode({'name': name}),
    );
    _decode(response);
  }

  /// Returns the delete response ({message, usage_count}).
  Future<Map<String, dynamic>> deleteNoteCategory(int id) async {
    final data = await _decode(await http.delete(
      Uri.parse('$_base/categories/$id'),
      headers: await _headers(),
    ));
    if (data is Map) return data.cast<String, dynamic>();
    return {};
  }
}

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final _api = NotesApi();
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _notes = [];
  String? _filterCategory; // null = show all categories

  /// Managed note categories from the API (tblnote_category), in id order.
  List<String> _managedCategories = [];

  /// Notes after applying the category filter (null = all).
  List<Map<String, dynamic>> get _filteredNotes {
    if (_filterCategory == null) return _notes;
    return _notes
        .where(
            (n) => (n['category']?.toString() ?? '').trim() == _filterCategory)
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  num _asNum(dynamic value) {
    if (value is num) return value;
    return num.tryParse(value?.toString() ?? '') ?? 0;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final notes = await _api.listNotes();
      final categories = await _api.getNoteCategories();
      if (!mounted) return;
      setState(() {
        _notes = notes;
        _managedCategories = categories;
        _loading = false;
        // Never get stuck on a filter value that is no longer offered:
        // the category may have been deleted (notes keep the stored text
        // and still show under "All categories") or its last note may
        // have been deleted or edited away.
        if (_filterCategory != null &&
            (!_managedCategories.contains(_filterCategory) ||
                !notes.any((n) =>
                    (n['category']?.toString() ?? '').trim() ==
                    _filterCategory))) {
          _filterCategory = null;
        }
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

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : null,
      ),
    );
  }

  Future<void> _openNoteDialog({Map<String, dynamic>? existing}) async {
    if (_managedCategories.isEmpty) {
      _showSnack('Could not load categories, please try again.', isError: true);
      return;
    }
    // Returns the saved note's category (or null if cancelled), so the
    // list can switch to that category and show the note just saved —
    // otherwise a note saved under a different category than the active
    // filter would be invisible right after saving.
    final savedCategory = await showDialog<String?>(
      context: context,
      builder: (context) => _NoteFormDialog(
        api: _api,
        existing: existing,
        defaultDate: DateTime.now(),
        categories: _managedCategories,
      ),
    );
    if (savedCategory != null) {
      _showSnack(existing == null ? 'Note added.' : 'Note updated.');
      await _load();
      if (mounted) {
        setState(() => _filterCategory = savedCategory);
      }
    }
  }

  Future<void> _deleteNote(Map<String, dynamic> item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete note'),
        content: Text('Delete "${item['title']}"?'),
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
    if (ok != true) return;
    try {
      await _api.deleteNote(item['pkey'] as int);
      _showSnack('Note deleted.');
      await _load();
    } on ApiException catch (e) {
      _showSnack(e.message, isError: true);
    } catch (e) {
      _showSnack('Delete failed: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    const color = Color(COLOR_PRIMARY);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notes'),
        backgroundColor: color,
      ),
      drawer: const AppDrawer(section: 'notes'),
      floatingActionButton: _loading || _error != null
          ? null
          : FloatingActionButton(
              backgroundColor: color,
              onPressed: () => _openNoteDialog(),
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
                          onPressed: _load,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : SingleChildScrollView(
                  child: Column(
                    children: [
                      if (_notes.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(24.0),
                          child: Text('No notes yet.'),
                        ),
                      if (_notes.isNotEmpty) _buildCategoryFilter(),
                      if (_notes.isNotEmpty && _filteredNotes.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(24.0),
                          child: Text('No notes in this category.'),
                        ),
                      _buildNotesList(),
                      Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: OutlinedButton(
                          onPressed: () {
                            Navigator.pushReplacementNamed(
                                context, '/dashboard');
                          },
                          child: const Text('Back to Dashboard'),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }

  /// Category filter dropdown: "All categories" plus the managed note
  /// categories. A note whose category was deleted keeps the stored text
  /// and still shows under "All categories".
  Widget _buildCategoryFilter() {
    final categories = _managedCategories;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          const Icon(Icons.filter_list, color: Colors.grey),
          const SizedBox(width: 8),
          const Text('Category:',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButton<String?>(
              value: _filterCategory,
              isExpanded: true,
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('All categories'),
                ),
                ...categories.map((c) => DropdownMenuItem<String?>(
                      value: c,
                      child: Text(c),
                    )),
              ],
              onChanged: (value) => setState(() => _filterCategory = value),
            ),
          ),
        ],
      ),
    );
  }

  /// Notes grouped by Monday-starting week, then by day. Totals use both
  /// amounts and reflect the active category filter.
  Widget _buildNotesList() {
    final notes = _filteredNotes;
    if (notes.isEmpty) return const SizedBox.shrink();
    final sorted = List<Map<String, dynamic>>.from(notes)
      ..sort((a, b) => (b['note_date']?.toString() ?? '')
          .compareTo(a['note_date']?.toString() ?? ''));
    final Map<String, List<Map<String, dynamic>>> byWeek = {};
    for (final n in sorted) {
      final day = (n['note_date']?.toString() ?? '').substring(0, 10);
      final date = DateTime.tryParse(day);
      final week = date == null ? day : _weekStartKey(date);
      byWeek.putIfAbsent(week, () => []).add(n);
    }
    final weeks = byWeek.keys.toList()..sort((a, b) => b.compareTo(a));
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: weeks.length,
      itemBuilder: (context, index) {
        final week = weeks[index];
        final weekItems = byWeek[week]!;
        final weekStart = DateTime.tryParse(week);
        final weekEnd = weekStart == null
            ? week
            : _dateKey(weekStart.add(const Duration(days: 6)));
        final weekAmount1Total =
            weekItems.fold<num>(0, (sum, n) => sum + _asNum(n['amount']));
        final weekAmount2Total =
            weekItems.fold<num>(0, (sum, n) => sum + _asNum(n['amount2']));
        final Map<String, List<Map<String, dynamic>>> byDay = {};
        for (final n in weekItems) {
          final day = (n['note_date']?.toString() ?? '').substring(0, 10);
          byDay.putIfAbsent(day, () => []).add(n);
        }
        final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              color: Colors.grey.shade300,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Week: ${_displayDate(week)} - ${_displayDate(weekEnd)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'T1: ${_fmtAmount(weekAmount1Total)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'T2: ${_fmtAmount(weekAmount2Total)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
            ...days.map((day) {
              final items = byDay[day]!;
              final date = DateTime.tryParse(day);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    color: Colors.grey.shade200,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Text(
                      date == null
                          ? _displayDate(day)
                          : '${_weekdayName(date)}, ${_displayDate(day)}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  ...items.map((n) {
                    final noteText = n['note']?.toString() ?? '';
                    return ListTile(
                      leading:
                          const Icon(Icons.note_outlined, color: Colors.grey),
                      title: Text(n['title']?.toString() ?? ''),
                      subtitle: Text(
                        '${n['category'] ?? ''}${noteText.isNotEmpty ? ' — $noteText' : ''}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                'A1: ${_fmtAmount(_asNum(n['amount']))}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                              Text(
                                'A2: ${_fmtAmount(_asNum(n['amount2']))}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline,
                                color: Colors.red),
                            onPressed: () => _deleteNote(n),
                          ),
                        ],
                      ),
                      onTap: () => _openNoteDialog(existing: n),
                    );
                  }),
                ],
              );
            }),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Add / edit note dialog — fields exactly as requested: title, amount,
// note, category (combobox of the managed note categories), date.
// ---------------------------------------------------------------------------

class _NoteFormDialog extends StatefulWidget {
  final NotesApi api;
  final Map<String, dynamic>? existing;
  final DateTime defaultDate;

  /// Managed note categories from the API (tblnote_category).
  final List<String> categories;

  const _NoteFormDialog({
    required this.api,
    this.existing,
    required this.defaultDate,
    required this.categories,
  });

  @override
  State<_NoteFormDialog> createState() => _NoteFormDialogState();
}

class _NoteFormDialogState extends State<_NoteFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _amountController;
  late final TextEditingController _amount2Controller;
  late final TextEditingController _noteController;
  late List<String> _categories;
  late String _category;
  late DateTime _date;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final n = widget.existing;
    _titleController =
        TextEditingController(text: n?['title']?.toString() ?? '');
    final amount = n?['amount'];
    _amountController = TextEditingController(
        text: amount == null ? '' : (amount as num).toString());
    _amount2Controller =
        TextEditingController(text: n?['amount2']?.toString() ?? '');
    _noteController = TextEditingController(text: n?['note']?.toString() ?? '');
    _categories = List.of(widget.categories);
    _category = n?['category']?.toString() ?? _categories.first;
    if (!_categories.contains(_category)) {
      // The note's stored category is no longer managed (it was deleted
      // after the note was saved) — fall back to a managed one, same as
      // the expense dialog.
      _category = _categories.last;
    }
    final dateStr = n?['note_date']?.toString();
    _date = dateStr != null && dateStr.length >= 10
        ? DateTime.tryParse(dateStr.substring(0, 10)) ?? widget.defaultDate
        : widget.defaultDate;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _amount2Controller.dispose();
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

  /// Open the note category manager, then refresh this dialog's list so
  /// a category added there is immediately available in the dropdown.
  Future<void> _openNoteCategoryManager() async {
    await Navigator.of(context).pushNamed('/notes/categories');
    if (!mounted) return;
    try {
      final cats = await widget.api.getNoteCategories();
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
    final amount2Text = _amount2Controller.text.trim();
    final amount2 = amount2Text.isEmpty ? 0 : double.tryParse(amount2Text);
    if (amount2 == null || amount2 < 0) {
      setState(() => _error = 'A2 must be 0 or greater.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final body = <String, dynamic>{
      'title': _titleController.text.trim(),
      'amount': amount,
      'amount2': amount2,
      'note': _noteController.text.trim(),
      'category': _category,
      'note_date': _dateKey(_date),
    };
    try {
      if (widget.existing == null) {
        await widget.api.createNote(body);
      } else {
        await widget.api.updateNote(widget.existing!['pkey'] as int, body);
      }
      if (!mounted) return;
      // Return the saved note's category so the list can switch the
      // filter to it and show the note just saved.
      Navigator.of(context).pop(_category);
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
      title: Text(isEdit ? 'Edit note' : 'Add note'),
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
                  controller: _titleController,
                  decoration: const InputDecoration(labelText: 'Title *'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Enter a title' : null,
                ),
                TextFormField(
                  controller: _amountController,
                  decoration: const InputDecoration(labelText: 'A1'),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  validator: (v) {
                    final n = double.tryParse(v?.trim() ?? '');
                    if (n == null || n <= 0) return 'Enter a valid amount';
                    return null;
                  },
                ),
                TextFormField(
                  controller: _amount2Controller,
                  decoration: const InputDecoration(labelText: 'A2'),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  validator: (v) {
                    final value = v?.trim() ?? '';
                    if (value.isEmpty) return null;
                    final n = double.tryParse(value);
                    if (n == null || n < 0) return 'Enter a valid amount';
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
                      onPressed: _openNoteCategoryManager,
                    ),
                  ],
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
                TextFormField(
                  controller: _noteController,
                  decoration: const InputDecoration(labelText: 'Note'),
                  maxLines: 3,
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
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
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
