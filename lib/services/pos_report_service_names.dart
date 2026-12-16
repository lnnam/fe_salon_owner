typedef ReceiptPageLoader = Future<Map<String, dynamic>> Function({
  String? date,
  int page,
  int limit,
});

Future<Map<String, Map<String, String>>> loadPosReportServiceNames(
  Map<String, dynamic> report,
  ReceiptPageLoader loadPage,
) async {
  final dates = <String>{};
  for (final week
      in (report['weeks'] as List<dynamic>? ?? []).whereType<Map>()) {
    for (final day in (week['days'] as List<dynamic>? ?? []).whereType<Map>()) {
      final receipts = day['receipts'] as List<dynamic>? ?? [];
      if (receipts.isNotEmpty) {
        final date = day['date']?.toString() ?? '';
        if (date.isEmpty) throw const FormatException('Report date is missing');
        dates.add(date);
      }
    }
  }

  Future<Map<String, String>> loadDate(String date) async {
    final names = <String, String>{};
    var page = 1;
    var totalPages = 1;
    do {
      final response = await loadPage(date: date, page: page, limit: 100);
      final pagination = response['pagination'];
      final rawReceipts = response['receipts'];
      if (pagination is! Map || rawReceipts is! List) {
        throw const FormatException('Invalid receipt response');
      }
      final rawTotalPages = pagination['total_pages'];
      final parsedTotalPages = int.tryParse('$rawTotalPages');
      if (parsedTotalPages == null || parsedTotalPages < 0) {
        throw const FormatException('Invalid receipt pagination');
      }
      totalPages = parsedTotalPages;
      for (final receipt in rawReceipts.whereType<Map>()) {
        final key = receipt['pkey']?.toString().trim() ?? '';
        final services = receipt['services'];
        if (key.isEmpty || services is! List) continue;
        final serviceNames = services
            .whereType<Map>()
            .map((service) {
              return service['name']?.toString().trim() ?? '';
            })
            .where((name) => name.isNotEmpty)
            .toList();
        if (serviceNames.isNotEmpty) names[key] = serviceNames.join(', ');
      }
      page++;
    } while (page <= totalPages);
    return names;
  }

  final result = <String, Map<String, String>>{};
  final dateList = dates.toList();
  for (var start = 0; start < dateList.length; start += 5) {
    final batch = dateList.skip(start).take(5).toList();
    final names = await Future.wait(batch.map(loadDate));
    for (var i = 0; i < batch.length; i++) {
      result[batch[i]] = names[i];
    }
  }
  return result;
}
