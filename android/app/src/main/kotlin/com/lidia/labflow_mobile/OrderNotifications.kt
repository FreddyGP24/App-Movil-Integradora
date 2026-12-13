package com.lidia.labflow_mobile

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build

internal object OrderNotifications {
    private const val CHANNEL = "new_orders"
    private const val NOTIFICATION_ID = 35
    private val identifier = Regex("[a-f0-9]{64}")

    private fun prefs(context: Context) =
        context.getSharedPreferences("order_push", Context.MODE_PRIVATE)

    private fun manager(context: Context) =
        context.getSystemService(NotificationManager::class.java)

    fun allowed(context: Context): Boolean = manager(context).areNotificationsEnabled()

    fun markPermissionRequested(context: Context): Boolean {
        val storage = prefs(context)
        if (storage.getBoolean("permission_requested", false)) return false
        storage.edit().putBoolean("permission_requested", true).apply()
        return true
    }

    @Synchronized
    fun bind(context: Context, scope: String, expiresAt: Long) {
        if (!identifier.matches(scope) || expiresAt <= System.currentTimeMillis()) return
        val storage = prefs(context)
        if (storage.getString("scope", null) != scope) clear(context)
        storage.edit().putString("scope", scope).putLong("expires_at", expiresAt).apply()
    }

    @Synchronized
    fun clear(context: Context) {
        prefs(context).edit().remove("scope").remove("expires_at").remove("recent").apply()
        val notifications = manager(context)
        notifications.activeNotifications.filter { it.id == NOTIFICATION_ID }.forEach {
            notifications.cancel(it.tag, it.id)
        }
    }

    @Synchronized
    fun show(context: Context, scope: String, event: String) {
        val storage = prefs(context)
        if (storage.getString("scope", null) != scope ||
            storage.getLong("expires_at", 0L) <= System.currentTimeMillis() ||
            !identifier.matches(event) || !allowed(context)
        ) return
        val seen = storage.getString("recent", "").orEmpty().split(',').filter { it.isNotEmpty() }
        if (event in seen) return

        val launch = Intent(context, MainActivity::class.java).apply {
            action = Intent.ACTION_MAIN
            addCategory(Intent.CATEGORY_LAUNCHER)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val openApp = PendingIntent.getActivity(context, 0, launch, PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager(context).createNotificationChannel(
                NotificationChannel(CHANNEL, "Órdenes nuevas", NotificationManager.IMPORTANCE_HIGH)
            )
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_ALL)
        }
        val notification = builder
            .setSmallIcon(R.drawable.ic_order_notification)
            .setContentTitle("Nueva orden de laboratorio")
            .setContentText("Abre LIDIA LabFlow para consultar tus órdenes.")
            .setContentIntent(openApp)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setAutoCancel(true)
            .setOnlyAlertOnce(true)
            .build()
        try {
            manager(context).notify(event, NOTIFICATION_ID, notification)
            storage.edit().putString("recent", (seen + event).takeLast(64).joinToString(",")).apply()
        } catch (_: SecurityException) {
            // The system permission may be revoked while this message is handled.
        }
    }
}
