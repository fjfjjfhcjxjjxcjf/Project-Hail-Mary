import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../l10n/app_strings.dart';

/// Bridges Dart background translation execution to Android's native
/// Foreground Service (`TranslationKeepAliveService`) + Partial WakeLock + Ongoing Notification
/// + High-Priority Actionable Error Alerts ("Retry" / "Switch Model", localized per UI locale).
class BackgroundKeepAliveService {
  BackgroundKeepAliveService._();

  static const MethodChannel _channel =
      MethodChannel('com.holkimanyus/background_keepalive');

  static bool _permissionAsked = false;
  static FutureOr<void> Function(String action)? _actionHandler;
  static bool _handlerRegistered = false;
  static AppStrings _activeStrings = const AppStrings('en');

  static AppStrings get activeStrings => _activeStrings;

  /// Updates the active UI strings used for background notifications and Android
  /// notification action buttons (`Retry` / `Switch Model`).
  static Future<void> setUiLanguage(String languageCode) async {
    _activeStrings = AppStrings(languageCode);
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>(
        'setLocaleLabels',
        _localeLabelsPayload(_activeStrings),
      );
    } on MissingPluginException {
      // Safe no-op in tests or non-Android hosts
    } catch (_) {}
  }

  static Map<String, dynamic> _localeLabelsPayload(AppStrings s) => {
        'retryLabel': s.notifRetryBtn,
        'switchModelLabel': s.notifSwitchModelBtn,
        'retryingTitle': s.notifRetryStartingTitle,
        'retryingBody': s.notifRetryStartingBody,
        'progressChannelName': s.notifChannelProgressName,
        'progressChannelDesc': s.notifChannelProgressDesc,
        'alertChannelName': s.notifChannelAlertName,
        'alertChannelDesc': s.notifChannelAlertDesc,
      };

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

  /// Formats the localized foreground notification body string (pure, testable).
  static String formatProgressBody({
    required int percent,
    required int completedBatches,
    required int totalBatches,
    int completedBlocks = 0,
    int totalBlocks = 0,
    AppStrings? strings,
  }) {
    final s = strings ?? _activeStrings;
    final clamped = percent.clamp(0, 100);
    if (totalBlocks > 0) {
      return s.notifProgressBlocks(completedBlocks, totalBlocks, clamped);
    }
    if (totalBatches > 0) {
      return s.notifProgressBatches(clamped, completedBatches, totalBatches);
    }
    return s.notifProgressPct(clamped);
  }

  /// Starts or updates the Android Foreground Service, WakeLock, and progress notification.
  static Future<void> startOrUpdate({
    required int percent,
    required int completedBatches,
    required int totalBatches,
    int completedBlocks = 0,
    int totalBlocks = 0,
    String? title,
    AppStrings? strings,
  }) async {
    if (strings != null) _activeStrings = strings;
    if (!Platform.isAndroid) return;
    final s = strings ?? _activeStrings;
    final clamped = percent.clamp(0, 100);
    final body = formatProgressBody(
      percent: clamped,
      completedBatches: completedBatches,
      totalBatches: totalBatches,
      completedBlocks: completedBlocks,
      totalBlocks: totalBlocks,
      strings: s,
    );
    try {
      await _channel.invokeMethod<bool>('startOrUpdate', <String, dynamic>{
        'title': (title != null && title.trim().isNotEmpty)
            ? title
            : s.notifProgressTitle,
        'body': body,
        'progress': clamped,
        ..._localeLabelsPayload(s),
      });
    } on MissingPluginException {
      // Safe no-op in tests or non-Android hosts
    } catch (e) {
      debugPrint('[KeepAlive] startOrUpdate skip: $e');
    }
  }

  /// Displays a high-priority notification with localized Retry and Switch Model buttons.
  static Future<void> showErrorAlert({
    required String title,
    required String body,
    AppStrings? strings,
  }) async {
    if (strings != null) _activeStrings = strings;
    if (!Platform.isAndroid) return;
    final s = strings ?? _activeStrings;
    try {
      await _channel.invokeMethod<bool>('showErrorAlert', <String, dynamic>{
        'title': title,
        'body': body,
        ..._localeLabelsPayload(s),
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
