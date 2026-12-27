import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// Bridges Dart background translation execution to Android's native
/// Foreground Service (`TranslationKeepAliveService`) + Partial WakeLock + Ongoing Notification
/// + High-Priority Actionable Error Alerts ("تلاش دوباره" / "تغییر مدل").
class BackgroundKeepAliveService {
  BackgroundKeepAliveService._();

  static const MethodChannel _channel =
      MethodChannel('com.holkimanyus/background_keepalive');

  static bool _permissionAsked = false;
  static FutureOr<void> Function(String action)? _actionHandler;
  static bool _handlerRegistered = false;

  /// Registers a handler for notification button actions (`retry`, `switch_model`).
  static void setActionHandler(FutureOr<void> Function(String action) handler) {
    _actionHandler = handler;
    if (!_handlerRegistered) {
      _handlerRegistered = true;
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'onNotificationAction') {
          final action = call.arguments?.toString().trim() ?? '';
          if (action.isNotEmpty) {
            await _actionHandler?.call(action);
          }
        }
      });
    }
  }

  /// Checks whether the Activity was launched/resumed from a notification action (`switch_model`).
  static Future<String?> consumePendingAction() async {
    if (!Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('consumePendingAction');
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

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

  static String _toPersianDigits(int value) {
    const digits = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
    return value
        .toString()
        .split('')
        .map((c) {
          final d = int.tryParse(c);
          return d == null ? c : digits[d];
        })
        .join();
  }

  /// Starts or updates the Android Foreground Service, WakeLock, and progress notification.
  static Future<void> startOrUpdate({
    required int percent,
    required int completedBatches,
    required int totalBatches,
    int completedBlocks = 0,
    int totalBlocks = 0,
    String title = 'Holkimanyus • ترجمه در پس‌زمینه',
  }) async {
    if (!Platform.isAndroid) return;
    final clamped = percent.clamp(0, 100);
    final String body;
    if (totalBlocks > 0) {
      body =
          'در حال ترجمه: ${_toPersianDigits(completedBlocks)} / ${_toPersianDigits(totalBlocks)} (${_toPersianDigits(clamped)}%)';
    } else if (totalBatches > 0) {
      body =
          'در حال ترجمه: ${_toPersianDigits(clamped)}% — بسته ${_toPersianDigits(completedBatches)} از ${_toPersianDigits(totalBatches)}';
    } else {
      body = 'در حال ترجمه: ${_toPersianDigits(clamped)}%';
    }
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

  /// Displays a high-priority notification with "تلاش دوباره" and "تغییر مدل" buttons.
  static Future<void> showErrorAlert({
    required String title,
    required String body,
  }) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('showErrorAlert', <String, dynamic>{
        'title': title,
        'body': body,
      });
    } on MissingPluginException {
      // Safe no-op in tests or non-Android hosts
    } catch (e) {
      debugPrint('[KeepAlive] showErrorAlert skip: $e');
    }
  }

  /// Clears any active error/overload alert notification.
  static Future<void> clearErrorAlert() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('clearErrorAlert');
    } on MissingPluginException {
      // Safe no-op in tests or non-Android hosts
    } catch (_) {}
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
