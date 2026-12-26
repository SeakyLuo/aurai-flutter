package com.haiskynology.aurai

import android.content.Context
import android.graphics.SurfaceTexture
import android.view.TextureView
import com.cloudwebrtc.webrtc.utils.EglUtils
import org.webrtc.EglBase
import org.webrtc.EglRenderer
import org.webrtc.GlRectDrawer
import org.webrtc.VideoTrack

// A second sink for the call's existing track. Never open another camera.
class FloatingCameraView(context: Context, private val track: VideoTrack) :
    TextureView(context), TextureView.SurfaceTextureListener {
    private val renderer = EglRenderer("AuraiFloatingCamera")
    private var attached = false

    init {
        surfaceTextureListener = this
    }

    override fun onSurfaceTextureAvailable(surface: SurfaceTexture, width: Int, height: Int) {
        renderer.init(EglUtils.getRootEglBaseContext(), EglBase.CONFIG_PLAIN, GlRectDrawer())
        renderer.setLayoutAspectRatio(width.toFloat() / height)
        renderer.createEglSurface(surface)
        track.addSink(renderer)
        attached = true
    }

    override fun onSurfaceTextureSizeChanged(surface: SurfaceTexture, width: Int, height: Int) {
        renderer.setLayoutAspectRatio(width.toFloat() / height)
    }

    override fun onSurfaceTextureUpdated(surface: SurfaceTexture) = Unit

    override fun onSurfaceTextureDestroyed(surface: SurfaceTexture): Boolean {
        if (attached) {
            track.removeSink(renderer)
            renderer.release()
            attached = false
        }
        return true
    }
}
