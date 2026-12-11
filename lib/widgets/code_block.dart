import 'package:flutter/material.dart';
import 'package:flutter_highlighter/flutter_highlighter.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;

/// Dark editor-style code theme (matches the reference screenshot):
/// near-black background, red tags/keywords, green strings/attrs,
/// orange functions, blue links, gray punctuation.
const Map<String, TextStyle> codeTheme = {
  'root': TextStyle(
    backgroundColor: Color(0xFF1E1E1E),
    color: Color(0xFFD4D4D4),
  ),
  'keyword': TextStyle(color: Color(0xFFE06C75)),
  'selector-tag': TextStyle(color: Color(0xFFE06C75)),
  'name': TextStyle(color: Color(0xFFE06C75)),
  'tag': TextStyle(color: Color(0xFF808080)),
  'attr': TextStyle(color: Color(0xFF98C379)),
  'attribute': TextStyle(color: Color(0xFF98C379)),
  'string': TextStyle(color: Color(0xFF98C379)),
  'number': TextStyle(color: Color(0xFFB5CEA8)),
  'literal': TextStyle(color: Color(0xFFB5CEA8)),
  'title': TextStyle(color: Color(0xFFE5C07B)),
  'section': TextStyle(color: Color(0xFFE5C07B)),
  'function': TextStyle(color: Color(0xFFE5C07B)),
  'built_in': TextStyle(color: Color(0xFFE5C07B)),
  'type': TextStyle(color: Color(0xFF61AFEF)),
  'comment': TextStyle(color: Color(0xFF7F848E), fontStyle: FontStyle.italic),
  'quote': TextStyle(color: Color(0xFF7F848E), fontStyle: FontStyle.italic),
  'meta': TextStyle(color: Color(0xFF61AFEF)),
  'link': TextStyle(
    color: Color(0xFF61AFEF),
    decoration: TextDecoration.underline,
  ),
  'operator': TextStyle(color: Color(0xFFD4D4D4)),
  'punctuation': TextStyle(color: Color(0xFF808080)),
  'variable': TextStyle(color: Color(0xFFD4D4D4)),
  'template-variable': TextStyle(color: Color(0xFFD4D4D4)),
  'params': TextStyle(color: Color(0xFFD4D4D4)),
  'subst': TextStyle(color: Color(0xFFE06C75)),
};

/// Extracts `dart` from a `language-dart` class attribute.
String codeLanguageFromClass(String? cls) {
  if (cls == null || cls.isEmpty) return '';
  for (final part in cls.split(' ')) {
    if (part.startsWith('language-')) return part.substring(9);
  }
  return '';
}

/// Renders fenced code blocks as dark editor cards with syntax
/// highlighting + a language label. Registered on the `pre` tag so
/// inline `code` spans keep the default bubble styling.
class CodeBlockBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    String code = '';
    String language = '';
    for (final child in element.children ?? const <md.Node>[]) {
      if (child is md.Element && child.tag == 'code') {
        code = child.textContent;
        language = codeLanguageFromClass(child.attributes['class']);
      }
    }
    code = code.replaceAll(RegExp(r'\n$'), '');
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF333333)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (language.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: const BoxDecoration(
                color: Color(0xFF2D2D2D),
                borderRadius: BorderRadius.vertical(top: Radius.circular(10)),
              ),
              child: Text(
                language,
                style: const TextStyle(
                  color: Color(0xFF9BA3B4),
                  fontSize: 11,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(12),
            child: HighlightView(
              code,
              language: language.isEmpty ? null : language,
              theme: codeTheme,
              padding: EdgeInsets.zero,
              textStyle: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 12.5,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
