import 'package:flutter_contacts/flutter_contacts.dart' as fc;
import 'package:permission_handler/permission_handler.dart';

/// Contact lookup by name for "call mom / phone Rahul" flows.
/// Requires READ_CONTACTS (Android) / CNContactStore (iOS).
class ContactService {
  /// Returns matches sorted by relevance. Empty when permission denied.
  static Future<List<MatchedContact>> searchByName(String query) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return [];
    var status = await Permission.contacts.status;
    if (!status.isGranted) {
      status = await Permission.contacts.request();
      if (!status.isGranted) return [];
    }
    try {
      final req = await fc.FlutterContacts.permissions.request(
        fc.PermissionType.read,
      );
      if (req != fc.PermissionStatus.granted &&
          req != fc.PermissionStatus.limited) {
        return [];
      }
      final contacts = await fc.FlutterContacts.getAll(
        properties: {fc.ContactProperty.name, fc.ContactProperty.phone},
      );
      final out = <MatchedContact>[];
      for (final c in contacts) {
        final name = (c.displayName ?? '').trim();
        if (name.isEmpty) continue;
        final ln = name.toLowerCase();
        int score = -1;
        if (ln == q) {
          score = 100;
        } else if (ln.startsWith(q)) {
          score = 80;
        } else if (ln.contains(q)) {
          score = 60;
        } else {
          final tokens = ln.split(RegExp(r'\s+'));
          if (tokens.any((t) => t.startsWith(q))) score = 50;
        }
        if (score < 0) continue;
        final phones = c.phones
            .map((p) => p.number.trim())
            .where((n) => n.isNotEmpty)
            .toList();
        if (phones.isEmpty) continue;
        out.add(MatchedContact(name: name, phones: phones, score: score));
      }
      out.sort((a, b) => b.score.compareTo(a.score));
      return out.take(5).toList();
    } catch (_) {
      return [];
    }
  }
}

class MatchedContact {
  final String name;
  final List<String> phones;
  final int score;
  MatchedContact({
    required this.name,
    required this.phones,
    required this.score,
  });
}
