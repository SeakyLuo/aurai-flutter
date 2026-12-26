package com.haiskynology.aurai

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.SystemClock
import android.provider.Settings
import android.view.*
import android.widget.Chronometer
import android.widget.ImageView
import android.widget.LinearLayout
import kotlin.math.abs
import kotlin.math.roundToInt

class CallFloatingWindow(private val context: Context) {
    private val manager = context.getSystemService(WindowManager::class.java)
    private val density = context.resources.displayMetrics.density
    private fun dp(value: Int) = (density * value).roundToInt()
    private var card: LinearLayout? = null
    private var x = -1
    private var y = dp(12)

    fun hide() {
        card?.let { manager.removeViewImmediate(it) }
        card = null
    }

    fun show(avatar: Bitmap, backdrop: Bitmap, started: Long, name: String, camera: org.webrtc.VideoTrack?, expand: () -> Unit) {
        if (card != null || !Settings.canDrawOverlays(context)) return
        val metrics = context.resources.displayMetrics
        val width = dp(108)
        val height = dp(153)
        val maxX = (metrics.widthPixels - width - dp(12)).coerceAtLeast(0)
        val maxY = (metrics.heightPixels - height - dp(72)).coerceAtLeast(0)
        if (x < 0) x = maxX
        val params = WindowManager.LayoutParams(
            width, height,
            if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            else WindowManager.LayoutParams.TYPE_PHONE,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.LEFT
            x = this@CallFloatingWindow.x.coerceAtMost(maxX)
            y = this@CallFloatingWindow.y.coerceAtMost(maxY)
        }
        val view = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            clipToOutline = true
            outlineProvider = object : ViewOutlineProvider() {
                override fun getOutline(view: View, outline: android.graphics.Outline) {
                    outline.setRoundRect(0, 0, view.width, view.height, dp(15).toFloat())
                }
            }
            elevation = dp(10).toFloat()
            if (camera != null) {
                setBackgroundColor(Color.BLACK)
                contentDescription = "返回视频通话"
                addView(FloatingCameraView(context, camera), width, height)
            } else {
                background = android.graphics.drawable.BitmapDrawable(resources, backdrop)
                addView(ImageView(context).apply {
                    setImageBitmap(avatar)
                    scaleType = ImageView.ScaleType.CENTER_CROP
                    background = GradientDrawable().apply {
                        shape = GradientDrawable.OVAL
                        setColor(Color.BLACK)
                    }
                    clipToOutline = true
                    contentDescription = "返回与${name}的通话"
                }, dp(52), dp(52))
                addView(Chronometer(context).apply {
                    setTextColor(Color.WHITE)
                    gravity = Gravity.CENTER
                    includeFontPadding = false
                    setTextSize(android.util.TypedValue.COMPLEX_UNIT_DIP, 16f)
                    typeface = android.graphics.Typeface.create("sans-serif-medium", 0)
                    fontFeatureSettings = "tnum"
                    setPadding(0, dp(8), 0, 0)
                    base = SystemClock.elapsedRealtime() - (System.currentTimeMillis() - started)
                    start()
                }, LinearLayout.LayoutParams.MATCH_PARENT, dp(28))
            }
            setOnClickListener {
                context.startActivity(Intent(context, MainActivity::class.java).addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP
                ))
                expand()
            }
        }
        val slop = ViewConfiguration.get(context).scaledTouchSlop
        var downX = 0f
        var downY = 0f
        var left = 0
        var top = 0
        var dragged = false
        view.setOnTouchListener { v, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    downX = event.rawX
                    downY = event.rawY
                    left = params.x
                    top = params.y
                    dragged = false
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - downX
                    val dy = event.rawY - downY
                    if (abs(dx) > slop || abs(dy) > slop) dragged = true
                    if (dragged) {
                        x = (left + dx.roundToInt()).coerceIn(0, maxX)
                        y = (top + dy.roundToInt()).coerceIn(0, maxY)
                        params.x = x
                        params.y = y
                        manager.updateViewLayout(v, params)
                    }
                }
                MotionEvent.ACTION_UP -> if (!dragged) v.performClick()
            }
            true
        }
        manager.addView(view, params)
        card = view
    }
}
