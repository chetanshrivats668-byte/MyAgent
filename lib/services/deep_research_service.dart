import '../config/api_config.dart';
import '../models/search_result.dart';
import 'nvidia_service.dart';
import 'web_search_service.dart';

/// Deep research: multi-round search + synthesis.
/// News: Tavily advanced + recency. X posts: site:x.com filter.
/// Fact-check: multi-source compare. Follow-ups: LLM questions.
/// Multi-agent: fan-out to researcher/business/study then synthesize.
class DeepResearchService {
  final NvidiaService ai;
  final WebSearchService search;
  DeepResearchService({NvidiaService? ai, WebSearchService? search})
    : ai = ai ?? NvidiaService(),
      search = search ?? WebSearchService();

  Future<List<SearchResult>> _one(String q) async {
    try {
      return await search.search(q);
    } catch (_) {
      return [];
    }
  }

  /// 2-round deep research: initial + expanded queries.
  Future<DeepResult> deep(
    String topic, {
    String model = nvidiaModel,
  }) async {
    final r1 = await _one(topic);
    // Expand with 2 follow-up queries via LLM (fallback to suffixes).
    var expansions = <String>['$topic evidence studies', '$topic latest 2026'];
    try {
      final q = await ai.complete(
        messages: [
          {
            'role': 'system',
            'content':
                'Generate exactly 2 short web search queries to deeply research the topic. One per line, no numbering.',
          },
          {'role': 'user', 'content': topic},
        ],
        modelOverride: model,
        maxTokens: 120,
      );
      final lines = q
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .take(2)
          .toList();
      if (lines.length == 2) expansions = lines;
    } catch (_) {}
    final r2 = await _one(expansions[0]);
    final r3 = await _one(expansions[1]);
    final seen = <String>{};
    final all = [
      ...r1,
      ...r2,
      ...r3,
    ].where((r) => seen.add(r.url)).take(12).toList();
    final evidence = WebSearchService.evidenceBlock(all);
    final answer = await ai.complete(
      messages: [
        {
          'role': 'system',
          'content':
              'You are a rigorous deep-research analyst. Synthesize the evidence into: Summary, Key findings (bullets with [n] refs), Uncertainties, Sources. Never fabricate.',
        },
        {
          'role': 'user',
          'content': 'Deep research:\n\n$topic\n\n[Evidence]:\n$evidence',
        },
      ],
      modelOverride: model,
      maxTokens: 2048,
    );
    return DeepResult(answer: answer, sources: all);
  }

  Future<DeepResult> news(
    String topic, {
    String model = nvidiaModel,
  }) async {
    final queries = ['$topic latest news', '$topic trending 2026'];
    final out = <SearchResult>[];
    for (final q in queries) {
      out.addAll(await _one(q));
    }
    final seen = <String>{};
    final uniq = out.where((r) => seen.add(r.url)).take(10).toList();
    final evidence = WebSearchService.evidenceBlock(uniq);
    final answer = await ai.complete(
      messages: [
        {
          'role': 'system',
          'content':
              'You are a news editor. Summarize current news/trends from evidence with dates when known. Mark unverified claims.',
        },
        {
          'role': 'user',
          'content': 'News briefing:\n\n$topic\n\n[Evidence]:\n$evidence',
        },
      ],
      modelOverride: model,
      maxTokens: 1500,
    );
    return DeepResult(answer: answer, sources: uniq);
  }

  /// X/Twitter posts via site:x.com constrained search.
  Future<DeepResult> xPosts(
    String topic, {
    String model = nvidiaModel,
  }) async {
    final q = '$topic site:x.com';
    var results = await _one(q);
    // Fallback: plain query filtered to x.com/twitter.com domains.
    if (results.isEmpty) {
      final plain = await _one(topic);
      results = plain
          .where(
            (r) =>
                r.domain.contains('x.com') || r.domain.contains('twitter.com'),
          )
          .toList();
    }
    final evidence = WebSearchService.evidenceBlock(results);
    final answer = await ai.complete(
      messages: [
        {
          'role': 'system',
          'content':
              'Summarize what public X/Twitter posts say about the topic from the evidence. Quote handles when present. Clearly mark that this is social chatter, not verified fact.',
        },
        {
          'role': 'user',
          'content': 'X posts on:\n\n$topic\n\n[Evidence]:\n$evidence',
        },
      ],
      modelOverride: model,
      maxTokens: 1200,
    );
    return DeepResult(answer: answer, sources: results);
  }

