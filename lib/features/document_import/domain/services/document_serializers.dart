import 'dart:convert';

import '../entities/document_element.dart';

/// Base serializer interface for document export.
/// Inspired by Docling's serializer pattern.
abstract class DocumentSerializer {
  /// Serialize a DocumentLayout to a string.
  String serialize(DocumentLayout layout, {SerializerParams? params});

  /// File extension for this format.
  String get fileExtension;
}

/// Parameters for serialization.
class SerializerParams {
  final bool includeImages;
  final bool includePositions;
  final bool includeMetadata;
  final String imageMode; // 'base64', 'placeholder', 'skip'

  const SerializerParams({
    this.includeImages = false,
    this.includePositions = false,
    this.includeMetadata = true,
    this.imageMode = 'placeholder',
  });
}

// ═══════════════════════════════════════════════════════════════════
// JSON Serializer
// ═══════════════════════════════════════════════════════════════════

/// JSON serializer — exports document as structured JSON.
/// Equivalent to Docling's JSON export with model_dump().
class JsonSerializer implements DocumentSerializer {
  @override
  String get fileExtension => '.json';

  @override
  String serialize(DocumentLayout layout, {SerializerParams? params}) {
    final p = params ?? const SerializerParams();
    final doc = _serializeLayout(layout, p);
    return const JsonEncoder.withIndent('  ').convert(doc);
  }

  Map<String, dynamic> _serializeLayout(
    DocumentLayout layout,
    SerializerParams params,
  ) {
    return {
      'version': '1.0',
      'format': 'holkimanyus',
      'metadata': {
        if (params.includeMetadata) ...{
          'title': layout.title,
          'author': layout.author,
          'sourceFormat': layout.sourceFormat,
          'totalPages': layout.pages.length,
          'defaultDirection': layout.defaultDirection,
        },
      },
      'pages': layout.pages
          .map((page) => _serializePage(page, params))
          .toList(),
    };
  }

  Map<String, dynamic> _serializePage(
    PageLayout page,
    SerializerParams params,
  ) {
    return {
      'pageNumber': page.pageNumber,
      'width': page.pageWidth,
      'height': page.pageHeight,
      'elements': page.elements
          .map((e) => _serializeElement(e, params))
          .toList(),
    };
  }

  Map<String, dynamic> _serializeElement(
    DocumentElement element,
    SerializerParams params,
  ) {
    final base = <String, dynamic>{
      'type': element.runtimeType.toString(),
      'label': element.label.name,
      'contentLayer': element.contentLayer.name,
      'selfRef': element.selfRef,
      'readingOrder': element.readingOrder,
    };

    if (params.includePositions) {
      base['position'] = {
        'x': element.x,
        'y': element.y,
        'width': element.width,
        'height': element.height,
      };
    }

    if (element is TextBlock) {
      base['text'] = element.text;
      if (element.orig != null) base['orig'] = element.orig;
      base['formatting'] = {
        'fontSize': element.fontSize,
        'fontWeight': element.fontWeight,
        'fontStyle': element.fontStyle,
        'fontFamily': element.fontFamily,
        'color': element.color,
      };
      base['language'] = element.language;
    } else if (element is ImageBlock) {
      if (params.imageMode == 'base64') {
        base['imageBytes'] = base64Encode(element.imageBytes);
      } else {
        base['imageBytes'] = '<base64 omitted>';
      }
      base['mimeType'] = element.mimeType;
      base['altText'] = element.altText;
    } else if (element is TableBlock) {
      base['rows'] = element.rows;
      if (element.cellPositions.isNotEmpty) {
        base['cellPositions'] = element.cellPositions
            .map(
              (c) => {
                'row': c.row,
                'col': c.col,
                'bbox': {
                  'left': c.bbox.left,
                  'top': c.bbox.top,
                  'width': c.bbox.width,
                  'height': c.bbox.height,
                },
              },
            )
            .toList();
      }
    }

    return base;
  }
}

// ═══════════════════════════════════════════════════════════════════
// HTML Serializer
// ═══════════════════════════════════════════════════════════════════

/// HTML serializer — exports document as semantic HTML.
/// Equivalent to Docling's HTML export.
class HtmlSerializer implements DocumentSerializer {
  @override
  String get fileExtension => '.html';

