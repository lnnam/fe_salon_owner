import 'package:flutter/foundation.dart';
import 'package:printing/printing.dart';
import 'package:universal_html/html.dart' as html;

Future<void> exportPosPdf(Uint8List bytes, String filename) async {
  if (kIsWeb) {
    final blob = html.Blob([bytes], 'application/pdf');
    final url = html.Url.createObjectUrlFromBlob(blob);
    final anchor = html.AnchorElement(href: url)..download = filename;
    try {
      html.document.body?.append(anchor);
      anchor.click();
    } finally {
      anchor.remove();
      html.Url.revokeObjectUrl(url);
    }
  } else {
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }
}
