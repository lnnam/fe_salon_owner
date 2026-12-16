@TestOn('browser')
library;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// The platform instance must be replaced to reproduce a missing plugin.
// ignore: implementation_imports
import 'package:printing/src/interface.dart';
import 'package:salonapp/services/pos_pdf_export.dart';
import 'package:universal_html/html.dart' as html;

class _MissingPrintingPlugin extends PrintingPlatform {
  @override
  Future<bool> sharePdf(
    Uint8List bytes,
    String filename,
    Rect bounds,
    String? subject,
    String? body,
    List<String>? emails,
  ) =>
      Future.error(MissingPluginException());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('web PDF export works without the printing plugin', () async {
    final previous = PrintingPlatform.instance;
    PrintingPlatform.instance = _MissingPrintingPlugin();
    addTearDown(() => PrintingPlatform.instance = previous);

    String? filename;
    String? href;
    final subscription = html.document.onClick.listen((event) {
      final target = event.target;
      if (target is html.AnchorElement) {
        filename = target.download;
        href = target.href;
        event.preventDefault();
      }
    });
    addTearDown(subscription.cancel);

    await exportPosPdf(Uint8List.fromList([37, 80, 68, 70]), 'sales.pdf');
    expect(filename, 'sales.pdf');
    expect(href, startsWith('blob:'));
  });
}
