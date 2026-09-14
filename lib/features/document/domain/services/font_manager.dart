import 'dart:convert';

/// Font metadata.
class FontInfo {
  final String family;
  final String style;
  final String weight;
  final List<String> languages;
  final String? path;

  const FontInfo({
    required this.family,
    this.style = 'normal',
    this.weight = '400',
    this.languages = const [],
    this.path,
  });
}

/// Manages fonts for document reconstruction.
class FontManager {
  final Map<String, FontInfo> _fonts = {};
  final Map<String, String> _languageToFont = {};

  FontManager() {
    _registerDefaults();
  }

  void _registerDefaults() {
    registerFont(
      const FontInfo(
        family: 'Noto Sans',
        languages: ['en', 'fr', 'de', 'es', 'it', 'pt'],
      ),
    );
    registerFont(const FontInfo(family: 'Noto Sans Arabic', languages: ['ar']));
    registerFont(const FontInfo(family: 'Vazirmatn', languages: ['fa']));
    registerFont(const FontInfo(family: 'Noto Sans Hebrew', languages: ['he']));
    registerFont(
      const FontInfo(
        family: 'Noto Sans Devanagari',
        languages: ['hi', 'mr', 'ne'],
      ),
    );
    registerFont(const FontInfo(family: 'Noto Sans JP', languages: ['ja']));
    registerFont(
      const FontInfo(family: 'Noto Sans SC', languages: ['zh', 'zh-CN']),
    );
    registerFont(const FontInfo(family: 'Noto Sans TC', languages: ['zh-TW']));
    registerFont(const FontInfo(family: 'Noto Sans KR', languages: ['ko']));
    registerFont(const FontInfo(family: 'Noto Sans Thai', languages: ['th']));
    registerFont(
      const FontInfo(family: 'Noto Sans Bengali', languages: ['bn']),
    );
    registerFont(const FontInfo(family: 'Noto Sans Tamil', languages: ['ta']));
  }

  void registerFont(FontInfo font) {
    _fonts[font.family] = font;
    for (final lang in font.languages) {
      _languageToFont[lang] = font.family;
    }
  }

  /// Get best font for a language.
  String getFontForLanguage(String languageCode) {
    final code = languageCode.toLowerCase().split('-').first;
    return _languageToFont[code] ?? 'Noto Sans';
  }

  /// Get font info by family name.
  FontInfo? getFont(String family) => _fonts[family];

  /// List all registered fonts.
  List<FontInfo> get allFonts => _fonts.values.toList();

  /// Load custom font from file path.
  void loadCustomFont(String path) {
    final family = path.split('/').last.split('.').first;
    registerFont(FontInfo(family: family, path: path, languages: []));
  }

  /// Export font configuration as JSON.
  String exportConfig() {
    return jsonEncode({
      'fonts': _fonts.values
          .map(
            (f) => {
              'family': f.family,
              'style': f.style,
              'weight': f.weight,
              'languages': f.languages,
            },
          )
          .toList(),
    });
  }
}
