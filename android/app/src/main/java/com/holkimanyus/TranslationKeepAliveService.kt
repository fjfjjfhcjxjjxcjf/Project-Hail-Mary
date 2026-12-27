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
 * interactive localized Retry and Switch Model actions.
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
        private const val PREFS_NAME = "holkimanyus_keepalive_labels"
        private const val WAKE_LOCK_TIMEOUT_MS = 2L * 60L * 60L * 1000L

        @Volatile var retryLabel: String = "Retry"
        @Volatile var switchModelLabel: String = "Switch Model"
        @Volatile var retryingTitle: String = "Holkimanyus • Retrying..."
        @Volatile var retryingBody: String = "Resuming background translation from last saved checkpoint"
        @Volatile var progressChannelName: String = "Translation Progress"
        @Volatile var progressChannelDesc: String = "Shows translation progress while running in background or lock screen"
        @Volatile var alertChannelName: String = "Translation Alerts & Errors"
        @Volatile var alertChannelDesc: String = "Alerts on server overload or paused jobs with Retry & Switch Model buttons"

        @Volatile
        var actionCallback: ((String) -> Unit)? = null

        @Volatile
        var pendingAction: String? = null

        fun updateLocaleLabels(
            context: Context,
            retry: String?,
            switchModel: String?,
            retryTitle: String?,
            retryBody: String?,
            progName: String?,
            progDesc: String?,
            alName: String?,
            alDesc: String?,
        ) {
            if (!retry.isNullOrBlank()) retryLabel = retry
            if (!switchModel.isNullOrBlank()) switchModelLabel = switchModel
            if (!retryTitle.isNullOrBlank()) retryingTitle = retryTitle
            if (!retryBody.isNullOrBlank()) retryingBody = retryBody
            if (!progName.isNullOrBlank()) progressChannelName = progName
            if (!progDesc.isNullOrBlank()) progressChannelDesc = progDesc
            if (!alName.isNullOrBlank()) alertChannelName = alName
            if (!alDesc.isNullOrBlank()) alertChannelDesc = alDesc
            try {
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).edit()
                    .putString("retryLabel", retryLabel)
                    .putString("switchModelLabel", switchModelLabel)
                    .putString("retryingTitle", retryingTitle)
                    .putString("retryingBody", retryingBody)
                    .putString("progressChannelName", progressChannelName)
                    .putString("progressChannelDesc", progressChannelDesc)
                    .putString("alertChannelName", alertChannelName)
                    .putString("alertChannelDesc", alertChannelDesc)
                    .apply()
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                if (nm != null) ensureChannelsStatic(nm, updateExisting = true)
            } catch (_: Throwable) {}
        }

        fun loadPersistedLabels(context: Context) {
            try {
                val p = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                p.getString("retryLabel", null)?.takeIf { it.isNotBlank() }?.let { retryLabel = it }
                p.getString("switchModelLabel", null)?.takeIf { it.isNotBlank() }?.let { switchModelLabel = it }
                p.getString("retryingTitle", null)?.takeIf { it.isNotBlank() }?.let { retryingTitle = it }
                p.getString("retryingBody", null)?.takeIf { it.isNotBlank() }?.let { retryingBody = it }
                p.getString("progressChannelName", null)?.takeIf { it.isNotBlank() }?.let { progressChannelName = it }
                p.getString("progressChannelDesc", null)?.takeIf { it.isNotBlank() }?.let { progressChannelDesc = it }
                p.getString("alertChannelName", null)?.takeIf { it.isNotBlank() }?.let { alertChannelName = it }
                p.getString("alertChannelDesc", null)?.takeIf { it.isNotBlank() }?.let { alertChannelDesc = it }
            } catch (_: Throwable) {}
        }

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
            loadPersistedLabels(context)
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                ?: return
            ensureChannelsStatic(nm, updateExisting = true)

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
                .addAction(0, retryLabel, retryPending)
                .addAction(0, switchModelLabel, switchPending)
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

        private fun ensureChannelsStatic(nm: NotificationManager, updateExisting: Boolean = false) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                if (updateExisting || nm.getNotificationChannel(CHANNEL_ID) == null) {
                    val channel = NotificationChannel(
                        CHANNEL_ID,
                        progressChannelName,
                        NotificationManager.IMPORTANCE_LOW,
                    ).apply {
                        description = progressChannelDesc
                        setShowBadge(false)
                    }
                    nm.createNotificationChannel(channel)
                }
                if (updateExisting || nm.getNotificationChannel(CHANNEL_ALERT_ID) == null) {
                    val alertChannel = NotificationChannel(
                        CHANNEL_ALERT_ID,
                        alertChannelName,
                        NotificationManager.IMPORTANCE_HIGH,
                    ).apply {
                        description = alertChannelDesc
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

        loadPersistedLabels(this)
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        if (nm != null) {
            ensureChannelsStatic(nm)
            nm.cancel(ALERT_NOTIFICATION_ID)
        }
        acquireWakeLock()

        val title = intent?.getStringExtra(EXTRA_TITLE)?.takeIf { it.isNotBlank() }
            ?: "Holkimanyus • Background Translation"
        val body = intent?.getStringExtra(EXTRA_BODY)?.takeIf { it.isNotBlank() }
            ?: "Translating document..."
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
