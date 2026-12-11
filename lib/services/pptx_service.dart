import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';

/// Real .pptx builder (no new deps — uses `archive`).
/// Produces a valid 16:9 PowerPoint: title + bullet shapes per slide,
/// minimal master/layout/theme parts so PowerPoint/Google Slides open it.
class PptxSlide {
  final String title;
  final List<String> bullets;
  PptxSlide({required this.title, required this.bullets});
}

class PptxService {
  /// Parses AI output in the strict slide format:
  ///   SLIDE: Title
  ///   - bullet
  ///   - bullet
  static List<PptxSlide> parseSlides(String raw) {
    var text = raw.replaceAll('```ppt', '').replaceAll('```', '').trim();
    final slides = <PptxSlide>[];
    String? title;
    final bullets = <String>[];
    void flush() {
      if (title != null && title!.trim().isNotEmpty) {
        slides.add(
          PptxSlide(
            title: title!.trim(),
            bullets: bullets
                .map((b) => b.trim())
                .where((b) => b.isNotEmpty)
                .take(8)
                .toList(),
          ),
        );
      }
      title = null;
      bullets.clear();
    }

    for (final line in text.split('\n')) {
      final t = line.trim();
      if (t.isEmpty) continue;
      final m = RegExp(
        r'^slide\s*\d*\s*:\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(t);
      if (m != null) {
        flush();
        title = m.group(1)!;
      } else if (t.startsWith('- ') ||
          t.startsWith('* ') ||
          t.startsWith('• ')) {
        bullets.add(t.substring(2).trim());
      } else if (RegExp(r'^\d+[\.\)]\s+').hasMatch(t)) {
        bullets.add(t.replaceFirst(RegExp(r'^\d+[\.\)]\s+'), '').trim());
      } else if (title == null) {
        title = t;
      } else {
        bullets.add(t);
      }
      if (slides.length >= 15) break;
    }
    flush();
    return slides.take(15).toList();
  }

  static String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  static String _para(String text, {required bool bold, required int size}) {
    return '<a:p><a:r><a:rPr b="${bold ? 1 : 0}" sz="${size * 100}"/>'
        '<a:t>${_esc(text)}</a:t></a:r></a:p>';
  }

  static String _bullet(String text) {
    return '<a:p><a:pPr><a:buChar char="• "/></a:pPr><a:r>'
        '<a:rPr sz="2000"/><a:t>${_esc(text)}</a:t></a:r></a:p>';
  }

  static String _shape(
    int id,
    String name,
    int offX,
    int offY,
    int extCx,
    int extCy,
    String txBody,
  ) {
    return '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="$name"/>'
        '<p:cNvSpPr/><p:nvPr/></p:nvSpPr>'
        '<p:spPr><a:xfrm><a:off x="$offX" y="$offY"/>'
        '<a:ext cx="$extCx" cy="$extCy"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr>'
        '$txBody</p:sp>';
  }

  static String _slideXml(PptxSlide s) {
    final titleTx =
        '<p:txBody><a:bodyPr/><a:lstStyle/>${_para(s.title, bold: true, size: 32)}</p:txBody>';
    final bodyParas = s.bullets.isEmpty
        ? '<a:p/>'
        : s.bullets.map(_bullet).join();
    final contentTx = '<p:txBody><a:bodyPr/><a:lstStyle/>$bodyParas</p:txBody>';
    final shapes =
        _shape(2, 'Title', 914400, 457200, 10363200, 1371600, titleTx) +
        _shape(3, 'Content', 914400, 2286000, 10363200, 3886200, contentTx);
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
        'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">'
        '<p:cSld><p:spTree>'
        '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
        '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/>'
        '<a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
        '$shapes</p:spTree></p:cSld>'
        '<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>';
  }

  static const _contentTypes =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
<Default Extension="xml" ContentType="application/xml"/>
<Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>
<Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>
<Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>
<Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>
<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>
SLIDES
</Types>''';

  static const _rels =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/>
<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>
<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>
</Relationships>''';

  static String _presentationXml(int n) {
    final ids = StringBuffer(
      '<p:sldMasterIdLst>'
      '<p:sldMasterId r:id="rId1"/></p:sldMasterIdLst><p:sldIdLst>',
    );
    for (var i = 0; i < n; i++) {
      ids.write('<p:sldId id="${256 + i}" r:id="rId${i + 2}"/>');
    }
    ids.write('</p:sldIdLst>');
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
        'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">'
        '${ids.toString()}'
        '<p:sldSz cx="12192000" cy="6858000" type="screen16x9"/>'
        '<p:notesSz cx="6858000" cy="9144000"/></p:presentation>';
  }

  static String _presentationRels(int n) {
    final buf = StringBuffer(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="slideMasters/slideMaster1.xml"/>',
    );
    for (var i = 0; i < n; i++) {
      buf.write(
        '<Relationship Id="rId${i + 2}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide${i + 1}.xml"/>',
      );
    }
    buf.write('</Relationships>');
    return buf.toString();
  }

  static const _slideMaster =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sldMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
<p:cSld><p:bg><p:bgPr><a:solidFill><a:srgbClr val="FFFFFF"/></a:solidFill></p:bgPr></p:bg>
<p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>
</p:spTree></p:cSld>
<p:txStyles><p:titleStyle><a:lvl1pPr><a:defRPr sz="4400" b="1"><a:solidFill><a:srgbClr val="111318"/></a:solidFill></a:defRPr></a:lvl1pPr></p:titleStyle>
<p:bodyStyle><a:lvl1pPr><a:defRPr sz="2000"><a:solidFill><a:srgbClr val="333333"/></a:solidFill></a:defRPr></a:lvl1pPr></p:bodyStyle>
<p:otherStyle><a:lvl1pPr><a:defRPr sz="1800"/></a:lvl1pPr></p:otherStyle></p:txStyles>
</p:sldMaster>''';

  static const _slideMasterRels =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>
<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="../theme/theme1.xml"/>
</Relationships>''';

  static const _slideLayout =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sldLayout xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" type="txTx" preserve="1">
<p:cSld name="Title and Content"><p:spTree>
<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>
</p:spTree></p:cSld>
<p:clrMapOvr><a:overrideClrMapping accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" bg1="lt1" bg2="lt2" tx1="dk1" tx2="dk2" folHlink="folHlink" hlink="hlink"/></p:clrMapOvr>
</p:sldLayout>''';

  static const _slideLayoutRels =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="../slideMasters/slideMaster1.xml"/>
</Relationships>''';

  static String _slideRels() =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>'
      '</Relationships>';

  static const _theme =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="Mybot">
<a:themeElements><a:clrScheme name="Mybot">
<a:dk1><a:srgbClr val="111318"/></a:dk1><a:lt1><a:srgbClr val="FFFFFF"/></a:lt1>
<a:dk2><a:srgbClr val="1F3864"/></a:dk2><a:lt2><a:srgbClr val="EEECE1"/></a:lt2>
<a:accent1><a:srgbClr val="7C4DFF"/></a:accent1><a:accent2><a:srgbClr val="3B82F6"/></a:accent2>
<a:accent3><a:srgbClr val="22C55E"/></a:accent3><a:accent4><a:srgbClr val="F97316"/></a:accent4>
<a:accent5><a:srgbClr val="EC4899"/></a:accent5><a:accent6><a:srgbClr val="14B8A6"/></a:accent6>
<a:hlink><a:srgbClr val="0563C1"/></a:hlink><a:folHlink><a:srgbClr val="954F72"/></a:folHlink>
</a:clrScheme>
<a:fmtScheme name="Mybot"><a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:fillStyleLst>
<a:lnStyleLst><a:ln><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst>
<a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst>
<a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:bgFillStyleLst>
</a:fmtScheme></a:themeElements></a:theme>''';

  static String _coreProps(String title) =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" '
      'xmlns:dc="http://purl.org/dc/elements/1.1/">'
      '<dc:title>${_esc(title)}</dc:title>'
      '<cp:creator>Mybot</cp:creator></cp:coreProperties>';

  static const _appProps =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties">
<Application>Mybot</Application></Properties>''';

  /// Builds a complete .pptx file. Throws when [slides] is empty.
  static Uint8List build(String title, List<PptxSlide> slides) {
    if (slides.isEmpty) {
      throw ArgumentError('At least one slide is required.');
    }
    final capped = slides.take(15).toList();
    final slideOverrides = StringBuffer();
    for (var i = 0; i < capped.length; i++) {
      slideOverrides.writeln(
        '<Override PartName="/ppt/slides/slide${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>',
      );
    }
    final archive = Archive();
    void add(String name, String content) {
      final bytes = Uint8List.fromList(utf8.encode(content));
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    add(
      '[Content_Types].xml',
      _contentTypes.replaceFirst('SLIDES\n', slideOverrides.toString()),
    );
    add('_rels/.rels', _rels);
    add('docProps/core.xml', _coreProps(title));
    add('docProps/app.xml', _appProps);
    add('ppt/presentation.xml', _presentationXml(capped.length));
    add('ppt/_rels/presentation.xml.rels', _presentationRels(capped.length));
    add('ppt/slideMasters/slideMaster1.xml', _slideMaster);
    add('ppt/slideMasters/_rels/slideMaster1.xml.rels', _slideMasterRels);
    add('ppt/slideLayouts/slideLayout1.xml', _slideLayout);
    add('ppt/slideLayouts/_rels/slideLayout1.xml.rels', _slideLayoutRels);
    add('ppt/theme/theme1.xml', _theme);
    for (var i = 0; i < capped.length; i++) {
      add('ppt/slides/slide${i + 1}.xml', _slideXml(capped[i]));
      add('ppt/slides/_rels/slide${i + 1}.xml.rels', _slideRels());
    }
    final out = ZipEncoder().encode(archive);
    return Uint8List.fromList(out);
  }
}
