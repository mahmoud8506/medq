/// Outside the browser the app writes a real PDF instead.
Future<String> openPrintView(String title, String subtitle, List<String> headers, List<List<String>> rows) async => '';

/// Opens a print view of ready-made HTML. Nothing happens outside the browser.
Future<String> openPrintHtml(String title, String bodyHtml) async => '';
