package com.haiskynology.aurai

import android.app.*
import android.provider.Settings
import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import org.webrtc.VideoTrack
import android.content.*
import android.content.pm.ServiceInfo
import android.os.*
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

class CallProjection : Service() {
    companion object {
        private const val channel = "aurai_call_projection"
        private const val end = "com.haiskynology.aurai.END_SHARED_CALL"
        private lateinit var bridge: MethodChannel
        private var serial = 0L
        private val pending = mutableMapOf<Long, MethodChannel.Result>()
        private const val muteAction = "com.haiskynology.aurai.MUTE_CALL"
        private var current: CallProjection? = null
        private var name: String? = null
        private var avatar: android.graphics.Bitmap? = null
        private var backdrop: android.graphics.Bitmap? = null
        private var started = 0L
        private var muted = false
        private var active = false
        private var observing = false
        private var revision = 0L
        private val handler = Handler(Looper.getMainLooper())
        private var waiting: MethodChannel.Result? = null
        private val waitToken = Any()
        private var settling = false
        private val complete = Runnable {
            settling = false
            handler.removeCallbacksAndMessages(waitToken)
            waiting?.success(revision)
            waiting = null
        }

        fun changed() {
            if (!observing) return
            revision++
            if (waiting != null && !settling) {
                settling = true
                handler.postAtTime(complete, waitToken, SystemClock.uptimeMillis()+48)
            }
        }

        fun updateWindow() {
            current?.syncWindow()
        }

        private fun disable() {
            current?.window?.hide()
            active = false
            pending.values.forEach { it.error("cancelled", "通话已结束", null) }
            pending.clear()
            current = null
            name = null
            avatar = null
            backdrop = null
            muted = false
            observing = false
            complete.run()
        }

        fun register(context: Context, messenger: BinaryMessenger, webRtc: FlutterWebRTCPlugin) {
            bridge = MethodChannel(messenger, "aurai/call_projection")
            bridge.setMethodCallHandler { call, result ->
                val intent = Intent(context, CallProjection::class.java)
                when (call.method) {
                    "cameraCall" -> {
                        val id = call.arguments as String?
                        val service = current
                        if (service == null || (id != null && (!MainActivity.isVisible ||
                                !Settings.canDrawOverlays(context)))) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val track = id?.let { webRtc.getLocalTrack(it)?.track as? VideoTrack }
                        if (id != null && track == null) {
                            result.error("camera", "Camera track unavailable", null)
                            return@setMethodCallHandler
                        }
                        service.window.hide()
                        service.promote(track)
                        service.camera = track
                        service.syncWindow()
                        result.success(true)
                    }
                    "identity" -> {
                        name = call.argument<String>("name")
                        started = call.argument<Long>("started")!!
                        muted = call.argument<Boolean>("muted")!!
                        val bg = call.argument<ByteArray>("background")!!
                        backdrop = android.graphics.BitmapFactory.decodeByteArray(bg, 0, bg.size)
                        val data = call.argument<ByteArray>("avatar")!!
                        avatar = android.graphics.BitmapFactory.decodeByteArray(data, 0, data.size)
                        current?.refresh()
                        result.success(null)
                    }
                    "muted" -> {
                        muted = call.arguments as Boolean
                        current?.refresh()
                        result.success(null)
                    }
                    "start", "voice" -> {
                        intent.putExtra("voice", call.method == "voice")
                        val request = ++serial
                        intent.putExtra("request", request)
                        pending[request] = result
                        intent.putExtra("video", call.argument<Boolean>("video") == true)
                        try {
                            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent)
                            else context.startService(intent)
                        } catch (e: RuntimeException) {
                            pending.remove(request)
                            result.error("projection", e.message, null)
                        }
                    }
                    "stop" -> {
                        disable()
                        context.stopService(intent)
                        result.success(null)
                    }
                    "revision" -> result.success(if (observing) revision else null)
                    "interrupt" -> {
                        complete.run()
                        result.success(null)
                    }
                    "settle" -> {
                        complete.run()
                        waiting = result
                        settling = call.argument<Number>("revision")!!.toLong() != revision
                        val timeout = when {
                            !observing -> 0L
                            settling -> 48L
                            call.argument<Boolean>("watch") == true -> 8000L
                            else -> 320L
                        }
                        handler.postAtTime(complete, waitToken, SystemClock.uptimeMillis()+timeout)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    private var camera: VideoTrack? = null
    private val window by lazy { CallFloatingWindow(this) }

    private fun syncWindow() {
        if (MainActivity.isVisible || !active || video) {
            window.hide()
            return
        }
        if (camera != null && !Settings.canDrawOverlays(this)) {
            stopCamera()
            return
        }
        window.show(avatar ?: return, backdrop ?: return, started, name ?: return, camera) {
            bridge.invokeMethod("expandCall", null)
        }
    }

    private fun promote(track: VideoTrack? = camera) {
        val notification = callNotification(track)
        if (Build.VERSION.SDK_INT >= 30) {
            val types = ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE or
                (if (video) ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION else 0) or
                (if (track != null) ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA else 0)
            startForeground(3817, notification, types)
        } else startForeground(3817, notification)
    }

    private fun stopCamera() {
        window.hide()
        camera = null
        promote()
        bridge.invokeMethod("cameraUnavailable", null)
    }

    private val overlayPermission = AppOpsManager.OnOpChangedListener { _, pkg ->
        if (pkg == packageName) handler.post {
            if (current === this && camera != null && !Settings.canDrawOverlays(this)) stopCamera()
        }
    }

    private val lockReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = endCall()
    }

    private fun endCall() {
        if(active) {
            disable()
            bridge.invokeMethod("hangUp", null)
        }
        stopSelf()
    }

    override fun onCreate() {
        super.onCreate()
        getSystemService(AppOpsManager::class.java).startWatchingMode(
            AppOpsManager.OPSTR_SYSTEM_ALERT_WINDOW, packageName, overlayPermission
        )
        registerReceiver(lockReceiver, IntentFilter(Intent.ACTION_SCREEN_OFF))
    }

    override fun onDestroy() {
        window.hide()
        getSystemService(AppOpsManager::class.java).stopWatchingMode(overlayPermission)
        unregisterReceiver(lockReceiver)
        if (active) {
            disable()
            bridge.invokeMethod("hangUp", null)
        }
        super.onDestroy()
    }

    override fun onBind(intent: Intent?) = null
    override fun onStartCommand(intent: Intent, flags: Int, startId: Int): Int {
        if (intent.action == muteAction) {
            if (active) bridge.invokeMethod("toggleMute", null) else stopSelf()
            return START_NOT_STICKY
        }
        if (intent.action == end) {
            endCall()
            return START_NOT_STICKY
        }
        val result = pending.remove(intent.getLongExtra("request", 0L))
        if (result == null) {
            if (!active) stopSelf(startId)
            return START_NOT_STICKY
        }
        val voice = intent.getBooleanExtra("voice", false)
        val video = intent.getBooleanExtra("video", false)
        try {
            this.voice = voice
            this.video = video
            promote()
            observing = !voice
            if (voice) complete.run()
            current = this
            active = true
            syncWindow()
            result.success(null)
        } catch (e: RuntimeException) {
            result.error("projection", e.message, null)
            stopSelf()
        }
        return START_NOT_STICKY
    }

    private var voice = false
    private var video = false

    private fun refresh() {
        getSystemService(NotificationManager::class.java).notify(3817, callNotification())
    }

    private fun callNotification(track: VideoTrack? = camera): Notification {
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(channel, "AI 通话", NotificationManager.IMPORTANCE_LOW)
            )
            Notification.Builder(this, channel)
        } else Notification.Builder(this)
        val stop = PendingIntent.getService(this, 0, Intent(this, CallProjection::class.java)
            .setAction(end), PendingIntent.FLAG_IMMUTABLE)
        val back = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP), PendingIntent.FLAG_IMMUTABLE)
        val toggle = PendingIntent.getService(this, 0, Intent(this, CallProjection::class.java)
            .setAction(muteAction), PendingIntent.FLAG_IMMUTABLE)
        if (name != null) builder.setWhen(started).setUsesChronometer(true).setLargeIcon(avatar)
        if (track != null) builder.setContentText("视频通话中 · 摄像头已开启")
        else if (!voice) builder.setContentText(if (video) "正在共享屏幕" else "屏幕操作已开启")
        builder.setContentTitle(name ?: "AI 通话中").setOnlyAlertOnce(true)
            .setCategory(Notification.CATEGORY_CALL)
            .setSmallIcon(if (voice) android.R.drawable.sym_action_call else android.R.drawable.ic_menu_view).setOngoing(true).setContentIntent(back)
            .addAction(Notification.Action.Builder(null, "挂断", stop).build())
            .addAction(Notification.Action.Builder(null, if (muted) "取消静音" else "静音", toggle).build())
        if (Build.VERSION.SDK_INT >= 31)
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        return builder.build()
    }
}
