import 'package:mailer/mailer.dart' as mailer;
import 'package:mailer/smtp_server.dart';
import 'storage_service.dart';

/// True auto-send email (no user tap) via SMTP + Gmail App Password.
/// Setup: Google Account → 2-Step Verification → App passwords → paste the
/// 16-letter password into Settings. Stored on-device only (Hive).
/// Without credentials this throws with setup instructions — the chat layer
/// then falls back to opening the mail app (mailto:) for manual send.
class MailService {
  static String get _user => StorageService.setting('gmailUser', '');
  static String get _pass =>
      StorageService.setting('gmailAppPassword', '').replaceAll(' ', '');

  static bool get configured => _user.isNotEmpty && _pass.length >= 12;

  static Future<String> send({
    required String to,
    required String subject,
    required String body,
  }) async {
    if (!configured) {
      throw MailException(
        'Gmail auto-send not configured. Settings → Gmail user + App Password '
        '(Google → 2-Step Verification → App passwords).',
      );
    }
    final server = gmail(_user, _pass);
    final msg = mailer.Message()
      ..from = mailer.Address(_user, 'Mybot')
      ..recipients.add(to.trim())
      ..subject = subject
      ..text = body;
    try {
      final res = await mailer.send(msg, server);
      return res.toString();
    } on mailer.MailerException catch (e) {
      throw MailException('SMTP send failed: ${e.message}');
    }
  }
}

class MailException implements Exception {
  final String message;
  MailException(this.message);
  @override
  String toString() => message;
}
