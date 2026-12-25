package com.shawon.monei

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import java.util.Calendar

/**
 * Local auto backup: every day at 11:55 PM local time a JSON backup
 * (monei-auto-backup-YYYY-MM-DD.json, same format as manual Create
 * JSON backup) is written into the app external-files folder
 * (Android/data/com.shawon.monei/files/Monei backups/) by the headless
 * Dart entrypoint in AutoBackupService. Every daily file is kept
 * indefinitely — no auto deletion. No cloud. If the service cannot
 * start, the Dart catch-up on next app open writes the missed slot's
 * JSON. Settings live in FlutterSharedPreferences ("flutter." prefix).
 */
object AutoBackup {
    private const val PREFS = "FlutterSharedPreferences"
    private const val REQUEST_CODE = 1001

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun isEnabled(context: Context): Boolean =
        prefs(context).getBoolean("flutter.feat_auto_backup", true)

    fun lastBackupMs(context: Context): Long =
        prefs(context).getLong("flutter.last_auto_backup_ms", 0L)

    private fun pendingIntent(context: Context): PendingIntent {
        val intent = Intent(context, AutoBackupReceiver::class.java)
        return PendingIntent.getBroadcast(
            context, REQUEST_CODE, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    /** Schedule the next 11:55 PM run, or cancel if the toggle is off. */
    fun schedule(context: Context) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = pendingIntent(context)
        if (!isEnabled(context)) {
            am.cancel(pi)
            return
        }
        val cal = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 23)
            set(Calendar.MINUTE, 55)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= System.currentTimeMillis()) {
                add(Calendar.DAY_OF_YEAR, 1)
            }
        }
        // Exact when permitted (Android 12+ needs the exact-alarm grant,
        // which most apps do not get by default); otherwise inexact
        // allow-while-idle, which Android may defer a little. The Dart
        // catch-up on app open covers any missed slot.
        val exact = Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()
        if (exact) {
            am.setExactAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP, cal.timeInMillis, pi)
        } else {
            am.setAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP, cal.timeInMillis, pi)
        }
    }

    fun cancel(context: Context) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        am.cancel(pendingIntent(context))
    }

}

class AutoBackupReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        try {
            if (AutoBackup.isEnabled(context)) {
                val svc = Intent(context, AutoBackupService::class.java)
                if (Build.VERSION.SDK_INT >= 26) {
                    context.startForegroundService(svc)
                } else {
                    context.startService(svc)
                }
            }
        } catch (_: Exception) {
            // Background start refused: Dart catch-up on next app open
            // writes the missed slot's JSON backup.
        } finally {
            AutoBackup.schedule(context) // next night
        }
    }
}

class AutoBackupBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action == Intent.ACTION_BOOT_COMPLETED) {
            AutoBackup.schedule(context)
        }
    }
}
