import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../config/app_config.dart';
import '../models/search_result.dart';
import 'storage_service.dart';

abstract class SearchProvider {
  String get name;
  Future<List<SearchResult>> search(String query, {int maxResults = 6});
}

bool shouldSearch(String text) {
  final t = text.toLowerCase();
  if (t.startsWith('/search ') ||
      t.startsWith('/deep ') ||
      t.startsWith('/news ') ||
      t.startsWith('/x ') ||
      t.startsWith('/factcheck ')) {
    return true;
  }
  const triggers = [
    'search the web',
    'latest',
    'today',
    'currently',
    'current',
    'recent',
    'news',
    'trending',
    'price',
    'release',
    'version',
    'api docs',
    'documentation',
    'x posts',
    'twitter',
    'tweet',
    'fact check',
    'factcheck',
    'verify this',
    'is it true',
  ];
  if (triggers.any(t.contains)) return true;
  if (RegExp(r'\b(2025|2026|2027)\b').hasMatch(t)) return true;
  return false;
}

String buildQuery(String text) {
  var q = text.trim();
  final low = q.toLowerCase();
  for (final p in [
    '/search ',
    '/deep ',
    '/news ',
    '/x ',
    '/factcheck ',
    '/fact-check ',
  ]) {
    if (low.startsWith(p)) {
      q = q.substring(p.length).trim();
      break;
    }
  }
  return q.length > 300 ? q.substring(0, 300) : q;
}

// Default: DuckDuckGo. Instant Answer API is key-less but NOT full search,
// so we combine it with the HTML endpoint parser (unofficial, may break).
class DuckDuckGoProvider implements SearchProvider {
  final http.Client client;
  DuckDuckGoProvider({http.Client? client}) : client = client ?? http.Client();

  @override
  String get name => 'DuckDuckGo';

  @override
  Future<List<SearchResult>> search(String query, {int maxResults = 6}) async {
    final out = <SearchResult>[];
    try {
      out.addAll(await _instantAnswer(query));
    } catch (_) {}
    if (out.length < maxResults) {
      try {
        out.addAll(await _htmlSearch(query, maxResults - out.length));
      } catch (_) {}
    }
    if (out.isEmpty) {
      try {
        out.addAll(await _liteSearch(query, maxResults));
      } catch (_) {}
    }
    // De-dupe by URL.
    final seen = <String>{};
    return out.where((r) => seen.add(r.url)).take(maxResults).toList();
  }

  Future<List<SearchResult>> _liteSearch(String query, int limit) async {
    final uri = Uri.https('lite.duckduckgo.com', '/lite/', {'q': query});
    final res = await client
        .get(
          uri,
          headers: {'User-Agent': 'Mozilla/5.0 (Linux; Android 14) Mybot/1.0'},
        )
        .timeout(AppConfig.searchTimeout);
    if (res.statusCode != 200) return [];
    final out = <SearchResult>[];
    final re = RegExp(
      r'<a[^>]*class="result-link"[^>]*href="([^"]+)"[^>]*>(.*?)</a>',
      dotAll: true,
    );
    for (final m in re.allMatches(res.body)) {
      var url = m.group(1) ?? '';
      final uddg = RegExp(r'uddg=([^&"]+)').firstMatch(url);
      if (uddg != null) {
        try {
          url = Uri.decodeComponent(uddg.group(1)!);
        } catch (_) {}
      }
      if (url.startsWith('//')) url = 'https:$url';
      if (!url.startsWith('http')) continue;
      final title = _strip(m.group(2) ?? '');
      if (title.isEmpty) continue;
      out.add(
        SearchResult(
          title: title,
          url: url,
          snippet: '',
          domain: SearchResult.domainOf(url),
        ),
      );
      if (out.length >= limit) break;
    }
    return out;
  }

  Future<List<SearchResult>> _instantAnswer(String query) async {
    final uri = Uri.https('api.duckduckgo.com', '/', {
      'q': query,
      'format': 'json',
      'no_html': '1',
      'skip_disambig': '1',
      't': 'mybot',
    });
    final res = await client.get(uri).timeout(AppConfig.searchTimeout);
    if (res.statusCode != 200) return [];
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final list = <SearchResult>[];
    void addTopic(Map m) {
      final url = (m['FirstURL'] ?? '').toString();
      final text = (m['Text'] ?? '').toString();
      if (url.isEmpty || text.isEmpty) return;
      list.add(
        SearchResult(
          title: text.split(' - ').first,
          url: url,
          snippet: text,
          domain: SearchResult.domainOf(url),
        ),
      );
    }

    final abstractUrl = (data['AbstractURL'] ?? '').toString();
    final abstractText = (data['AbstractText'] ?? '').toString();
    if (abstractUrl.isNotEmpty && abstractText.isNotEmpty) {
      list.add(
        SearchResult(
          title: (data['Heading'] ?? query).toString(),
          url: abstractUrl,
          snippet: abstractText,
          domain: SearchResult.domainOf(abstractUrl),
        ),
      );
    }
    for (final t in (data['RelatedTopics'] as List? ?? [])) {
      if (t is Map) {
        if (t['Topics'] is List) {
          for (final sub in (t['Topics'] as List)) {
            if (sub is Map) addTopic(sub);
          }
        } else {
          addTopic(t);
        }
      }
    }
    for (final r in (data['Results'] as List? ?? [])) {
      if (r is Map) addTopic(r);
    }
    return list;
  }

