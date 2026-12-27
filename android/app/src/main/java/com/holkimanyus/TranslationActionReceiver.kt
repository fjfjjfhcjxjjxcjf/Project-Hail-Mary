package com.holkimanyus

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Handles background notification action buttons (e.g. Retry) without forcing
 * the Activity to the foreground when the user is in another app.
 */
class TranslationActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action == TranslationKeepAliveService.ACTION_RETRY_TRANSLATION) {
            TranslationKeepAliveService.loadPersistedLabels(context)
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            nm?.cancel(TranslationKeepAliveService.ALERT_NOTIFICATION_ID)
            TranslationKeepAliveService.startOrUpdate(
                context = context,
                title = TranslationKeepAliveService.retryingTitle,
                body = TranslationKeepAliveService.retryingBody,
                progress = 0,
            )
            TranslationKeepAliveService.dispatchNotificationAction("retry")
        }
    }
}
