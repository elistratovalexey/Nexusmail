package com.nexusmail.nexusmail

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "nexusmail/notifications"
    private val mailChannelId = "nexusmail_mail"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        createChannel()
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                when (call.method) {
                    "areEnabled" -> result.success(
                        if (Build.VERSION.SDK_INT >= 24) nm.areNotificationsEnabled() else true
                    )
                    "requestPermission" -> {
                        if (Build.VERSION.SDK_INT >= 33 &&
                            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                        ) {
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 4711)
                        }
                        createChannel()
                        result.success(true)
                    }
                    "openSettings" -> {
                        val i = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(i)
                        result.success(true)
                    }
                    "show" -> {
                        val title = call.argument<String>("title") ?: "NexusMail"
                        val body = call.argument<String>("body") ?: ""
                        result.success(show(title, body))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT >= 26) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (nm.getNotificationChannel(mailChannelId) == null) {
                val ch = NotificationChannel(
                    mailChannelId, "Новые письма", NotificationManager.IMPORTANCE_DEFAULT
                )
                ch.description = "Уведомления о новых письмах NexusMail"
                nm.createNotificationChannel(ch)
            }
        }
    }

    private fun show(title: String, body: String): Boolean {
        return try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val intent = packageManager.getLaunchIntentForPackage(packageName)
            val pi = PendingIntent.getActivity(
                this, 0, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val b = if (Build.VERSION.SDK_INT >= 26)
                Notification.Builder(this, mailChannelId) else Notification.Builder(this)
            b.setSmallIcon(applicationInfo.icon)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(Notification.BigTextStyle().bigText(body))
                .setAutoCancel(true)
                .setContentIntent(pi)
            nm.notify((System.currentTimeMillis() % 100000).toInt(), b.build())
            true
        } catch (e: Exception) {
            false
        }
    }
}
