import 'package:logger/logger.dart';

/// Export profile presets.
class ExportProfile {
  final String id;
  final String name;
  final String description;
  final String format; // 'epub', 'pdf', 'mobi', 'txt', 'html'
  final Map<String, dynamic> settings;

  const ExportProfile({
    required this.id,
    required this.name,
    this.description = '',
    required this.format,
    this.settings = const {},
  });
}

/// Export Profiles Service.
/// Manages export presets for different platforms.
class ExportProfilesService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final Map<String, ExportProfile> _profiles = {};

  /// Initialize with built-in profiles.
  void initializeBuiltins() {
    _profiles['kindle'] = const ExportProfile(
      id: 'kindle',
      name: 'Kindle',
      description: 'Amazon Kindle compatible EPUB',
      format: 'epub',
      settings: {'maxWidth': 1200, 'fontSize': 16, 'fontFamily': 'Bookerly'},
    );

    _profiles['kobo'] = const ExportProfile(
      id: 'kobo',
      name: 'Kobo',
      description: 'Kobo eReader compatible EPUB',
      format: 'epub',
      settings: {'maxWidth': 1080, 'fontSize': 16, 'fontFamily': 'Georgia'},
    );

    _profiles['pdf'] = const ExportProfile(
      id: 'pdf',
      name: 'PDF',
      description: 'Standard PDF export',
      format: 'pdf',
      settings: {'pageSize': 'A4', 'margins': [72, 72, 72, 72]},
    );

    _profiles['mobile'] = const ExportProfile(
      id: 'mobile',
      name: 'Mobile Reading',
      description: 'Optimized for mobile reading',
      format: 'epub',
      settings: {'maxWidth': 800, 'fontSize': 18, 'lineHeight': 1.6},
    );

    _profiles['manga'] = const ExportProfile(
      id: 'manga',
      name: 'Manga Reader',
      description: 'Manga/comic CBZ export',
      format: 'cbz',
      settings: {'rightToLeft': true, 'doublePageSpread': false},
    );

    _profiles['web'] = const ExportProfile(
      id: 'web',
      name: 'Web',
      description: 'HTML web export',
      format: 'html',
      settings: {'responsive': true, 'darkMode': true},
    );
  }

  /// Add a custom profile.
  void addProfile(ExportProfile profile) {
    _profiles[profile.id] = profile;
  }

  /// Get a profile by ID.
  ExportProfile? getProfile(String id) => _profiles[id];

  /// Get all profiles.
  List<ExportProfile> get profiles => _profiles.values.toList();

  /// Get profiles by format.
  List<ExportProfile> getProfilesByFormat(String format) {
    return _profiles.values.where((p) => p.format == format).toList();
  }

  /// Delete a custom profile.
  bool deleteProfile(String id) {
    final profile = _profiles[id];
    if (profile != null && !_isBuiltin(id)) {
      _profiles.remove(id);
      return true;
    }
    return false;
  }

  bool _isBuiltin(String id) {
    return ['kindle', 'kobo', 'pdf', 'mobile', 'manga', 'web'].contains(id);
  }
}
