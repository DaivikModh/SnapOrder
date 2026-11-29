package com.example.frontend

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log

class UpiNotificationListenerService : NotificationListenerService() {

    companion object {
        private const val TAG = "UpiNotifListener"
        var listenerInstance: UpiNotificationListenerService? = null
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        listenerInstance = this
        Log.d(TAG, "Notification Listener connected successfully")
    }

    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        listenerInstance = null
        Log.d(TAG, "Notification Listener disconnected")
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        super.onNotificationPosted(sbn)
        if (sbn == null) return

        val pkg = sbn.packageName ?: ""
        val notification = sbn.notification ?: return
        val extras = notification.extras ?: return

        val title = extras.getString(Notification.EXTRA_TITLE) ?: ""
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString() ?: ""
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString() ?: ""

        val combined = "$title $text $bigText"

        val isFinancialApp = pkg.contains("paisa") ||
                pkg.contains("phonepe") ||
                pkg.contains("paytm") ||
                pkg.contains("upi") ||
                pkg.contains("cred") ||
                pkg.contains("bhim") ||
                pkg.contains("bank") ||
                pkg.contains("mms") ||
                pkg.contains("messaging") ||
                pkg.contains("sms")

        val hasCreditSignal = combined.contains("₹") ||
                combined.contains("Rs", ignoreCase = true) ||
                combined.contains("INR", ignoreCase = true) ||
                combined.contains("credited", ignoreCase = true) ||
                combined.contains("received", ignoreCase = true)

        if (isFinancialApp || hasCreditSignal) {
            Log.d(TAG, "Forwarding notification from $pkg: $title - $text")
            MainActivity.forwardNotificationToFlutter(
                mapOf(
                    "packageName" to pkg,
                    "title" to title,
                    "text" to text,
                    "bigText" to bigText
                )
            )
        }
    }
}
