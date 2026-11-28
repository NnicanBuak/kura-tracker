package ru.kura.kura_tracker

import android.content.Intent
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

        MethodChannel(messenger, "yapro/a11y").setMethodCallHandler { call, result ->
            val svc = YaProAccessibilityService.instance
            fun d(k: String) = (call.argument<Number>(k) ?: 0).toFloat()
            when (call.method) {
                "isServiceEnabled" -> result.success(svc != null)
                "openAccessibilitySettings" -> {
                    startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(true)
                }
                "launchYaPro" -> {
                    val i = packageManager.getLaunchIntentForPackage("ru.yandex.taximeter")
                    if (i == null) result.success(false) else { startActivity(i); result.success(true) }
                }
                else -> {
                    if (svc == null) { result.error("no_service", "Служба не включена", null); return@setMethodCallHandler }
                    // snapshot/waitQuiet блокируют поток — выполняем вне главного
                    Thread {
                        val r: Any? = when (call.method) {
                            "snapshot" -> svc.snapshot()
                            "waitQuiet" -> { svc.waitQuiet(call.argument<Number>("quietMs")?.toLong() ?: 400, call.argument<Number>("maxMs")?.toLong() ?: 8000); true }
                            "tap" -> svc.tap(d("x"), d("y"))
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
}
