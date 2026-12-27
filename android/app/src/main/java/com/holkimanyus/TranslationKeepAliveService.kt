package com.holkimanyus

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import androidx.core.app.NotificationCompat

/**
 * Android Foreground Service holding a PARTIAL_WAKE_LOCK while document translation runs in
 * the background, plus a high-priority actionable alert notification on overload/errors with
 * interactive "تلاش دوباره" (background Retry) and "تغییر مدل" (Switch Model) actions.
 */
class TranslationKeepAliveService : Service() {
    companion object {
        const val CHANNEL_ID = "holkimanyus_translation_progress"
        const val CHANNEL_ALERT_ID = "holkimanyus_translation_alerts"
        const val NOTIFICATION_ID = 4201
        const val ALERT_NOTIFICATION_ID = 4202
        const val ACTION_START_OR_UPDATE = "com.holkimanyus.action.START_OR_UPDATE"
        const val ACTION_SHOW_ERROR = "com.holkimanyus.action.SHOW_ERROR"
        const val ACTION_CLEAR_ERROR = "com.holkimanyus.action.CLEAR_ERROR"
        const val ACTION_STOP = "com.holkimanyus.action.STOP"
        const val ACTION_RETRY_TRANSLATION = "com.holkimanyus.action.RETRY_TRANSLATION"
        const val ACTION_SWITCH_MODEL = "com.holkimanyus.action.SWITCH_MODEL"
        const val EXTRA_TITLE = "title"
        const val EXTRA_BODY = "body"
        const val EXTRA_PROGRESS = "progress"
        const val EXTRA_NOTIFICATION_ACTION = "notification_action"
        private const val WAKE_LOCK_TIMEOUT_MS = 2L * 60L * 60L * 1000L

        @Volatile
        var actionCallback: ((String) -> Unit)? = null

        @Volatile
        var pendingAction: String? = null

        fun dispatchNotificationAction(action: String) {
            val clean = action.trim()
            if (clean.isEmpty()) return
            pendingAction = clean
            Handler(Looper.getMainLooper()).post {
                val cb = actionCallback
                if (cb != null) {
                    pendingAction = null
                    cb.invoke(clean)
                }
            }
        }

        fun startOrUpdate(
            context: Context,
            title: String,
            body: String,
            progress: Int,
        ) {
            val intent = Intent(context, TranslationKeepAliveService::class.java).apply {
                action = ACTION_START_OR_UPDATE
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_BODY, body)
                putExtra(EXTRA_PROGRESS, progress.coerceIn(0, 100))
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun showErrorAlert(
            context: Context,
            title: String,
            body: String,
            retryLabel: String = "Retry",
            switchModelLabel: String = "Switch Model",
        ) {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                ?: return
            ensureChannelsStatic(nm)

            // Stop ongoing foreground progress indicator while awaiting user/background action
            val stopIntent = Intent(context, TranslationKeepAliveService::class.java).apply {
                action = ACTION_STOP
            }
            try {
                context.startService(stopIntent)
            } catch (_: Throwable) {}

            val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or
                (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0)

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_NEW_TASK
            }
            val contentIntent = PendingIntent.getActivity(context, 100, launchIntent, pendingFlags)

            // Background Retry via BroadcastReceiver (does NOT force the user out of other apps)
            val retryIntent = Intent(context, TranslationActionReceiver::class.java).apply {
                action = ACTION_RETRY_TRANSLATION
            }
            val retryPending = PendingIntent.getBroadcast(context, 101, retryIntent, pendingFlags)

            // Switch Model deep-links straight into Docs Studio Model Selector
            val switchIntent = Intent(context, MainActivity::class.java).apply {
                action = ACTION_SWITCH_MODEL
                putExtra(EXTRA_NOTIFICATION_ACTION, "switch_model")
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_NEW_TASK
            }
            val switchPending = PendingIntent.getActivity(context, 102, switchIntent, pendingFlags)

            val alertNotification = NotificationCompat.Builder(context, CHANNEL_ALERT_ID)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setCategory(NotificationCompat.CATEGORY_ERROR)
                .setAutoCancel(true)
                .setContentIntent(contentIntent)
                .addAction(0, retryLabel.ifBlank { "Retry" }, retryPending)
                .addAction(0, switchModelLabel.ifBlank { "Switch Model" }, switchPending)
                .build()

            nm.notify(ALERT_NOTIFICATION_ID, alertNotification)
        }

        fun clearErrorAlert(context: Context) {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            nm?.cancel(ALERT_NOTIFICATION_ID)
        }

        fun stop(context: Context) {
            val intent = Intent(context, TranslationKeepAliveService::class.java).apply {
                action = ACTION_STOP
            }
            try {
                context.startService(intent)
            } catch (_: Throwable) {}
        }

        private fun ensureChannelsStatic(nm: NotificationManager) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                if (nm.getNotificationChannel(CHANNEL_ID) == null) {
                    val channel = NotificationChannel(
                        CHANNEL_ID,
                        "پیشرفت ترجمه اسناد",
                        NotificationManager.IMPORTANCE_LOW,
                    ).apply {
                        description = "نمایش پیشرفت ترجمه هنگام کار در پس‌زمینه یا قفل صفحه"
                        setShowBadge(false)
                    }
                    nm.createNotificationChannel(channel)
                }
                if (nm.getNotificationChannel(CHANNEL_ALERT_ID) == null) {
                    val alertChannel = NotificationChannel(
                        CHANNEL_ALERT_ID,
                        "هشدارها و خطای ترجمه",
                        NotificationManager.IMPORTANCE_HIGH,
                    ).apply {
                        description = "اطلاع‌رسانی فوری شلوغی سرور یا توقف ترجمه با دکمه تلاش دوباره و تغییر مدل"
                        enableVibration(true)
                    }
                    nm.createNotificationChannel(alertChannel)
                }
            }
        }
    }

    private var wakeLock: PowerManager.WakeLock? = null
    private var foregroundStarted = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                releaseWakeLock()
                stopForegroundCompat()
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_CLEAR_ERROR -> {
                clearErrorAlert(this)
                return START_NOT_STICKY
            }
        }

        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        if (nm != null) {
            ensureChannelsStatic(nm)
            nm.cancel(ALERT_NOTIFICATION_ID)
        }
        acquireWakeLock()

        val title = intent?.getStringExtra(EXTRA_TITLE)?.takeIf { it.isNotBlank() }
            ?: "Holkimanyus • ترجمه در پس‌زمینه"
        val body = intent?.getStringExtra(EXTRA_BODY)?.takeIf { it.isNotBlank() }
            ?: "در حال ترجمه سند..."
        val progress = intent?.getIntExtra(EXTRA_PROGRESS, 0)?.coerceIn(0, 100) ?: 0

        val notification = buildNotification(title, body, progress)
        if (!foregroundStarted) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            foregroundStarted = true
        } else {
            nm?.notify(NOTIFICATION_ID, notification)
        }

        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        releaseWakeLock()
        stopForegroundCompat()
        stopSelf()
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        releaseWakeLock()
        foregroundStarted = false
        super.onDestroy()
    }

    private fun buildNotification(title: String, body: String, progress: Int): Notification {
        val launchIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or
            (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0)
        val contentIntent = PendingIntent.getActivity(this, 0, launchIntent, pendingFlags)

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setProgress(100, progress, progress <= 0)
            .setContentIntent(contentIntent)
            .build()
    }

    private fun acquireWakeLock() {
        try {
            val current = wakeLock
            if (current != null && current.isHeld) return
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
            val wl = pm.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "holkimanyus:TranslationWakeLock",
            ).apply {
                setReferenceCounted(false)
            }
            wl.acquire(WAKE_LOCK_TIMEOUT_MS)
            wakeLock = wl
        } catch (_: Throwable) {
            // Non-fatal if device vendor restricts wakelock
        }
    }

    private fun releaseWakeLock() {
        try {
            val wl = wakeLock
            if (wl != null && wl.isHeld) {
                wl.release()
            }
        } catch (_: Throwable) {
        } finally {
            wakeLock = null
        }
    }

    private fun stopForegroundCompat() {
        foregroundStarted = false
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (_: Throwable) {}
    }
}