  @override
  String serialize(DocumentLayout layout, {SerializerParams? params}) {
    final p = params ?? const SerializerParams();
    final buffer = StringBuffer();

    buffer.writeln('<!DOCTYPE html>');
    buffer.writeln('<html lang="en">');
    buffer.writeln('<head>');
    buffer.writeln('<meta charset="UTF-8">');
    buffer.writeln(
      '<meta name="viewport" content="width=device-width, initial-scale=1.0">',
    );
    buffer.writeln('<title>${_escapeHtml(layout.title)}</title>');
    buffer.writeln(_buildStyles());
    buffer.writeln('</head>');
    buffer.writeln('<body>');

    if (p.includeMetadata) {
      buffer.writeln('<header class="doc-header">');
      buffer.writeln('  <h1>${_escapeHtml(layout.title)}</h1>');
      if (layout.author.isNotEmpty) {
        buffer.writeln('  <p class="author">${_escapeHtml(layout.author)}</p>');
      }
      buffer.writeln('</header>');
    }

    for (final page in layout.pages) {
      buffer.writeln('<section class="page" data-page="${page.pageNumber}">');
      buffer.writeln(_serializePage(page, p));
      buffer.writeln('</section>');
    }

    buffer.writeln('</body>');
    buffer.writeln('</html>');
    return buffer.toString();
  }

  String _serializePage(PageLayout page, SerializerParams params) {
    final buffer = StringBuffer();

    // Sort by reading order
    final sorted = List<DocumentElement>.from(page.elements);
    sorted.sort((a, b) => a.readingOrder.compareTo(b.readingOrder));

    for (final element in sorted) {
      buffer.writeln(_serializeElement(element, params));
    }

    return buffer.toString();
  }

  String _serializeElement(DocumentElement element, SerializerParams params) {
    if (element is TextBlock) {
      final tag = _getTagForLabel(element.label);
      final attrs = _buildAttrs(element);
      final text = _escapeHtml(element.text);

      if (tag == 'p') {
        return '<p$attrs>$text</p>';
      } else if (tag.startsWith('h')) {
        return '<$tag$attrs>$text</$tag>';
      } else if (tag == 'li') {
        return '<li$attrs>$text</li>';
      } else if (tag == 'pre') {
        return '<pre$attrs><code>$text</code></pre>';
      } else if (tag == 'figcaption') {
        return '<figcaption$attrs>$text</figcaption>';
      } else {
        return '<p$attrs>$text</p>';
      }
    } else if (element is ImageBlock) {
      final src = params.imageMode == 'base64'
          ? 'data:${element.mimeType};base64,${base64Encode(element.imageBytes)}'
          : '';
      return '<figure>'
          '<img src="$src" alt="${_escapeHtml(element.altText)}" '
          'width="${element.width.toInt()}" height="${element.height.toInt()}">'
          '</figure>';
    } else if (element is TableBlock) {
      return _serializeTable(element);
    }

    return '';
  }

  String _serializeTable(TableBlock table) {
    final buffer = StringBuffer();
    buffer.writeln('<table>');

    for (int i = 0; i < table.rows.length; i++) {
      buffer.writeln('<tr>');
      for (final cell in table.rows[i]) {
        final tag = i == 0 ? 'th' : 'td';
        buffer.writeln('<$tag>${_escapeHtml(cell)}</$tag>');
      }
      buffer.writeln('</tr>');
    }

    buffer.writeln('</table>');
    return buffer.toString();
  }

  String _getTagForLabel(DocItemLabel label) {
    switch (label) {
      case DocItemLabel.title:
        return 'h1';
      case DocItemLabel.sectionHeader:
        return 'h2';
      case DocItemLabel.subtitle:
        return 'h3';
      case DocItemLabel.listItem:
        return 'li';
      case DocItemLabel.code:
        return 'pre';
      case DocItemLabel.caption:
        return 'figcaption';
      case DocItemLabel.footnote:
        return 'small';
      default:
        return 'p';
    }
  }

