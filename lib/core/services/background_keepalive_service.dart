import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// Bridges Dart background translation execution to Android's native
/// Foreground Service (`TranslationKeepAliveService`) + Partial WakeLock + Ongoing Notification.
class BackgroundKeepAliveService {
  BackgroundKeepAliveService._();

  static const MethodChannel _channel =
      MethodChannel('com.holkimanyus/background_keepalive');

  static bool _permissionAsked = false;

  /// Requests Android 13+ notification permission once (best-effort, non-blocking).
  static Future<void> ensureNotificationPermission() async {
    if (!Platform.isAndroid || _permissionAsked) return;
    _permissionAsked = true;
    try {
      final status = await Permission.notification.status;
      if (!status.isGranted) {
        await Permission.notification.request();
      }
    } catch (e) {
      debugPrint('[KeepAlive] Optional notification permission skip: $e');
    }
  }

  /// Starts or updates the Android Foreground Service, WakeLock, and progress notification.
  static Future<void> startOrUpdate({
    required int percent,
    required int completedBatches,
    required int totalBatches,
    String title = 'Holkimanyus • ترجمه در پس‌زمینه',
  }) async {
    if (!Platform.isAndroid) return;
    final clamped = percent.clamp(0, 100);
    final body = totalBatches > 0
        ? 'در حال ترجمه: $clamped% — بسته $completedBatches از $totalBatches'
        : 'در حال ترجمه: $clamped%';
    try {
      await _channel.invokeMethod<bool>('startOrUpdate', <String, dynamic>{
        'title': title,
        'body': body,
        'progress': clamped,
      });
    } on MissingPluginException {
      // Safe no-op in tests or non-Android hosts
    } catch (e) {
      debugPrint('[KeepAlive] startOrUpdate skip: $e');
    }
  }

  /// Stops the Android Foreground Service, dismisses the ongoing notification, and releases WakeLock.
  static Future<void> stop() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('stop');
    } on MissingPluginException {
      // Safe no-op in tests or non-Android hosts
    } catch (e) {
      debugPrint('[KeepAlive] stop skip: $e');
    }
  }
}
