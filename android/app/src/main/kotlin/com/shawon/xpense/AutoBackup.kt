package com.shawon.xpense

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import java.io.File
import java.util.Calendar

/**
 * Local auto backup (v1.0.5): copy the Isar DB file every day at
 * 11:55 PM local time into the app external-files folder
 * (Android/data/com.shawon.xpense/files/Xpense backups/). Every daily
 * file is kept indefinitely — no auto deletion (Shawon deletes manually
 * if wanted). No cloud. Dart (lib/auto_backup.dart) mirrors these rules for
 * the catch-up-on-open path; settings live in FlutterSharedPreferences
 * under the usual "flutter." prefix.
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

    /** Copy the DB file to today's auto-backup name. Never deletes. */
    fun runBackup(context: Context) {
        if (!isEnabled(context)) return
        val p = prefs(context)
        val dbPath = p.getString("flutter.auto_backup_db_path", null)
            ?: File(context.filesDir.parentFile, "app_flutter/db/xpense-db.isar").path
        val destDirPath = p.getString("flutter.auto_backup_dir", null)
            ?: File(context.getExternalFilesDir(null), "Xpense backups").path
        val src = File(dbPath)
        if (!src.exists()) return
        val destDir = File(destDirPath)
        destDir.mkdirs()
        val cal = Calendar.getInstance()
        val name = "xpense-auto-backup-%04d-%02d-%02d.isar".format(
            cal.get(Calendar.YEAR), cal.get(Calendar.MONTH) + 1,
            cal.get(Calendar.DAY_OF_MONTH))
        src.copyTo(File(destDir, name), overwrite = true)
        p.edit()
            .putLong("flutter.last_auto_backup_ms", System.currentTimeMillis())
            .apply()
    }
}

class AutoBackupReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val pending = goAsync()
        Thread {
            try {
                AutoBackup.runBackup(context)
            } catch (_: Exception) {
                // Best effort; Dart catch-up on next app open retries.
            } finally {
                AutoBackup.schedule(context) // next night
                pending.finish()
            }
        }.start()
    }
}

class AutoBackupBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action == Intent.ACTION_BOOT_COMPLETED) {
            AutoBackup.schedule(context)
        }
    }
}
