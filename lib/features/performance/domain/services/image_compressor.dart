import 'dart:typed_data';
import 'package:image/image.dart';
import 'package:logger/logger.dart';

/// Service for compressing images to optimize memory usage
class ImageCompressor {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Compress image bytes to target size
  Future<Uint8List> compress(
    Uint8List bytes, {
    int maxWidth = 1920,
    int maxHeight = 1920,
    double quality = 0.8,
  }) async {
    try {
      // Decode image
      final image = decodeImage(bytes);
      if (image == null) {
        _logger.w('Failed to decode image');
        return bytes;
      }

      // Resize if needed
      int width = image.width;
      int height = image.height;

      if (width > maxWidth || height > maxHeight) {
        final ratio = (maxWidth / width).clamp(0.0, 1.0);
        final ratioHeight = (maxHeight / height).clamp(0.0, 1.0);
        final scale = ratio < ratioHeight ? ratio : ratioHeight;

        width = (width * scale).toInt();
        height = (height * scale).toInt();
      }

      // Resize image
      final resized = resize(image, width: width, height: height);
      
      // Encode as JPEG with quality
      final compressed = encodeJpg(resized, quality: (quality * 100).toInt());
      
      if (compressed == null) {
        return bytes;
      }

      _logger.i('Compressed image: ${bytes.length} → ${compressed.length} bytes');
      return compressed;
    } catch (e) {
      _logger.e('Image compression error: $e');
      return bytes;
    }
  }

  /// Compress image with target file size
  Future<Uint8List> compressToSize(
    Uint8List bytes, {
    int targetSizeKB = 500,
  }) async {
    var currentBytes = bytes;
    double quality = 0.9;
    
    final targetSize = targetSizeKB * 1024;
    
    // Iteratively reduce quality until target size is reached
    for (int i = 0; i < 5; i++) {
      if (currentBytes.length <= targetSize) break;
      
      currentBytes = await compress(
        currentBytes,
        quality: quality,
      );
      
      quality -= 0.15;
      if (quality < 0.3) break;
    }
    
    return currentBytes;
  }

  /// Get image dimensions without full decode
  Future<(int, int)> getDimensions(Uint8List bytes) async {
    try {
      final image = decodeImage(bytes);
      if (image == null) return (0, 0);
      return (image.width, image.height);
    } catch (e) {
      _logger.e('Failed to get image dimensions: $e');
      return (0, 0);
    }
  }

  /// Check if image needs compression
  bool needsCompression(Uint8List bytes, {int maxSizeKB = 1024}) {
    return bytes.length > maxSizeKB * 1024;
  }

  /// Get compression ratio
  double getCompressionRatio(Uint8List original, Uint8List compressed) {
    if (original.isEmpty) return 0.0;
    return 1 - (compressed.length / original.length);
  }
}

/// Image cache to avoid re-compression
class ImageCache {
  static final ImageCache _instance = ImageCache._internal();
  final Map<String, Uint8List> _cache = {};
  final Map<String, DateTime> _timestamps = {};
  static const Duration _cacheValidity = Duration(hours: 24);

  factory ImageCache() => _instance;

  ImageCache._internal();

  Uint8List? get(String key) {
    final cachedAt = _timestamps[key];
    if (cachedAt == null) return null;
    
    if (DateTime.now().difference(cachedAt) > _cacheValidity) {
      _cache.remove(key);
      _timestamps.remove(key);
      return null;
    }
    
    return _cache[key];
  }

  void put(String key, Uint8List value) {
    _cache[key] = value;
    _timestamps[key] = DateTime.now();
    
    // Evict old entries if cache is too large
    if (_cache.length > 100) {
      _evictOldEntries();
    }
  }

  void clear() {
    _cache.clear();
    _timestamps.clear();
  }

  void _evictOldEntries() {
    final sorted = _timestamps.entries
        .toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    
    // Remove oldest 50%
    for (int i = 0; i < sorted.length ~/ 2; i++) {
      _cache.remove(sorted[i].key);
      _timestamps.remove(sorted[i].key);
    }
  }
}
