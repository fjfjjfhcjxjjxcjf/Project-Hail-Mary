import 'dart:convert';

/// Adds footnotes, references, and contextual notes to translated text.
/// Helps readers understand unfamiliar terms, names, and concepts.
class FootnoteService {
  final List<Footnote> _footnotes = [];
  int _counter = 1;

  /// Reset the footnote counter for a new document.
  void reset() {
    _footnotes.clear();
    _counter = 1;
  }

  /// Add a footnote and return its reference number.
  int addFootnote({
    required String text,
    String? details,
    FootnoteType type = FootnoteType.definition,
  }) {
    final number = _counter++;
    _footnotes.add(Footnote(
      number: number,
      text: text,
      details: details,
      type: type,
    ));
    return number;
  }

  /// Add a definition footnote for an unfamiliar term.
  int addDefinition(String term, String definition) {
    return addFootnote(
      text: '$term: $definition',
      type: FootnoteType.definition,
    );
  }

  /// Add a reference footnote for a citation or source.
  int addReference(String reference) {
    return addFootnote(
      text: reference,
      type: FootnoteType.reference,
    );
  }

  /// Add a cultural note for explaining cultural context.
  int addCulturalNote(String note) {
    return addFootnote(
      text: note,
      type: FootnoteType.cultural,
    );
  }

  /// Add a translation note for explaining translation choices.
  int addTranslationNote(String note) {
    return addFootnote(
      text: note,
      type: FootnoteType.translation,
    );
  }

  /// Insert footnote references into text.
  /// Returns the text with [1], [2], etc. markers.
  String insertFootnoteReferences(String text, List<String> terms) {
    String result = text;
    for (final term in terms) {
      final number = addDefinition(term, '');
      result = result.replaceAll(term, '$term[$number]');
    }
    return result;
  }

  /// Generate the footnotes section as formatted text.
  String generateFootnotesSection() {
    if (_footnotes.isEmpty) return '';

    final buffer = StringBuffer();
    buffer.writeln('\n---\n');
    buffer.writeln('Notes:');
    buffer.writeln('');

    for (final footnote in _footnotes) {
      buffer.writeln('[${footnote.number}] ${footnote.text}');
      if (footnote.details != null && footnote.details!.isNotEmpty) {
        buffer.writeln('    ${footnote.details}');
      }
      buffer.writeln('');
    }

    return buffer.toString();
  }

  /// Generate footnotes as HTML.
  String generateFootnotesHtml() {
    if (_footnotes.isEmpty) return '';

    final buffer = StringBuffer();
    buffer.writeln('<div class="footnotes">');
    buffer.writeln('<h3>Notes</h3>');
    buffer.writeln('<ol>');

    for (final footnote in _footnotes) {
      buffer.writeln('<li id="fn-${footnote.number}">');
      buffer.writeln('${footnote.text}');
      if (footnote.details != null && footnote.details!.isNotEmpty) {
        buffer.writeln('<br><em>${footnote.details}</em>');
      }
      buffer.writeln('</li>');
    }

    buffer.writeln('</ol>');
    buffer.writeln('</div>');

    return buffer.toString();
  }

  /// Get all footnotes.
  List<Footnote> get footnotes => List.unmodifiable(_footnotes);

  /// Get the number of footnotes.
  int get count => _footnotes.length;

  /// Export footnotes as JSON.
  String exportAsJson() {
    return jsonEncode(_footnotes.map((f) => f.toJson()).toList());
  }

  /// Import footnotes from JSON.
  void importFromJson(String json) {
    final List<dynamic> data = jsonDecode(json);
    _footnotes.clear();
    _counter = 1;
    
    for (final item in data) {
      _footnotes.add(Footnote.fromJson(item));
      if (item['number'] >= _counter) {
        _counter = item['number'] + 1;
      }
    }
  }
}

/// Types of footnotes.
enum FootnoteType {
  definition,
  reference,
  cultural,
  translation,
}

/// Represents a single footnote.
class Footnote {
  final int number;
  final String text;
  final String? details;
  final FootnoteType type;

  const Footnote({
    required this.number,
    required this.text,
    this.details,
    this.type = FootnoteType.definition,
  });

  Map<String, dynamic> toJson() => {
    'number': number,
    'text': text,
    'details': details,
    'type': type.name,
  };

  factory Footnote.fromJson(Map<String, dynamic> json) => Footnote(
    number: json['number'] as int,
    text: json['text'] as String,
    details: json['details'] as String?,
    type: FootnoteType.values.firstWhere(
      (e) => e.name == json['type'],
      orElse: () => FootnoteType.definition,
    ),
  );
}
