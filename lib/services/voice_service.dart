import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'storage_service.dart';

class VoiceService {
  final SpeechToText stt = SpeechToText();
  final FlutterTts tts = FlutterTts();
  bool sttAvailable = false;

  Future<bool> initSpeech() async {
    try {
      sttAvailable = await stt.initialize();
      return sttAvailable;
    } catch (_) {
      return false;
    }
  }

  static String language() => StorageService.setting('ttsLanguage', 'en-US');
  static double rate() {
    return StorageService.setting('ttsRate', 0.5).clamp(0.1, 1.0);
  }

  static double pitch() {
    return StorageService.setting('ttsPitch', 1.0).clamp(0.5, 2.0);
  }

  static String? voiceName() {
    final v = StorageService.setting('ttsVoice', '');
    return v.isNotEmpty ? v : null;
  }

  Future<List<Map<String, String>>> voices() async {
    try {
      final list = await tts.getVoices;
      if (list is List) {
        return list
            .whereType<Map>()
            .map(
              (m) => {
                'name': (m['name'] ?? '').toString(),
                'locale': (m['locale'] ?? '').toString(),
              },
            )
            .where((e) => e['name']!.isNotEmpty)
            .take(60)
            .toList();
      }
    } catch (_) {}
    return [];
  }

  Future<void> speak(String markdown, {bool respectToggle = true}) async {
    if (respectToggle && !StorageService.setting('voiceEnabled', true)) {
      return;
    }
    // Hands-free auto-speak also honors autoSpeak setting when called from _send.
    try {
      await tts.stop();
      await tts.setLanguage(language());
      await tts.setSpeechRate(rate());
      await tts.setPitch(pitch());
      final vn = voiceName();
      if (vn != null) {
        try {
          await tts.setVoice({'name': vn, 'locale': language()});
        } catch (_) {}
      }
      await tts.speak(_stripMarkdown(markdown));
    } catch (_) {}
  }

  Future<void> stop() async {
    try {
      await tts.stop();
      await stt.stop();
    } catch (_) {}
  }

  /// Removes code fences and markdown symbols for cleaner speech.
  static String stripForTest(String s) => _stripMarkdown(s);

  static String _stripMarkdown(String s) {
    var t = s.replaceAll(RegExp(r'```[\s\S]*?```'), ' code snippet. ');
    t = t.replaceAll(RegExp(r'[#>*_`\[\]()!]'), ' ');
    return t.length > 1500 ? t.substring(0, 1500) : t;
  }
}
