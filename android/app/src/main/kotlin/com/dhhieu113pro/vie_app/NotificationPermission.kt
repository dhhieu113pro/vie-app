package com.dhhieu113pro.vie_app

import android.Manifest
import android.app.Activity
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

internal class NotificationPermission(private val activity: Activity) {
    private var pendingResult: MethodChannel.Result? = null
    private val preferences get() = activity.getSharedPreferences("permissions", Context.MODE_PRIVATE)

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "notificationStatus" -> result.success(status())
            "requestNotifications" -> request(result)
            "openNotificationSettings" -> openSettings(result)
            else -> result.notImplemented()
        }
    }

    private fun openSettings(result: MethodChannel.Result) {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName)
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", activity.packageName, null))
        }
        try {
            activity.startActivity(intent)
            result.success(null)
        } catch (error: RuntimeException) {
            result.error("notification_settings_failed", error.message, null)
        }
    }

    private fun status(): String {
        if (activity.getSystemService(NotificationManager::class.java).areNotificationsEnabled()) {
            return "allowed"
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        ) {
            return "blocked"
        }
        val denied = preferences.getBoolean("notifications_denied", false)
        val canExplain = activity.shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS)
        return if (denied && !canExplain) "blocked" else "requestable"
    }

    private fun request(result: MethodChannel.Result) {
        val current = status()
        if (current != "requestable" || pendingResult != null) {
            result.success(current)
            return
        }
        pendingResult = result
        try {
            activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_CODE)
        } catch (error: RuntimeException) {
            pendingResult = null
            result.error("notification_permission_failed", error.message, null)
        }
    }

    fun onResult(requestCode: Int, results: IntArray) {
        if (requestCode != REQUEST_CODE) return
        val result = pendingResult ?: return
        pendingResult = null
        if (results.isNotEmpty()) {
            preferences.edit()
                .putBoolean("notifications_denied", results[0] != PackageManager.PERMISSION_GRANTED)
                .apply()
        }
        result.success(status())
    }

    fun cancel() {
        pendingResult?.error("notification_permission_cancelled", null, null)
        pendingResult = null
    }

    private companion object {
        const val REQUEST_CODE = 2021
    }
}
