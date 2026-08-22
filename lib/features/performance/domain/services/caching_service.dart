import 'dart:async';
import 'package:logger/logger.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';

/// Service for caching translation results to avoid redundant API calls
class CachingService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  
  static const String _cacheDirName = 'translation_cache';
  static const Duration _defaultTTL = Duration(hours: 24);
  
  final Map<String, _CacheEntry> _memoryCache = {};
  Directory? _cacheDirectory;

  /// Initialize cache
  Future<void> init() async {
    try {
      final appDir = await getApplicationCacheDirectory();
      _cacheDirectory = Directory('${appDir.path}/$_cacheDirName');
      await _cacheDirectory!.create(recursive: true);
      _logger.i('Cache initialized at ${_cacheDirectory!.path}');
    } catch (e) {
      _logger.e('Failed to initialize cache: $e');
    }
  }

  /// Generate cache key from translation parameters
  String _generateKey({
    required String text,
    required String sourceLang,
    required String targetLang,
    required String providerId,
  }) {
    final data = '$text|$sourceLang|$targetLang|$providerId';
    final bytes = utf8.encode(data);
    final digest = md5.convert(bytes);
    return digest.toString();
  }

  /// Get cached result
  Future<String?> getCached({
    required String text,
    required String sourceLang,
    required String targetLang,
    required String providerId,
    Duration? ttl,
  }) async {
    final key = _generateKey(
      text: text,
      sourceLang: sourceLang,
      targetLang: targetLang,
      providerId: providerId,
    );

    // Check memory cache first
    final memoryEntry = _memoryCache[key];
    if (memoryEntry != null && !memoryEntry.isExpired) {
      _logger.d('Cache hit (memory): $key');
      return memoryEntry.value;
    }

    // Check disk cache
    if (_cacheDirectory != null) {
      final file = File('${_cacheDirectory!.path}/$key.json');
      if (await file.exists()) {
        try {
          final content = await file.readAsString();
          final data = jsonDecode(content) as Map<String, dynamic>;
          final entry = _CacheEntry.fromJson(data);
          
          if (!entry.isExpired) {
            // Restore to memory cache
            _memoryCache[key] = entry;
            _logger.d('Cache hit (disk): $key');
            return entry.value;
          } else {
            await file.delete();
            _memoryCache.remove(key);
          }
        } catch (e) {
          _logger.e('Failed to read cache: $e');
        }
      }
    }

    _logger.d('Cache miss: $key');
    return null;
  }

  /// Cache a translation result
  Future<void> cache({
    required String text,
    required String sourceLang,
    required String targetLang,
    required String providerId,
    required String translatedText,
    Duration? ttl,
  }) async {
    final key = _generateKey(
      text: text,
      sourceLang: sourceLang,
      targetLang: targetLang,
      providerId: providerId,
    );

    final entry = _CacheEntry(
      key: key,
      value: translatedText,
      createdAt: DateTime.now(),
      ttl: ttl ?? _defaultTTL,
    );

    // Save to memory
    _memoryCache[key] = entry;

    // Save to disk
    if (_cacheDirectory != null) {
      try {
        final file = File('${_cacheDirectory!.path}/$key.json');
        await file.writeAsString(jsonEncode(entry.toJson()));
        _logger.d('Cached translation: ${key.substring(0, 8)}...');
      } catch (e) {
        _logger.e('Failed to save cache: $e');
      }
    }

    // Clean up old entries
    _evictExpiredEntries();
  }

  /// Clear all caches
  Future<void> clear() async {
    _memoryCache.clear();
    if (_cacheDirectory != null) {
      try {
        await _cacheDirectory!.delete(recursive: true);
        await _cacheDirectory!.create(recursive: true);
        _logger.i('Cache cleared');
      } catch (e) {
        _logger.e('Failed to clear cache: $e');
      }
    }
  }

  /// Clear expired entries
  void _evictExpiredEntries() {
    final now = DateTime.now();
    _memoryCache.removeWhere((key, entry) => entry.isExpired);
  }

  /// Get cache statistics
  Map<String, dynamic> getStats() {
    final diskSize = _cacheDirectory != null 
        ? _calculateDirectorySize(_cacheDirectory!)
        : 0;
    
    return {
      'memoryEntries': _memoryCache.length,
      'diskSizeBytes': diskSize,
      'diskSizeMB': (diskSize / (1024 * 1024)).toStringAsFixed(2),
    };
  }

  int _calculateDirectorySize(Directory dir) {
    int size = 0;
    try {
      dir.listSync().forEach((entity) {
        if (entity is File) {
          size += entity.lengthSync();
        }
      });
    } catch (e) {
      // Ignore errors
    }
    return size;
  }
}

/// Cache entry
class _CacheEntry {
  final String key;
  final String value;
  final DateTime createdAt;
  final Duration ttl;

  _CacheEntry({
    required this.key,
    required this.value,
    required this.createdAt,
    required this.ttl,
  });

  bool get isExpired => DateTime.now().difference(createdAt) > ttl;

  Map<String, dynamic> toJson() {
    return {
      'key': key,
      'value': value,
      'createdAt': createdAt.toIso8601String(),
      'ttlSeconds': ttl.inSeconds,
    };
  }

  factory _CacheEntry.fromJson(Map<String, dynamic> json) {
    return _CacheEntry(
      key: json['key'] as String,
      value: json['value'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      ttl: Duration(seconds: json['ttlSeconds'] as int),
    );
  }
}
