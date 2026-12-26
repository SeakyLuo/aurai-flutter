package com.haiskynology.aurai

import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import com.cloudwebrtc.webrtc.video.LocalVideoTrack
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.webrtc.JavaI420Buffer
import org.webrtc.VideoFrame
import java.nio.ByteBuffer

// The processed frame feeds both the encoder and local preview. No UI pixels
// other than the transparent drawing layer enter this processor.
class CameraOverlay : LocalVideoTrack.ExternalVideoFrameProcessing {
    private data class Layer(val w: Int, val h: Int, val rgba: ByteArray)
    @Volatile private var layer: Layer? = null
    private var track: LocalVideoTrack? = null
    private val snapshots = java.util.concurrent.ConcurrentLinkedQueue<MethodChannel.Result>()
    private val main = android.os.Handler(android.os.Looper.getMainLooper())

    private fun capture(result: MethodChannel.Result) {
        snapshots.add(result)
        main.postDelayed({
            if (snapshots.remove(result)) result.error("camera", "Camera frame timed out", null)
        }, 2500)
    }

    private fun snapshot(frame: VideoFrame, result: MethodChannel.Result) {
        val buffer = frame.buffer.toI420()
        if (buffer == null) {
            main.post { result.error("camera", "Could not convert camera frame to I420", null) }
            return
        }
        try {
            fun plane(bytes: ByteBuffer, stride: Int): Map<String, Any> {
                val copy = bytes.duplicate()
                copy.rewind()
                val data = ByteArray(copy.remaining())
                copy.get(data)
                return mapOf("bytes" to data, "bytesPerRow" to stride, "bytesPerPixel" to 1)
            }
            val data = mapOf(
                "format" to android.graphics.ImageFormat.YUV_420_888,
                "width" to buffer.width, "height" to buffer.height, "rotation" to frame.rotation,
                "planes" to listOf(
                    plane(buffer.dataY, buffer.strideY),
                    plane(buffer.dataU, buffer.strideU),
                    plane(buffer.dataV, buffer.strideV)
                )
            )
            main.post { result.success(data) }
        } finally {
            buffer.release()
        }
    }

    companion object {
        fun register(messenger: BinaryMessenger, webRtc: FlutterWebRTCPlugin) {
            val tracks = mutableMapOf<String, CameraOverlay>()
            MethodChannel(messenger, "aurai/camera_overlay").setMethodCallHandler { call, result ->
                val id = call.argument<String>("track")!!
                when (call.method) {
                    "attach" -> {
                        val processor = CameraOverlay()
                        val track = webRtc.getLocalTrack(id) as? LocalVideoTrack
                        if (track == null) {
                            result.error("camera", "Camera track unavailable", null)
                            return@setMethodCallHandler
                        }
                        tracks[id] = processor
                        processor.track = track
                        track.addProcessor(processor)
                    }
                    "snapshot" -> {
                        val processor = tracks[id]
                        if (processor == null) result.success(null) else processor.capture(result)
                        return@setMethodCallHandler
                    }
                    "paint" -> tracks[id]?.layer = call.argument<ByteArray>("rgba")?.let {
                        Layer(call.argument<Int>("width")!!, call.argument<Int>("height")!!, it)
                    }
                    "detach" -> tracks.remove(id)?.let { processor ->
                        processor.track?.removeProcessor(processor)
                        while (true) {
                            val request = processor.snapshots.poll() ?: break
                            request.success(null)
                        }
                        processor.track = null
                        processor.layer = null
                    }
                    else -> {
                        result.notImplemented()
                        return@setMethodCallHandler
                    }
                }
                result.success(null)
            }
        }
    }

    override fun onFrame(frame: VideoFrame): VideoFrame {
        snapshots.poll()?.let { snapshot(frame, it) }
        val overlay = layer ?: return frame
        val src = frame.buffer.toI420() ?: return frame
        val w = src.width
        val h = src.height
        val dst = JavaI420Buffer.allocate(w, h)
        val yPlane = dst.dataY
        val uPlane = dst.dataU
        val vPlane = dst.dataV
        val cw = (w+1)/2
        val ch = (h+1)/2
        try {
            copy(src.dataY, src.strideY, yPlane, w, h)
            copy(src.dataU, src.strideU, uPlane, cw, ch)
            copy(src.dataV, src.strideV, vPlane, cw, ch)
        } finally {
            src.release()
        }
        val rgba = overlay.rgba
        val rotated = frame.rotation % 180 != 0
        val stride = overlay.w * 4
        val rw = frame.rotatedWidth
        val rh = frame.rotatedHeight
        // Map sensor coordinates into the upright Flutter overlay.
        val xOffset = IntArray(w) { x ->
            val pos = if (frame.rotation == 180 || frame.rotation == 270) w-1-x else x
            if (rotated) (pos * overlay.h / rh) * stride else (pos * overlay.w / rw) * 4
        }
        for (y in 0 until h) {
            val pos = if (frame.rotation == 90 || frame.rotation == 180) h-1-y else y
            val row = if (rotated) (pos * overlay.w / rw) * 4 else (pos * overlay.h / rh) * stride
            for (x in 0 until w) {
                val i = row + xOffset[x]
                val alpha = rgba[i+3].toInt() and 255
                if (alpha == 0) continue
                val r = rgba[i].toInt() and 255
                val g = rgba[i+1].toInt() and 255
                val b = rgba[i+2].toInt() and 255
                blend(yPlane, y*w+x, alpha, 66*r+129*g+25*b, 16)
                if ((x or y) and 1 == 0) {
                    val uv = (y/2)*cw+x/2
                    blend(uPlane, uv, alpha, -38*r-74*g+112*b, 128)
                    blend(vPlane, uv, alpha, 112*r-94*g-18*b, 128)
                }
            }
        }
        return VideoFrame(dst, frame.rotation, frame.timestampNs)
    }

    private fun copy(src: ByteBuffer, stride: Int, dst: ByteBuffer, width: Int, height: Int) {
        if (stride == width) {
            src.limit(width*height)
            dst.put(src)
        } else {
            for (row in 0 until height) {
                src.limit(row*stride+width)
                src.position(row*stride)
                dst.put(src)
            }
        }
        dst.rewind()
    }

    private fun blend(plane: ByteBuffer, index: Int, a: Int, rgb: Int, bias: Int) {
        val old = plane.get(index).toInt() and 255
        val value = (rgb + 128 shr 8) + (bias*a + old*(255-a)+127)/255
        plane.put(index, value.coerceIn(0,255).toByte())
    }
}
