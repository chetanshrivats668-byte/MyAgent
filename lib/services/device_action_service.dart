import 'package:url_launcher/url_launcher.dart';

class DeviceAction {
  final bool isCall;
  final String? phoneNumber;
  final bool openDialerOnly;
  final String? contactQuery;
  const DeviceAction({
    required this.isCall,
    this.phoneNumber,
    this.openDialerOnly = false,
    this.contactQuery,
  });
}

class DeviceActionService {
  /// Recognizes explicit dialer commands before AI call.
  /// Examples: "Call 9876543210", "Call mom", "Phone Rahul Sharma", "Open dialer"
  static DeviceAction? parse(String text) {
    final t = text.trim().toLowerCase();
    if (t == 'open dialer' || t == 'open the dialer' || t == 'dialer') {
      return const DeviceAction(isCall: true, openDialerOnly: true);
    }
    final callRe = RegExp(r'(?:call|dial|phone)\s+(\+?\d[\d\s\-]{6,14}\d)');
    final m = callRe.firstMatch(t);
    if (m != null) {
      final normalized = normalizeNumber(m.group(1)!);
      if (normalized != null) {
        return DeviceAction(isCall: true, phoneNumber: normalized);
      }
    }
    // Contact-name calling: "call <name>" where <name> has letters.
    final nameRe = RegExp(
      r'^(?:call|dial|phone|ring)\s+([a-zA-Z][a-zA-Z\s\.\-]{1,40})$',
      caseSensitive: false,
    );
    final nm = nameRe.firstMatch(text.trim());
    if (nm != null) {
      final name = nm.group(1)!.trim();
      // Guard against pure numbers (handled above).
      if (RegExp(r'\d{4,}').hasMatch(name)) return null;
      return DeviceAction(isCall: true, contactQuery: name);
    }
    if (t.startsWith('prepare a call to')) {
      final tail = text.substring('prepare a call to'.length).trim();
      final num = normalizeNumber(tail);
      if (num != null) return DeviceAction(isCall: true, phoneNumber: num);
      if (tail.isNotEmpty && RegExp(r'[a-zA-Z]').hasMatch(tail)) {
        return DeviceAction(isCall: true, contactQuery: tail);
      }
    }
    return null;
  }

  /// Keeps leading +, strips spaces/dashes. Returns null if invalid.
  static String? normalizeNumber(String raw) {
    var s = raw.trim().replaceAll(RegExp(r'[\s\-()]'), '');
    if (s.startsWith('+')) {
      final digits = s.substring(1).replaceAll(RegExp(r'\D'), '');
      if (digits.length < 7 || digits.length > 15) return null;
      return '+$digits';
    }
    final digits = s.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 7 || digits.length > 15) return null;
    return digits;
  }

  /// Opens dialer with number prefilled (never auto-calls).
  static Future<String?> openDialer({String? number}) async {
    final uri = Uri(scheme: 'tel', path: number ?? '');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
        return null;
      }
      return 'Dialer unavailable on this device.';
    } catch (e) {
      return 'Could not open dialer: $e';
    }
  }

  /// Email via mailto: (approval happens in mail app).
  static Future<String?> composeEmail({
    required String to,
    String subject = '',
    String body = '',
  }) async {
    final uri = Uri(
      scheme: 'mailto',
      path: to,
      queryParameters: {
        if (subject.isNotEmpty) 'subject': subject,
        if (body.isNotEmpty) 'body': body,
      },
    );
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
        return null;
      }
      return 'No mail app available.';
    } catch (e) {
      return 'Could not open mail app: $e';
    }
  }

  /// Opens any https URL in external browser.
  static Future<String?> openBrowser(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return 'Invalid URL.';
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return null;
      }
      return 'Browser unavailable.';
    } catch (e) {
      return 'Could not open browser: $e';
    }
  }

  /// Builds a minimal .ics calendar payload for sharing/import.
  static String buildIcs({
    required String title,
    String notes = '',
    DateTime? at,
  }) {
    final dt = (at ?? DateTime.now().add(const Duration(hours: 1)))
        .toUtc()
        .toIso8601String()
        .replaceAll(RegExp(r'[-:]'), '')
        .split('.')
        .first;
    String esc(String s) => s.replaceAll('\n', r'\n').replaceAll(',', r'\,');
    return 'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:${DateTime.now().millisecondsSinceEpoch}@mybot\r\nDTSTART:${dt}Z\r\nSUMMARY:${esc(title)}\r\nDESCRIPTION:${esc(notes)}\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n';
  }
}
