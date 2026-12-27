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
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            nm?.cancel(TranslationKeepAliveService.ALERT_NOTIFICATION_ID)
            TranslationKeepAliveService.startOrUpdate(
                context = context,
                title = "Holkimanyus • در حال تلاش دوباره...",
                body = "ادامه ترجمه از آخرین قطعه ذخیره‌شده در پس‌زمینه",
                progress = 0,
            )
            TranslationKeepAliveService.dispatchNotificationAction("retry")
        }
    }
}
