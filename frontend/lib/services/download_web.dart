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
  // Measure the rendered 72mm receipt sheet height inside an 80mm offscreen iframe
  // and lock @page height to match the exact printable content (prevents 3.2m continuous roll shrinking).
  const printScript = '''
<script>
(function() {
  function applyExactPageSizeAndPrint() {
    try {
      var sheet = document.getElementById('receipt-sheet') || document.body;
      var rect = sheet.getBoundingClientRect();
      var pxHeight = Math.max(rect.height || 0, sheet.scrollHeight || 0, document.body.scrollHeight || 0);
      var exactMm = Math.max(88, Math.ceil((pxHeight * 25.4) / 96) + 8);
      var styleEl = document.getElementById('dynamic-page-size');
      if (!styleEl) {
        styleEl = document.createElement('style');
        styleEl.id = 'dynamic-page-size';
        document.head.appendChild(styleEl);
      }
      styleEl.textContent = '@page { size: 80mm ' + exactMm + 'mm; margin: 2mm 4mm; }';
      document.documentElement.style.height = 'auto';
      document.body.style.height = 'auto';
    } catch (e) {}
    requestAnimationFrame(function() {
      setTimeout(function() {
        try { window.focus(); window.print(); } catch (e) {}
      }, 120);
    });
  }
  if (document.readyState === 'complete') {
    setTimeout(applyExactPageSizeAndPrint, 60);
  } else {
    window.addEventListener('load', function() {
      setTimeout(applyExactPageSizeAndPrint, 60);
    });
  }
})();
</script>
</body>''';

  final printableHtml = htmlContent.replaceFirst('</body>', printScript);
  final iframe = html.IFrameElement()
    ..style.position = 'fixed'
    ..style.left = '-10000px'
    ..style.top = '0'
    ..style.width = '302px'
    ..style.height = '900px'
    ..style.opacity = '0'
    ..style.pointerEvents = 'none'
    ..style.border = '0'
    ..srcdoc = printableHtml;

  html.document.body?.children.add(iframe);
  Future.delayed(const Duration(seconds: 60), () {
    iframe.remove();
  });
}
