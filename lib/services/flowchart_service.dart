import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'pdf_service.dart';

/// Saves a Mermaid flowchart as an HTML file and opens it in the browser.
class FlowchartService {
  /// Writes the HTML to a temp file and launches it.
  /// Returns an error string on failure, or null on success.
  static Future<String?> openInBrowser(String title, String mermaidCode) async {
    try {
      final dir = await getTemporaryDirectory();
      final safe = title.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final file = File('${dir.path}/mybot_flowchart_$safe.html');
      await file.writeAsString(PdfService.flowchartHtml(title, mermaidCode));
      final uri = file.uri;
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return null;
      } else {
        return 'Cannot open browser. File saved at: ${file.path}';
      }
    } catch (e) {
      return 'Flowchart export failed: $e';
    }
  }

  /// Writes raw HTML to a temp file and opens it in the browser.
  /// Returns an error string on failure, or null on success.
  static Future<String?> openHtmlInBrowser(String title, String html) async {
    try {
      final dir = await getTemporaryDirectory();
      final safe = title.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final file = File('${dir.path}/mybot_page_$safe.html');
      await file.writeAsString(html);
      final uri = file.uri;
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return null;
      } else {
        return 'Cannot open browser. File saved at: ${file.path}';
      }
    } catch (e) {
      return 'HTML preview failed: $e';
    }
  }
}
