package com.shawon.monei

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.GeneratedPluginRegistrant
import io.flutter.FlutterInjector

/**
 * Nightly JSON auto backup (v1.0.4): short-lived foreground service
 * started by the 11:55 PM alarm receiver (exact-alarm exemption for
 * foreground-service starts). Runs the headless Dart entrypoint
 * autoBackupMain, which serializes the DB to
 * monei-auto-backup-YYYY-MM-DD.json with the manual-backup serializer,
 * then signals done. Hard 90s timeout so it can never linger. Any
 * failure is covered by the Dart catch-up on next app open.
 */
class AutoBackupService : Service() {
    private var engine: FlutterEngine? = null
    private val handler = Handler(Looper.getMainLooper())
    private val timeout = Runnable { finish() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForegroundWithNotification()
        handler.postDelayed(timeout, 90_000)
        try {
            val e = FlutterEngine(this)
            engine = e
            GeneratedPluginRegistrant.registerWith(e)
            MethodChannel(e.dartExecutor.binaryMessenger,
                "com.shawon.monei/auto_backup_bg")
                .setMethodCallHandler { call, result ->
                    if (call.method == "done") {
                        result.success(true)
                        finish()
                    } else result.notImplemented()
                }
            e.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(
                    FlutterInjector.instance().flutterLoader().findAppBundlePath(), "autoBackupMain"))
        } catch (_: Exception) {
            finish()
        }
        return START_NOT_STICKY
    }

    private fun startForegroundWithNotification() {
        val channelId = "monei_auto_backup"
        if (Build.VERSION.SDK_INT >= 26) {
            val nm = getSystemService(NotificationManager::class.java)
            nm.createNotificationChannel(NotificationChannel(
                channelId, "Auto backup", NotificationManager.IMPORTANCE_MIN))
        }
        val builder = if (Build.VERSION.SDK_INT >= 26)
            Notification.Builder(this, channelId)
        else @Suppress("DEPRECATION") Notification.Builder(this)
        val notification = builder
            .setContentTitle("Monei auto backup")
            .setContentText("Saving tonight's JSON backup")
            .setSmallIcon(android.R.drawable.stat_sys_download_done)
            .build()
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(1002, notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(1002, notification)
        }
    }

    private fun finish() {
        handler.removeCallbacks(timeout)
        try { engine?.destroy() } catch (_: Exception) {}
        engine = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        handler.removeCallbacks(timeout)
        try { engine?.destroy() } catch (_: Exception) {}
        engine = null
        super.onDestroy()
    }
}
