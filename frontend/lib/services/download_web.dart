// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:typed_data';

void downloadBytes(Uint8List bytes, String filename) {
  final blob = html.Blob([bytes], 'application/pdf');
  final url = html.Url.createObjectUrlFromBlob(blob);
  final anchor = html.AnchorElement()
    ..href = url
    ..style.display = 'none'
    ..download = filename;
  html.document.body?.children.add(anchor);
  anchor.click();
  Future.delayed(const Duration(seconds: 3), () {
    anchor.remove();
    html.Url.revokeObjectUrl(url);
  });
}

void printReceiptHtml(String htmlContent) {
  final printableHtml = htmlContent.replaceFirst(
    '</body>',
    '<script>window.addEventListener("load",function(){setTimeout(function(){try{window.focus();window.print();}catch(e){}},150);});</script></body>',
  );
  final iframe = html.IFrameElement()
    ..style.position = 'fixed'
    ..style.right = '0'
    ..style.bottom = '0'
    ..style.width = '0'
    ..style.height = '0'
    ..style.border = '0'
    ..srcdoc = printableHtml;

  html.document.body?.children.add(iframe);
  Future.delayed(const Duration(seconds: 30), () {
    iframe.remove();
  });
}
