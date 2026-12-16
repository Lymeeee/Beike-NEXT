package com.lyme.beikenext

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.AlarmClock
import android.provider.CalendarContract
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL_WIDGET = "com.lyme.beikenext/widget"
    private val CHANNEL_BATTERY = "com.lyme.beikenext/battery"
    private val CHANNEL_REMINDER = "com.lyme.beikenext/reminder"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_WIDGET
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "updateCurriculumData" -> {
                    val data = call.arguments as? String
                    if (data != null) {
                        UpcomingClassWidget.saveFullData(this, data)
                        UpcomingClassWidget.updateAllWidgets(this)
                        UpcomingClassWidget.updateBackgroundRefresh(this)
                    }
                    result.success(null)
                }
                "updateUpcomingClass" -> {
                    result.success(null)
                }
                "updateThemeColors" -> {
                    result.success(null)
                }
                "updateFontScale" -> {
                    val percent = call.argument<Int>("percent")
                    if (percent != null) {
                        UpcomingClassWidget.saveFontScale(this, percent)
                        UpcomingClassWidget.updateAllWidgets(this)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_BATTERY
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "isIgnoringBatteryOptimizations" -> {
                    val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
                    result.success(powerManager.isIgnoringBatteryOptimizations(packageName))
                }
                "openBatteryOptimizationSettings" -> {
                    val request = Intent(
                        Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                        Uri.parse("package:$packageName")
                    )
                    try {
                        startActivity(request)
                        result.success(true)
                    } catch (e: Exception) {
                        // 部分 ROM 不支持该对话框，退回电池优化的应用列表
                        try {
                            startActivity(
                                Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                            )
                            result.success(true)
                        } catch (e2: Exception) {
                            result.error("ERROR", e2.message, null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_REMINDER
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "setAlarm" -> {
                    val hour = call.argument<Int>("hour") ?: 6
                    val minutes = call.argument<Int>("minutes") ?: 55
                    val message = call.argument<String>("message") ?: "研修间开抢提醒"
                    val intent = Intent(AlarmClock.ACTION_SET_ALARM).apply {
                        putExtra(AlarmClock.EXTRA_HOUR, hour)
                        putExtra(AlarmClock.EXTRA_MINUTES, minutes)
                        putExtra(AlarmClock.EXTRA_MESSAGE, message)
                        putExtra(AlarmClock.EXTRA_SKIP_UI, false)
                    }
                    try {
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "addCalendarEvent" -> {
                    val beginMillis = call.argument<Number>("beginMillis")?.toLong() ?: 0L
                    val endMillis = call.argument<Number>("endMillis")?.toLong() ?: (beginMillis + 15 * 60 * 1000L)
                    val title = call.argument<String>("title") ?: "研修间开抢提醒"
                    val description = call.argument<String>("description") ?: ""
                    val intent = Intent(Intent.ACTION_INSERT).apply {
                        data = CalendarContract.Events.CONTENT_URI
                        putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, beginMillis)
                        putExtra(CalendarContract.EXTRA_EVENT_END_TIME, endMillis)
                        putExtra(CalendarContract.Events.TITLE, title)
                        putExtra(CalendarContract.Events.DESCRIPTION, description)
                    }
                    try {
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
