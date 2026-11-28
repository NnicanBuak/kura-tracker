package ru.kura.tracker

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.graphics.Path
import android.graphics.Rect
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import org.json.JSONArray
import org.json.JSONObject

/** Читает дерево окна ru.yandex.taximeter; нажатия и жесты (ТЗ раздел 2). */
class YaProAccessibilityService : AccessibilityService() {
    companion object {
        @Volatile var instance: YaProAccessibilityService? = null
        @Volatile var lastEventAt: Long = 0
        var onEvent: (() -> Unit)? = null
        @Volatile var stopRequested: Boolean = false
        @Volatile var collecting: Boolean = false
        @Volatile var ownUntil: Long = 0
    }

    val mainHandler = android.os.Handler(android.os.Looper.getMainLooper())
    val overlay by lazy { Overlay(this) }

    override fun onServiceConnected() { instance = this }
    override fun onUnbind(intent: android.content.Intent?): Boolean { instance = null; return super.onUnbind(intent) }
    override fun onInterrupt() {}
    override fun onAccessibilityEvent(e: AccessibilityEvent?) {
        if (e?.eventType == AccessibilityEvent.TYPE_TOUCH_INTERACTION_START) {
            // касание пользователя во время сбора (не наш жест) -> остановка
            if (collecting && System.currentTimeMillis() > ownUntil) stopRequested = true
            return
        }
        lastEventAt = System.currentTimeMillis(); onEvent?.invoke()
    }

    private fun clean(s: CharSequence?): String =
        (s?.toString() ?: "").replace(' ', ' ').replace(' ', ' ').replace(' ', ' ').trim()

    /** Снимок: узлы в порядке обхода в глубину. */
    fun snapshot(): String {
        val out = JSONArray()
        val root = rootInActiveWindow ?: return out.toString()
        fun walk(n: AccessibilityNodeInfo) {
            val label = clean(n.contentDescription).ifEmpty { clean(n.text) }
            val r = Rect(); n.getBoundsInScreen(r)
            out.put(JSONObject().put("label", label).put("clickable", n.isClickable).put("scrollable", n.isScrollable)
                .put("bounds", JSONArray(listOf(r.left, r.top, r.right, r.bottom))).put("package", n.packageName?.toString() ?: ""))
            for (i in 0 until n.childCount) n.getChild(i)?.let { walk(it) }
        }
        walk(root)
        return out.toString()
    }

    /** Ждать тишину событий [quietMs] (максимум [maxMs]). */
    fun waitQuiet(quietMs: Long = 400, maxMs: Long = 8000) {
        val start = System.currentTimeMillis()
        while (System.currentTimeMillis() - start < maxMs &&
            System.currentTimeMillis() - lastEventAt < quietMs) Thread.sleep(50)
    }

    /** Сначала ACTION_CLICK по узлу (или ближайшему clickable-предку) в точке, иначе жест. */
    fun tap(x: Float, y: Float, gestureOnly: Boolean = false): Boolean {
        val root = if (gestureOnly) null else rootInActiveWindow
        if (root != null) {
            var best: AccessibilityNodeInfo? = null
            var bestArea = Long.MAX_VALUE
            fun walk(n: AccessibilityNodeInfo) {
                val r = Rect(); n.getBoundsInScreen(r)
                if (r.contains(x.toInt(), y.toInt())) {
                    val a = r.width().toLong() * r.height()
                    if (a <= bestArea) { best = n; bestArea = a }
                }
                for (i in 0 until n.childCount) n.getChild(i)?.let { walk(it) }
            }
            walk(root)
            var n = best
            while (n != null) {
                if (n.isClickable && n.performAction(AccessibilityNodeInfo.ACTION_CLICK)) return true
                n = n.parent
            }
        }
        ownUntil = System.currentTimeMillis() + 2000
        val p = Path().apply { moveTo(x, y) }
        return dispatchGesture(GestureDescription.Builder().addStroke(GestureDescription.StrokeDescription(p, 0, 50)).build(), null, null)
    }

    fun swipe(x1: Float, y1: Float, x2: Float, y2: Float, ms: Long): Boolean {
        ownUntil = System.currentTimeMillis() + ms + 2000
        val p = Path().apply { moveTo(x1, y1); lineTo(x2, y2) }
        return dispatchGesture(GestureDescription.Builder().addStroke(GestureDescription.StrokeDescription(p, 0, ms)).build(), null, null)
    }

    fun back(): Boolean = performGlobalAction(GLOBAL_ACTION_BACK)
}