  Future<DeepResult> factCheck(
    String claim, {
    String model = nvidiaModel,
  }) async {
    final a = await _one('$claim fact check');
    final b = await _one(claim);
    final seen = <String>{};
    final all = [...a, ...b].where((r) => seen.add(r.url)).take(10).toList();
    final evidence = WebSearchService.evidenceBlock(all);
    final answer = await ai.complete(
      messages: [
        {
          'role': 'system',
          'content':
              'You are a fact-checker. Compare sources, note agreements/disagreements, give verdict: TRUE / MOSTLY TRUE / MIXED / MOSTLY FALSE / FALSE / UNVERIFIABLE, with reasons and [n] refs.',
        },
        {
          'role': 'user',
          'content': 'Fact-check:\n\n$claim\n\n[Evidence]:\n$evidence',
        },
      ],
      modelOverride: model,
      maxTokens: 1500,
    );
    return DeepResult(answer: answer, sources: all);
  }

  Future<List<String>> followUps(
    String topic,
    String answer, {
    String model = nvidiaModel,
  }) async {
    try {
      final r = await ai.complete(
        messages: [
          {
            'role': 'system',
            'content':
                'Generate exactly 3 short follow-up research questions. One per line, no numbering or bullets.',
          },
          {
            'role': 'user',
            'content': 'Topic: $topic\n\nAnswer so far:\n$answer',
          },
        ],
        modelOverride: model,
        maxTokens: 150,
      );
      final qs = r
          .split('\n')
          .map((e) => e.replaceAll(RegExp(r'^[\d\-\*\.\s]+'), '').trim())
          .where((e) => e.isNotEmpty)
          .take(3)
          .toList();
      if (qs.length == 3) return qs;
    } catch (_) {}
    return [
      'Latest evidence on $topic?',
      'Primary sources for $topic?',
      'Counter-arguments on $topic?',
    ];
  }

  /// Multi-agent: researcher + analyst + critic fan-out, then synthesize.
  Future<DeepResult> multiAgent(
    String task, {
    String model = nvidiaModel,
  }) async {
    String? lastError;
    Future<String> agent(String role, String prompt) async {
      try {
        return await ai.complete(
          messages: [
            {'role': 'system', 'content': role},
            {'role': 'user', 'content': prompt},
          ],
          modelOverride: model,
          maxTokens: 800,
        );
      } catch (e) {
        lastError = e.toString();
        return '';
      }
    }

    final searchResults = await _one(task);
    final evidence = WebSearchService.evidenceBlock(searchResults);
    final r = await Future.wait([
      agent(
        'You are a researcher. Gather key facts with caution.',
        '$task\n\nEvidence:\n$evidence',
      ),
      agent(
        'You are a business analyst. Focus on practical implications, costs, trade-offs.',
        task,
      ),
      agent(
        'You are a skeptic critic. Find weaknesses, missing evidence, alternative views.',
        task,
      ),
    ]);
    if (r.every((x) => x.trim().isEmpty)) {
      throw NvidiaException(lastError ?? 'All multi-agent calls failed.');
    }
    final synth = await ai.complete(
      messages: [
        {
          'role': 'system',
          'content':
              'Synthesize the three agent views into one balanced answer: Consensus, Differences, Recommendation. Cite uncertainty.',
        },
        {
          'role': 'user',
          'content':
              'Task: $task\n\nResearcher:\n${r[0]}\n\nAnalyst:\n${r[1]}\n\nCritic:\n${r[2]}',
        },
      ],
      modelOverride: model,
      maxTokens: 1800,
    );
    return DeepResult(answer: synth, sources: searchResults);
  }
}

class DeepResult {
  final String answer;
  final List<SearchResult> sources;
  DeepResult({required this.answer, required this.sources});
}
