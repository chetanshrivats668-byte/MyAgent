import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../services/pptx_service.dart';

/// Minimal CSV parser (quotes-aware) for sheet previews. Test-covered.
List<List<String>> parseCsvRows(String csv) {
  final rows = <List<String>>[];
  for (final rawLine in csv.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    final cells = <String>[];
    final buf = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == ',' && !inQuotes) {
        cells.add(buf.toString().trim());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    cells.add(buf.toString().trim());
    rows.add(cells);
  }
  return rows;
}

enum PreviewKind { pptx, html, csv }

/// In-app preview for generated artifacts (decks, pages, sheets):
/// rendered content + title bar with Share + tap-for-fullscreen.
/// "Everything works right now, no setup."
class PreviewScreen extends StatefulWidget {
  final PreviewKind kind;
  final String title;
  final String filePath;
  final List<PptxSlide> slides;
  final String html;
  final List<List<String>> rows;

  const PreviewScreen.pptx({
    super.key,
    required this.title,
    required this.filePath,
    required this.slides,
  }) : kind = PreviewKind.pptx,
       html = '',
       rows = const [];

  const PreviewScreen.html({
    super.key,
    required this.title,
    required this.filePath,
    required this.html,
  }) : kind = PreviewKind.html,
       slides = const [],
       rows = const [];

  const PreviewScreen.csv({
    super.key,
    required this.title,
    required this.filePath,
    required this.rows,
  }) : kind = PreviewKind.csv,
       slides = const [],
       html = '';

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  bool _fs = false;
  int _page = 0;
  WebViewController? _web;
  final _pageCtrl = PageController();

  @override
  void initState() {
    super.initState();
    if (widget.kind == PreviewKind.html) {
      _web = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..loadHtmlString(widget.html);
    }
  }

  Future<void> _share() async {
    try {
      await SharePlus.instance.share(
        ShareParams(files: [XFile(widget.filePath)], text: widget.title),
      );
    } catch (_) {}
  }

  String get _subtitle {
    switch (widget.kind) {
      case PreviewKind.pptx:
        return '${widget.slides.length} slides • ${_page + 1}/${widget.slides.length}';
      case PreviewKind.html:
        return 'Live page';
      case PreviewKind.csv:
        return '${widget.rows.length} rows';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: _fs
          ? null
          : AppBar(
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    _subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.secondary,
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.share),
                  tooltip: 'Share',
                  onPressed: _share,
                ),
              ],
            ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _fs = !_fs),
                child: Container(
                  margin: _fs
                      ? EdgeInsets.zero
                      : const EdgeInsets.fromLTRB(12, 4, 12, 8),
                  decoration: _fs
                      ? null
                      : BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF2A2E3A)
                                : const Color(0xFFE2E5EA),
                          ),
                        ),
                  clipBehavior: Clip.antiAlias,
                  child: _body(),
                ),
              ),
            ),
            if (!_fs)
              Container(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF161922) : Colors.black,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _share,
                      icon: const Icon(
                        Icons.send,
                        color: Colors.white,
                        size: 18,
                      ),
                      label: const Text(
                        'Share',
                        style: TextStyle(color: Colors.white, fontSize: 16),
                      ),
                    ),
                  ],
                ),
              ),
            if (!_fs)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                child: Text(
                  'Tap preview for full screen. Everything works right now, no setup.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.secondary,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    switch (widget.kind) {
      case PreviewKind.pptx:
        return Stack(
          children: [
            PageView.builder(
              controller: _pageCtrl,
              itemCount: widget.slides.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (_, i) => _slideCard(widget.slides[i], i),
            ),
            Positioned(
              right: 12,
              bottom: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${_page + 1}/${widget.slides.length}',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ),
          ],
        );
      case PreviewKind.html:
        if (_web == null) {
          return const Center(child: Text('Preview unavailable.'));
        }
        return WebViewWidget(controller: _web!);
      case PreviewKind.csv:
        final shown = widget.rows.take(200).toList();
        if (shown.isEmpty) return const Center(child: Text('Empty sheet.'));
        return Scrollbar(
          child: SingleChildScrollView(
            scrollDirection: Axis.vertical,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowColor: WidgetStatePropertyAll(
                  Theme.of(context).cardColor,
                ),
                columns: [
                  for (final h in shown.first)
                    DataColumn(
                      label: Text(
                        h,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
                rows: [
                  for (final r in shown.skip(1))
                    DataRow(
                      cells: [
                        for (var i = 0; i < shown.first.length; i++)
                          DataCell(Text(i < r.length ? r[i] : '')),
                      ],
                    ),
                ],
              ),
            ),
          ),
        );
    }
  }

  Widget _slideCard(PptxSlide s, int i) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Slide ${i + 1}',
            style: const TextStyle(color: Colors.grey, fontSize: 12),
          ),
          const SizedBox(height: 6),
          Text(
            s.title,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView(
              children: [
                for (final b in s.bullets)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '•  ',
                          style: TextStyle(fontSize: 16, color: Colors.black87),
                        ),
                        Expanded(
                          child: Text(
                            b,
                            style: const TextStyle(
                              fontSize: 15,
                              color: Colors.black87,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
