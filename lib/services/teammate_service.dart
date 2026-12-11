import 'package:flutter/material.dart';
import '../config/api_config.dart';
import '../models/agent_persona.dart';

/// Persistent AI teammates. Each teammate = persona + long-term memory hook.
/// "Grok Bot" is supported as an optional backend: set [xaiApiKey] in
/// api_config.dart and teammates can route there. Without a key the app
/// uses the built-in NVIDIA/Groq/Mistral stack (same quality, no extra setup).
class TeammateService {
  static bool get grokConfigured => xaiApiKey.isNotEmpty;

  static String describe() {
    final names = personas.map((p) => p.name).join(', ');
    return 'Persistent teammates: $names. '
        'Each remembers your facts across chats. '
        '${grokConfigured ? 'Grok backend ($xaiModel) active.' : 'Grok backend not configured — using NVIDIA/Groq/Mistral. Set xaiApiKey to enable Grok Bot.'}';
  }

  static AgentPersona teammate(String id) => personaById(id);

  static IconData iconFor(String id) => personaById(id).icon;
}
