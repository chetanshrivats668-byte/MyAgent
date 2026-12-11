class SearchResult {
  final String title;
  final String url;
  final String snippet;
  final String domain;
  final String? publishedDate;

  const SearchResult({
    required this.title,
    required this.url,
    required this.snippet,
    required this.domain,
    this.publishedDate,
  });

  static String domainOf(String url) {
    try {
      return Uri.parse(url).host.replaceFirst('www.', '');
    } catch (_) {
      return '';
    }
  }
}
