package ru.kura.tracker

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.TextView
import org.json.JSONArray

/**
 * Оверлей TYPE_ACCESSIBILITY_OVERLAY (ТЗ 9.1):
 *  - облачко со скруглёнными краями: перетаскивается за любое место заголовка,
 *    нажатие на заголовок сворачивает/разворачивает его;
 *  - рамки поверх узлов с подписью «что распознано» над каждой рамкой.
 */
class Overlay(private val svc: YaProAccessibilityService) {
    private val wm = svc.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private val dm = svc.resources.displayMetrics
    private fun dp(v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, dm)
    private fun dpi(v: Float) = dp(v).toInt()

    private var panel: LinearLayout? = null
    private var panelParams: WindowManager.LayoutParams? = null
    private var titleView: TextView? = null
    private var bodyView: TextView? = null
    private var buttonsRow: LinearLayout? = null
    private var collapsed = false
    private var curTitle = ""
    private var curText = ""
    private var posX = -1
    private var posY = -1
    private var frames: FrameView? = null
    var onButton: ((String) -> Unit)? = null

    private class Box(val r: Rect, val color: Int, val label: String)

    private inner class FrameView(c: Context) : View(c) {
        var boxes: List<Box> = emptyList()
        private val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeWidth = dp(2f) }
        private val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
        private val txt = Paint(Paint.ANTI_ALIAS_FLAG).apply { textSize = dp(11f); typeface = Typeface.DEFAULT_BOLD }
        private val loc = IntArray(2)

        override fun onDraw(c: Canvas) {
            // Координаты узлов — экранные; окно оверлея может начинаться не с (0,0)
            // (строка состояния, вырез), поэтому вычитаем его положение на экране.
            getLocationOnScreen(loc)
            c.save()
            c.translate(-loc[0].toFloat(), -loc[1].toFloat())
            val padX = dp(5f); val padY = dp(3f)
            val fm = txt.fontMetrics
            val th = fm.descent - fm.ascent
            for (b in boxes) {
                stroke.color = b.color
                c.drawRect(b.r, stroke)
                if (b.label.isEmpty()) continue
                val maxW = (dm.widthPixels - dp(8f))
                var text = b.label
                while (text.length > 4 && txt.measureText(text) + 2 * padX > maxW) text = text.dropLast(2)
                if (text != b.label) text = text.dropLast(1) + "…"
                val w = txt.measureText(text) + 2 * padX
                val h = th + 2 * padY
                var left = b.r.left.toFloat()
                if (left + w > dm.widthPixels) left = dm.widthPixels - w
                // подпись над рамкой; если сверху нет места — внутри рамки
                var top = b.r.top - h - dp(1f)
                if (top < loc[1]) top = b.r.top.toFloat() + dp(1f)
                fill.color = b.color
                c.drawRoundRect(RectF(left, top, left + w, top + h), h / 2, h / 2, fill)
                txt.color = if (isLight(b.color)) Color.BLACK else Color.WHITE
                c.drawText(text, left + padX, top + padY - fm.ascent, txt)
            }
            c.restore()
        }

