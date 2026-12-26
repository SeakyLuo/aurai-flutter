package com.haiskynology.aurai

import android.Manifest
import android.content.Intent
import android.os.Bundle
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache

class MainActivity : FlutterActivity() {
    private var restoreMiniapp = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        restoreMiniapp = shouldRestoreMiniapp(intent)
        handleNotificationIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        restoreMiniapp = shouldRestoreMiniapp(intent)
        handleNotificationIntent(intent)
    }

    private fun shouldRestoreMiniapp(intent: Intent) =
        intent.action == Intent.ACTION_MAIN &&
            intent.hasCategory(Intent.CATEGORY_LAUNCHER) &&
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0 &&
            !intent.hasExtra("projectId") && !intent.hasExtra("conversationId")

    private fun handleNotificationIntent(intent: Intent) {
        val projectId = intent.getStringExtra("projectId")
        if (projectId != null) {
            intent.removeExtra("projectId")
            AuraiApplication.projectShortcutOpened(projectId)
            return
        }
        val conversationId = intent.getStringExtra("conversationId") ?: return
        intent.removeExtra("conversationId")
        AuraiApplication.notificationOpened(conversationId)
    }

    override fun provideFlutterEngine(context: Context): FlutterEngine =
        FlutterEngineCache.getInstance().get(AuraiApplication.ENGINE_ID)!!

    override fun shouldDestroyEngineWithHost() = false

    override fun onStart() {
        super.onStart()
        isVisible = true
        CallProjection.updateWindow()
        AttentionNotifications.visibilityChanged(this)
    }

    override fun onStop() {
        isVisible = false
        CallProjection.updateWindow()
        AttentionNotifications.visibilityChanged(this)
        super.onStop()
    }

    override fun onResume() {
        super.onResume()
        current = this
        isResumed = true
        val restore = restoreMiniapp
        restoreMiniapp = false
        if (!restore || !MiniappTaskHistory.restore(this)) MiniappTaskHistory.clear(this)
        AgentSessionService.clearFinishedNotification(this)
        val backupStatus = java.io.File(applicationInfo.dataDir, "backup-status.txt")
        if (backupStatus.exists()) {
            android.widget.Toast.makeText(this, backupStatus.readText(), android.widget.Toast.LENGTH_LONG).show()
            backupStatus.delete()
        }
    }

    override fun onPause() {
        isResumed = false
        super.onPause()
    }

    override fun onDestroy() {
        if (current === this) current = null
        super.onDestroy()
    }

    fun setStatusBarVisible(visible: Boolean) {
        val controller = WindowCompat.getInsetsController(window, window.decorView)
        val statusBars = WindowInsetsCompat.Type.statusBars()
        if (visible) controller.show(statusBars) else controller.hide(statusBars)
    }

    fun requestVpnPermission(intent: Intent) {
        startActivityForResult(intent, 1402)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == PreviewImageAccess.REQUEST) PreviewImageAccess.picker?.selected(if (resultCode == RESULT_OK) data?.data else null)
        if (requestCode == ChatFileAccess.REQUEST) ChatFileAccess.picker?.selected(if (resultCode == RESULT_OK) data else null)
        if (requestCode == MiniappFilesAccess.REQUEST) MiniappFilesAccess.picker?.selected(if (resultCode == RESULT_OK) data else null)
        if (requestCode == DocumentAccess.REQUEST) DocumentAccess.picker?.selected(if (resultCode == RESULT_OK) data else null)
        if (requestCode == DocumentAccess.PROJECT_FILES_REQUEST) DocumentAccess.projectFilesPicker?.selectedProjectFiles(if (resultCode == RESULT_OK) data else null)
        if (requestCode == DataManagementAccess.REQUEST) DataManagementAccess.picker?.selected(if (resultCode == RESULT_OK) data?.data else null)
        if (requestCode == 1402) NetworkCaptureAccess.consent(this, resultCode == RESULT_OK)
    }

    fun requestNotificationPermission(reply: (Boolean) -> Unit) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        ) {
            reply(true)
            return
        }
        notificationPermissionReply = reply
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFICATION_PERMISSION_REQUEST)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != NOTIFICATION_PERMISSION_REQUEST) return
        val reply = notificationPermissionReply
        notificationPermissionReply = null
        reply?.invoke(grantResults.single() == PackageManager.PERMISSION_GRANTED)
    }

    companion object {
        var current: MainActivity? = null
            private set
        var isVisible = false
        var isResumed = false
            private set
        private const val NOTIFICATION_PERMISSION_REQUEST = 1108
    }

    private var notificationPermissionReply: ((Boolean) -> Unit)? = null
}