  // Unofficial HTML parsing. Best-effort only.
  Future<List<SearchResult>> _htmlSearch(String query, int limit) async {
    final uri = Uri.https('html.duckduckgo.com', '/html/', {'q': query});
    final res = await client
        .get(
          uri,
          headers: {'User-Agent': 'Mozilla/5.0 (Linux; Android 14) Mybot/1.0'},
        )
        .timeout(AppConfig.searchTimeout);
    if (res.statusCode != 200) return [];
    final html = res.body;
    final out = <SearchResult>[];
    final re = RegExp(
      r'class="result__a"[^>]*href="([^"]+)"[^>]*>(.*?)</a>.*?(?:class="result__snippet"[^>]*>(.*?)</a>|class="result__snippet"[^>]*>(.*?)</)',
      dotAll: true,
    );
    for (final m in re.allMatches(html)) {
      var rawUrl = m.group(1) ?? '';
      // DDG wraps in /l/?...&uddg=<encoded>
      final uddg = RegExp(r'uddg=([^&"]+)').firstMatch(rawUrl);
      var url = rawUrl;
      if (uddg != null) {
        try {
          url = Uri.decodeComponent(uddg.group(1)!);
        } catch (_) {}
      }
      if (url.startsWith('//')) url = 'https:$url';
      if (!url.startsWith('http')) continue;
      final title = _strip(m.group(2) ?? '');
      final snippet = _strip(m.group(3) ?? m.group(4) ?? '');
      if (title.isEmpty) continue;
      out.add(
        SearchResult(
          title: title,
          url: url,
          snippet: snippet,
          domain: SearchResult.domainOf(url),
        ),
      );
      if (out.length >= limit) break;
    }
    return out;
  }

  String _strip(String s) =>
      s.replaceAll(RegExp(r'<[^>]*>'), '').replaceAll('&amp;', '&').trim();

  static List<SearchResult> parseInstantAnswerForTest(Map<String, dynamic> d) {
    final list = <SearchResult>[];
    final url = (d['AbstractURL'] ?? '').toString();
    if (url.isNotEmpty) {
      list.add(
        SearchResult(
          title: (d['Heading'] ?? '').toString(),
          url: url,
          snippet: (d['AbstractText'] ?? '').toString(),
          domain: SearchResult.domainOf(url),
        ),
      );
    }
    return list;
  }
}

class TavilyProvider implements SearchProvider {
  final http.Client client;
  final String apiKey;
  TavilyProvider({http.Client? client, String? apiKey})
    : client = client ?? http.Client(),
      apiKey =
          (apiKey ??
                  (StorageService.setting('tavilyApiKey', '').trim().isNotEmpty
                      ? StorageService.setting('tavilyApiKey', '').trim()
                      : tavilyApiKey))
              .trim();

  @override
  String get name => 'Tavily';

  @override
  Future<List<SearchResult>> search(String query, {int maxResults = 6}) async {
    if (apiKey.isEmpty) throw Exception('Tavily key not configured.');
    final res = await client
        .post(
          Uri.parse(tavilyEndpoint),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $apiKey',
          },
          body: jsonEncode({
            'query': query,
            'search_depth': 'basic',
            'max_results': maxResults,
            'include_answer': false,
          }),
        )
        .timeout(AppConfig.searchTimeout);
    if (res.statusCode != 200) {
      throw Exception('Tavily failed (${res.statusCode}).');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final items = (data['results'] as List? ?? []);
    return items.whereType<Map>().map((m) {
      final url = (m['url'] ?? '').toString();
      return SearchResult(
        title: (m['title'] ?? url).toString(),
        url: url,
        snippet: (m['content'] ?? '').toString(),
        domain: SearchResult.domainOf(url),
        publishedDate: m['published_date']?.toString(),
      );
    }).toList();
  }
}

class SearxngProvider implements SearchProvider {
  final http.Client client;
  final String instance;
  SearxngProvider({http.Client? client, String? instance})
    : client = client ?? http.Client(),
      instance = instance ?? defaultSearxngInstance;

  @override
  String get name => 'SearXNG';

  @override
  Future<List<SearchResult>> search(String query, {int maxResults = 6}) async {
    final uri = Uri.parse(
      '$instance/search',
    ).replace(queryParameters: {'q': query, 'format': 'json'});
    final res = await client.get(uri).timeout(AppConfig.searchTimeout);
    if (res.statusCode == 403) {
      throw Exception('SearXNG instance blocks JSON output (403).');
    }
    if (res.statusCode != 200) {
      throw Exception('SearXNG failed (${res.statusCode}).');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final items = (data['results'] as List? ?? []);
    return items.whereType<Map>().take(maxResults).map((m) {
      final url = (m['url'] ?? '').toString();
      return SearchResult(
        title: (m['title'] ?? url).toString(),
        url: url,
        snippet: (m['content'] ?? '').toString(),
        domain: SearchResult.domainOf(url),
      );
    }).toList();
  }
}

class WebSearchService {
  final SearchProvider primary;
  final SearchProvider? fallback;
  final SearchProvider? fallback2;

  WebSearchService({SearchProvider? primary, this.fallback, this.fallback2})
    : primary = primary ?? DuckDuckGoProvider();

  /// Tries primary, then fallbacks. Never throws empty silently: throws with message.
  Future<List<SearchResult>> search(String query) async {
    final providers = [primary, ?fallback, ?fallback2];
    Exception? last;
    for (final p in providers) {
      try {
        final r = await p.search(query);
        if (r.isNotEmpty) return r;
      } catch (e) {
        last = e is Exception ? e : Exception('$e');
      }
    }
    throw last ?? Exception('No web results found.');
  }

  static String evidenceBlock(List<SearchResult> results) {
    final buf = StringBuffer();
    for (var i = 0; i < results.length; i++) {
      final r = results[i];
      buf.writeln('[${i + 1}] ${r.title} (${r.domain})');
      if (r.snippet.isNotEmpty) buf.writeln(r.snippet);
      buf.writeln(r.url);
    }
    return buf.toString();
  }
}
