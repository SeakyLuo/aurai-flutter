package com.haiskynology.aurai

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

internal object CallPcmOutput {
    private val writer = Executors.newSingleThreadExecutor()
    @Volatile private var current: String? = null
    private var track: AudioTrack? = null
    private var written = 0L

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "aurai/call_pcm").setMethodCallHandler { call, result ->
            val id = call.argument<String>("id")!!
            when (call.method) {
                "start" -> current = id
                "stop" -> if (current == id) current = null
                "write", "drain" -> Unit
                else -> {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
            }
            writer.execute {
                try {
                    when (call.method) {
                        "start" -> {
                            release()
                            if (current == id) start()
                        }
                        "stop" -> if (current == null) release()
                        "write" -> if (current == id) write(id, call.argument<ByteArray>("data")!!)
                        "drain" -> if (current == id) drain(id)
                    }
                    val frames = if (call.method == "write" && current == id) {
                        track!!.playbackHeadPosition
                    } else null
                    result.success(frames)
                } catch (e: Exception) {
                    result.error("audio", "无法播放通话音频", null)
                }
            }
        }
    }

    private fun start() {
        val rate = 24000
        val channel = AudioFormat.CHANNEL_OUT_MONO
        val encoding = AudioFormat.ENCODING_PCM_16BIT
        written = 0
        track = AudioTrack.Builder()
            .setAudioAttributes(AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
            .setAudioFormat(AudioFormat.Builder().setSampleRate(rate)
                .setChannelMask(channel).setEncoding(encoding).build())
            .setTransferMode(AudioTrack.MODE_STREAM)
            .setBufferSizeInBytes(maxOf(4800, AudioTrack.getMinBufferSize(rate, channel, encoding)))
            .build()
        track!!.play()
    }

    private fun write(id: String, bytes: ByteArray) {
        var offset = 0
        while (current == id && offset < bytes.size) {
            val count = track!!.write(bytes, offset, minOf(960, bytes.size - offset), AudioTrack.WRITE_BLOCKING)
            check(count > 0)
            offset += count
            written += count
        }
    }

    private fun drain(id: String) {
        val output = track!!
        val deadline = android.os.SystemClock.elapsedRealtime() + 5000
        while (current == id && output.playbackHeadPosition.toLong() * 2 < written) {
            check(android.os.SystemClock.elapsedRealtime() < deadline)
            Thread.sleep(10)
        }
    }

    private fun release() {
        track?.apply {
            pause()
            flush()
            release()
        }
        track = null
    }
}
