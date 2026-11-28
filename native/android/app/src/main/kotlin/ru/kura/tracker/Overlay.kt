package ru.kura.tracker

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.Rect
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import org.json.JSONArray

/** Оверлей TYPE_ACCESSIBILITY_OVERLAY (ТЗ 9.1): панель с кнопками и рамки поверх узлов. */
class Overlay(private val svc: YaProAccessibilityService) {
    private val wm = svc.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private var panel: LinearLayout? = null
    private var frames: FrameView? = null
    var onButton: ((String) -> Unit)? = null

    private class Box(val r: Rect, val color: Int, val label: String)

    private inner class FrameView(c: Context) : View(c) {
        var boxes: List<Box> = emptyList()
        private val stroke = Paint().apply { style = Paint.Style.STROKE; strokeWidth = 4f }
        private val txt = Paint().apply { textSize = 28f; isAntiAlias = true }
        override fun onDraw(c: Canvas) {
            for (b in boxes) {
                stroke.color = b.color; txt.color = b.color
                c.drawRect(b.r, stroke)
                if (b.label.isNotEmpty()) c.drawText(b.label, b.r.left.toFloat() + 4, b.r.top.toFloat() - 6, txt)
            }
        }
    }

    private fun lp(touchable: Boolean) = WindowManager.LayoutParams(
        WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.MATCH_PARENT,
        WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
        (if (touchable) 0 else WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE) or
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
        PixelFormat.TRANSLUCENT)

    /** Плашка с текстом и кнопками; перетаскивается за заголовок. */
    fun showPanel(title: String, text: String, buttons: List<String>) {
        svc.mainHandler.post {
            clearPanel()
            val p = LinearLayout(svc).apply {
                orientation = LinearLayout.VERTICAL; setBackgroundColor(Color.argb(235, 30, 30, 30)); setPadding(16, 16, 16, 16)
            }
            val t = TextView(svc).apply { this.text = title; setTextColor(Color.WHITE); textSize = 15f }
            val body = TextView(svc).apply { this.text = text; setTextColor(Color.LTGRAY); textSize = 12f; maxLines = 14 }
            p.addView(t); p.addView(body)
            val row = LinearLayout(svc).apply { orientation = LinearLayout.HORIZONTAL }
            for (b in buttons) row.addView(Button(svc).apply { this.text = b; textSize = 12f; setOnClickListener { onButton?.invoke(b) } })
            p.addView(row)
            val params = WindowManager.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.WRAP_CONTENT,
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE, PixelFormat.TRANSLUCENT).apply { gravity = Gravity.TOP; y = 120 }
            var dy = 0f; var startY = 0
            t.setOnTouchListener { _, e ->
                when (e.action) {
                    MotionEvent.ACTION_DOWN -> { dy = e.rawY; startY = params.y }
                    MotionEvent.ACTION_MOVE -> { params.y = startY + (e.rawY - dy).toInt(); wm.updateViewLayout(p, params) }
                    MotionEvent.ACTION_UP -> if (Math.abs(e.rawY - dy) < 10) body.visibility = if (body.visibility == View.VISIBLE) View.GONE else View.VISIBLE
                }
                true
            }
            wm.addView(p, params); panel = p
        }
    }

    /** boxes: JSON [{l,t,r,b,color,label}] */
    fun highlight(json: String) {
        svc.mainHandler.post {
            val arr = JSONArray(json)
            val list = (0 until arr.length()).map {
                val o = arr.getJSONObject(it)
                Box(Rect(o.getInt("l"), o.getInt("t"), o.getInt("r"), o.getInt("b")), Color.parseColor(o.optString("color", "#00C853")), o.optString("label", ""))
            }
            if (frames == null) { frames = FrameView(svc).also { wm.addView(it, lp(false)) } }
            frames!!.boxes = list; frames!!.invalidate()
        }
    }

    private fun clearPanel() { panel?.let { try { wm.removeView(it) } catch (_: Exception) {} }; panel = null }

    fun clear() {
        svc.mainHandler.post {
            clearPanel()
            frames?.let { try { wm.removeView(it) } catch (_: Exception) {} }; frames = null
        }
    }
}