        private fun isLight(col: Int) = (Color.red(col) * 299 + Color.green(col) * 587 + Color.blue(col) * 114) / 1000 > 140
    }

    private fun framesParams() = WindowManager.LayoutParams(
        WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.MATCH_PARENT,
        WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
        WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
        PixelFormat.TRANSLUCENT).apply {
        gravity = Gravity.TOP or Gravity.START
        if (Build.VERSION.SDK_INT >= 28) layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
    }

    private fun rounded(color: Int, radius: Float) = GradientDrawable().apply { setColor(color); cornerRadius = radius }

    private fun chip(label: String) = TextView(svc).apply {
        text = label
        setTextColor(Color.WHITE)
        textSize = 13f
        typeface = Typeface.DEFAULT_BOLD
        gravity = Gravity.CENTER
        background = rounded(if (label == "Стоп" || label == "Закрыть") Color.rgb(198, 40, 40) else Color.rgb(66, 99, 235), dp(16f))
        setPadding(dpi(14f), dpi(8f), dpi(14f), dpi(8f))
        layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT).apply { marginEnd = dpi(8f) }
        setOnClickListener { onButton?.invoke(label) }
    }

    private fun applyCollapsed() {
        titleView?.text = (if (collapsed) "▸ " else "▾ ") + curTitle
        bodyView?.visibility = if (collapsed || curText.isBlank()) View.GONE else View.VISIBLE
        buttonsRow?.visibility = if (collapsed) View.GONE else View.VISIBLE
        titleView?.maxLines = if (collapsed) 1 else 3
    }

    private fun createPanel() {
        val p = LinearLayout(svc).apply {
            orientation = LinearLayout.VERTICAL
            background = rounded(Color.argb(238, 32, 33, 36), dp(22f))
            setPadding(dpi(14f), dpi(10f), dpi(14f), dpi(12f))
            elevation = dp(6f)
        }
        val maxW = (dm.widthPixels * 0.86f).toInt()
        val t = TextView(svc).apply {
            setTextColor(Color.WHITE); textSize = 14f; typeface = Typeface.DEFAULT_BOLD; maxWidth = maxW
        }
        val body = TextView(svc).apply {
            setTextColor(Color.rgb(220, 220, 220)); textSize = 12.5f; maxWidth = maxW; maxLines = 14
            setPadding(0, dpi(4f), 0, dpi(8f))
        }
        val row = LinearLayout(svc).apply { orientation = LinearLayout.VERTICAL }
        p.addView(t); p.addView(body); p.addView(row)

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT, WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT).apply {
            gravity = Gravity.TOP or Gravity.START
            if (posX < 0) { posX = dpi(12f); posY = (dm.heightPixels * 0.62f).toInt() }
            x = posX; y = posY
        }
        // перетаскивание за заголовок; короткое нажатие — свернуть/развернуть
        var downX = 0f; var downY = 0f; var sx = 0; var sy = 0; var moved = false
        t.setOnTouchListener { _, e ->
            when (e.action) {
                MotionEvent.ACTION_DOWN -> { downX = e.rawX; downY = e.rawY; sx = params.x; sy = params.y; moved = false }
                MotionEvent.ACTION_MOVE -> {
                    val dx = e.rawX - downX; val dy = e.rawY - downY
                    if (Math.abs(dx) > dp(6f) || Math.abs(dy) > dp(6f)) moved = true
                    if (moved) {
                        params.x = (sx + dx).toInt().coerceIn(0, dm.widthPixels - dpi(60f))
                        params.y = (sy + dy).toInt().coerceIn(0, dm.heightPixels - dpi(60f))
                        posX = params.x; posY = params.y
                        try { wm.updateViewLayout(p, params) } catch (_: Exception) {}
                    }
                }
                MotionEvent.ACTION_UP -> if (!moved) { collapsed = !collapsed; applyCollapsed() }
            }
            true
        }
        wm.addView(p, params)
        panel = p; panelParams = params; titleView = t; bodyView = body; buttonsRow = row
    }

    /** Облачко с заголовком, текстом и кнопками. Повторный вызов обновляет содержимое на месте. */
    fun showPanel(title: String, text: String, buttons: List<String>) {
        svc.mainHandler.post {
            if (panel == null) createPanel()
            curTitle = title; curText = text.trimEnd()
            bodyView?.text = curText
            buttonsRow?.removeAllViews()
            // кнопки по 3 в ряд
            var line: LinearLayout? = null
            buttons.forEachIndexed { i, b ->
                if (i % 3 == 0) {
                    line = LinearLayout(svc).apply {
                        orientation = LinearLayout.HORIZONTAL
                        setPadding(0, if (i == 0) 0 else dpi(6f), 0, 0)
                    }
                    buttonsRow?.addView(line)
                }
                line?.addView(chip(b))
            }
            applyCollapsed()
        }
    }

    /** boxes: JSON [{l,t,r,b,color,label}] в экранных координатах. */
    fun highlight(json: String) {
        svc.mainHandler.post {
            val arr = JSONArray(json)
            val list = (0 until arr.length()).map {
                val o = arr.getJSONObject(it)
                Box(Rect(o.getInt("l"), o.getInt("t"), o.getInt("r"), o.getInt("b")),
                    Color.parseColor(o.optString("color", "#00C853")), o.optString("label", ""))
            }
            if (frames == null) {
                frames = FrameView(svc).also { wm.addView(it, framesParams()) }
                // облачко должно оставаться поверх рамок
                panel?.let { p -> try { wm.removeView(p); wm.addView(p, panelParams) } catch (_: Exception) {} }
            }
            frames!!.boxes = list
            frames!!.invalidate()
        }
    }

    private fun clearPanel() {
        panel?.let { try { wm.removeView(it) } catch (_: Exception) {} }
        panel = null; panelParams = null; titleView = null; bodyView = null; buttonsRow = null
    }

    fun clear() {
        svc.mainHandler.post {
            clearPanel()
            frames?.let { try { wm.removeView(it) } catch (_: Exception) {} }
            frames = null
        }
    }
}