  String _buildAttrs(TextBlock block) {
    final attrs = <String>[];
    if (block.selfRef.isNotEmpty)
      attrs.add('id="${block.selfRef.replaceAll('#/', '')}"');
    if (block.readingOrder > 0)
      attrs.add('data-reading-order="${block.readingOrder}"');
    if (block.fontWeight == 'bold') attrs.add('class="bold"');
    if (block.fontStyle == 'italic') attrs.add('class="italic"');
    return attrs.isEmpty ? '' : ' ${attrs.join(' ')}';
  }

  String _buildStyles() {
    return '''<style>
  body { font-family: serif; max-width: 800px; margin: 0 auto; padding: 20px; line-height: 1.6; }
  .doc-header { text-align: center; margin-bottom: 2em; border-bottom: 2px solid #333; padding-bottom: 1em; }
  .doc-header h1 { margin: 0; }
  .author { color: #666; font-style: italic; }
  .page { margin-bottom: 2em; padding-bottom: 1em; border-bottom: 1px solid #ddd; }
  .bold { font-weight: bold; }
  .italic { font-style: italic; }
  img { max-width: 100%; height: auto; }
  table { border-collapse: collapse; width: 100%; margin: 1em 0; }
  th, td { border: 1px solid #ccc; padding: 8px; text-align: left; }
  th { background: #f5f5f5; font-weight: bold; }
  pre { background: #f5f5f5; padding: 12px; overflow-x: auto; font-family: monospace; }
  small { font-size: 0.85em; color: #666; }
</style>''';
  }

  String _escapeHtml(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;');
  }
}

// ═══════════════════════════════════════════════════════════════════
// Markdown Serializer
// ═══════════════════════════════════════════════════════════════════

/// Markdown serializer — exports document as Markdown.
/// Equivalent to Docling's Markdown export.
class MarkdownSerializer implements DocumentSerializer {
  @override
  String get fileExtension => '.md';

  @override
  String serialize(DocumentLayout layout, {SerializerParams? params}) {
    final buffer = StringBuffer();
    final p = params ?? const SerializerParams();

    if (p.includeMetadata) {
      if (layout.title.isNotEmpty) buffer.writeln('# ${layout.title}');
      if (layout.author.isNotEmpty) buffer.writeln('*By ${layout.author}*');
      buffer.writeln('');
    }

    for (final page in layout.pages) {
      if (layout.pages.length > 1) {
        buffer.writeln('---');
        buffer.writeln('');
      }

      // Sort by reading order
      final sorted = List<DocumentElement>.from(page.elements);
      sorted.sort((a, b) => a.readingOrder.compareTo(b.readingOrder));

      for (final element in sorted) {
        buffer.writeln(_serializeElement(element));
      }
    }

    return buffer.toString();
  }

  String _serializeElement(DocumentElement element) {
    if (element is TextBlock) {
      return _serializeText(element);
    } else if (element is ImageBlock) {
      return '![${element.altText}](${element.selfRef})';
    } else if (element is TableBlock) {
      return _serializeTable(element);
    }
    return '';
  }

  String _serializeText(TextBlock block) {
    final text = block.text.trim();
    if (text.isEmpty) return '';

    switch (block.label) {
      case DocItemLabel.title:
        return '# $text\n';
      case DocItemLabel.sectionHeader:
        return '## $text\n';
      case DocItemLabel.subtitle:
        return '### $text\n';
      case DocItemLabel.listItem:
        return '- $text\n';
      case DocItemLabel.code:
        return '```\n$text\n```\n';
      case DocItemLabel.footnote:
        return '>$text\n';
      default:
        return '$text\n';
    }
  }

  String _serializeTable(TableBlock table) {
    final buffer = StringBuffer();
    if (table.rows.isEmpty) return '';

    // Header row
    buffer.writeln('| ${table.rows.first.join(' | ')} |');
    buffer.writeln('| ${table.rows.first.map((_) => '---').join(' | ')} |');

    // Data rows
    for (int i = 1; i < table.rows.length; i++) {
      buffer.writeln('| ${table.rows[i].join(' | ')} |');
    }

    buffer.writeln('');
    return buffer.toString();
  }
}

// ═══════════════════════════════════════════════════════════════════
// Serializer Registry
// ═══════════════════════════════════════════════════════════════════

/// Get a serializer by format name.
DocumentSerializer getSerializer(String format) {
  switch (format.toLowerCase()) {
    case 'json':
      return JsonSerializer();
    case 'html':
      return HtmlSerializer();
    case 'markdown':
    case 'md':
      return MarkdownSerializer();
    default:
      throw UnsupportedError('Unsupported format: $format');
  }
}

/// Get all available export formats.
List<String> get availableFormats => ['json', 'html', 'markdown'];
