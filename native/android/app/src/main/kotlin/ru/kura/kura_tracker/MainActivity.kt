package ru.kura.kura_tracker

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import ru.kura.tracker.StopReceiver
import org.json.JSONArray
import android.provider.Settings
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import ru.kura.tracker.YaProAccessibilityService

/** Каналы yapro/a11y (методы) и yapro/a11y_events (события экрана). */
class MainActivity : FlutterActivity() {
    private val main = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        overlayChannel(messenger)

        MethodChannel(messenger, "yapro/a11y").setMethodCallHandler { call, result ->
            val svc = YaProAccessibilityService.instance
            fun d(k: String) = (call.argument<Number>(k) ?: 0).toFloat()
            when (call.method) {
                "isServiceEnabled" -> result.success(svc != null)
                "openAccessibilitySettings" -> {
                    startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(true)
                }
                "setCollecting" -> { YaProAccessibilityService.collecting = call.argument<Boolean>("v") == true; result.success(true) }
                "isStopRequested" -> result.success(YaProAccessibilityService.stopRequested)
                "bringToFront" -> {
                    // из службы спецвозможностей запуск окна из фона разрешён
                    val i = Intent(this, MainActivity::class.java)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
                    try { (YaProAccessibilityService.instance ?: this).startActivity(i) } catch (_: Exception) {}
                    result.success(true)
                }
                "resetStop" -> { YaProAccessibilityService.stopRequested = false; result.success(true) }
                "showProgress" -> { showProgress(call.argument<String>("text") ?: ""); result.success(true) }
                "hideProgress" -> { (getSystemService(NOTIFICATION_SERVICE) as NotificationManager).cancel(1); result.success(true) }
                "requestNotifications" -> {
                    if (android.os.Build.VERSION.SDK_INT >= 33) requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), 7)
                    result.success(true)
                }
                "launchYaPro" -> {
                    val i = yaProIntent()
                    if (i == null) result.success(false) else {
                        try { startActivity(i); result.success(true) } catch (e: Exception) { result.success(false) }
                    }
                }
                else -> {
                    if (svc == null) { result.error("no_service", "Служба не включена", null); return@setMethodCallHandler }
                    // snapshot/waitQuiet блокируют поток — выполняем вне главного
                    Thread {
                        val r: Any? = when (call.method) {
                            "snapshot" -> svc.snapshot()
                            "waitQuiet" -> { svc.waitQuiet(call.argument<Number>("quietMs")?.toLong() ?: 400, call.argument<Number>("maxMs")?.toLong() ?: 8000); true }
                            "tap" -> svc.tap(d("x"), d("y"), call.argument<Boolean>("gesture") == true)
                            "swipe" -> svc.swipe(d("x1"), d("y1"), d("x2"), d("y2"), (call.argument<Number>("ms") ?: 300).toLong())
                            "back" -> svc.back()
                            else -> null
                        }
                        main.post { if (r == null) result.notImplemented() else result.success(r) }
                    }.start()
                }
            }
        }

        EventChannel(messenger, "yapro/a11y_events").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(args: Any?, sink: EventChannel.EventSink) {
                YaProAccessibilityService.onEvent = { main.post { sink.success(System.currentTimeMillis()) } }
            }
            override fun onCancel(args: Any?) { YaProAccessibilityService.onEvent = null }
        })
    }

    /** Запуск Яндекс Про: по имени пакета, иначе — ищем среди ярлыков по названию. */
    private fun yaProIntent(): Intent? {
        packageManager.getLaunchIntentForPackage("ru.yandex.taximeter")?.let {
            return it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)
        }
        val main = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val ri = packageManager.queryIntentActivities(main, 0).firstOrNull {
            val label = it.loadLabel(packageManager).toString().lowercase()
            it.activityInfo.packageName.contains("taximeter") || label.contains("яндекс про") || label.contains("yandex pro")
        } ?: return null
        return Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
            .setClassName(ri.activityInfo.packageName, ri.activityInfo.name)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)
    }

    private fun showProgress(text: String) {
        val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        nm.createNotificationChannel(NotificationChannel("collect", "Сбор данных", NotificationManager.IMPORTANCE_LOW))
        val pi = PendingIntent.getBroadcast(this, 0, Intent(this, StopReceiver::class.java), PendingIntent.FLAG_IMMUTABLE)
        val n = Notification.Builder(this, "collect")
            .setSmallIcon(android.R.drawable.ic_media_play).setContentTitle("Идёт сбор").setContentText(text)
            .setOngoing(true).addAction(Notification.Action.Builder(null, "Остановить", pi).build()).build()
        nm.notify(1, n)
    }

    private fun overlayChannel(m: io.flutter.plugin.common.BinaryMessenger) {
        val ch = MethodChannel(m, "yapro/overlay")
        ch.setMethodCallHandler { call, result ->
            val svc = YaProAccessibilityService.instance
            if (svc == null) { result.error("no_service", "Служба не включена", null); return@setMethodCallHandler }
            svc.overlay.onButton = { b -> main.post { ch.invokeMethod("onButton", b) } }
            when (call.method) {
                "showPanel" -> {
                    val btns = (call.argument<List<String>>("buttons") ?: emptyList())
                    svc.overlay.showPanel(call.argument<String>("title") ?: "", call.argument<String>("text") ?: "", btns); result.success(true)
                }
                "highlight" -> { svc.overlay.highlight(call.argument<String>("boxes") ?: "[]"); result.success(true) }
                "clear" -> { svc.overlay.clear(); result.success(true) }
                else -> result.notImplemented()
            }
        }
    }
}
