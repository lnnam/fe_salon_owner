import 'package:flutter/material.dart';

import 'package:salonapp/constants.dart';
import 'package:salonapp/ui/common/app_drawer.dart';
import 'package:salonapp/ui/expenses.dart';

// Expense category manager ("Categories"). Categories live in tblcategory
// and are served by GET/POST/PUT/DELETE /api/expenses/categories.
// A rename also renames existing expense/recurring rows that use the old
// name; a delete leaves those rows with the name as stored text.
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  final _api = ExpensesApi();
  final _addController = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _formError;
  List<Map<String, dynamic>> _categories = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _addController.dispose();
    super.dispose();
  }

  int _usage(Map<String, dynamic> c) {
    final v = c['usage_count'];
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? 0;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await _api.getCategoryRows();
      if (!mounted) return;
      setState(() {
        _categories = rows;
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

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : null,
      ),
    );
  }

  Future<void> _add() async {
    final name = _addController.text.trim();
    if (name.isEmpty) {
      setState(() => _formError = 'Enter a category name.');
      return;
    }
    setState(() {
      _saving = true;
      _formError = null;
    });
    try {
      await _api.createCategory(name);
      _addController.clear();
      _showSnack('Category added.');
      await _load();
    } on ApiException catch (e) {
      setState(() {
        _saving = false;
        _formError = e.message;
      });
      return;
    } catch (e) {
      setState(() {
        _saving = false;
        _formError = 'Save failed: $e';
      });
      return;
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _rename(Map<String, dynamic> item) async {
    final controller =
        TextEditingController(text: item['name']?.toString() ?? '');
    String? error;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Rename category'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Category name',
              errorText: error,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (controller.text.trim().isEmpty) {
                  setDialogState(() => error = 'Enter a category name.');
                  return;
                }
                Navigator.of(context).pop(true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final newName = controller.text.trim();
    controller.dispose();
    if (saved != true) return;
    try {
      await _api.updateCategory(item['id'] as int, newName);
      _showSnack('Category renamed.');
      await _load();
    } on ApiException catch (e) {
      _showSnack(e.message, isError: true);
    } catch (e) {
      _showSnack('Save failed: $e', isError: true);
    }
  }

  Future<void> _delete(Map<String, dynamic> item) async {
    final usage = _usage(item);
    final name = item['name']?.toString() ?? '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete category'),
        content: Text(usage > 0
            ? 'Delete "$name"? It is used by $usage ${usage == 1 ? 'entry' : 'entries'}. Existing expenses will keep this category name.'
            : 'Delete "$name"?'),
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
      await _api.deleteCategory(item['id'] as int);
      _showSnack('Category deleted.');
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
        title: const Text('Categories'),
        backgroundColor: color,
      ),
      drawer: const AppDrawer(section: 'expenses'),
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
                      Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _addController,
                                decoration: InputDecoration(
                                  labelText: 'New category',
                                  errorText: _formError,
                                ),
                                onSubmitted: (_) => _add(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              onPressed: _saving ? null : _add,
                              child: const Text('Add'),
                            ),
                          ],
                        ),
                      ),
                      if (_categories.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(24.0),
                          child: Text('No categories yet.'),
                        ),
                      ..._categories.map((c) {
                        final usage = _usage(c);
                        return Card(
                          margin: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 4),
                          child: ListTile(
                            leading: const Icon(Icons.category_outlined,
                                color: Colors.grey),
                            title: Text(c['name']?.toString() ?? ''),
                            subtitle: Text(usage > 0
                                ? 'Used by $usage ${usage == 1 ? 'entry' : 'entries'}'
                                : 'Not used yet'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined),
                                  tooltip: 'Rename',
                                  onPressed: () => _rename(c),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline,
                                      color: Colors.red),
                                  tooltip: 'Delete',
                                  onPressed: () => _delete(c),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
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
}
