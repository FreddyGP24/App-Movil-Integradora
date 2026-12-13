package com.lidia.labflow_mobile

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import com.google.firebase.FirebaseApp
import com.google.firebase.messaging.FirebaseMessaging
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val permissionRequests = mutableListOf<MethodChannel.Result>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getToken" -> getPushToken(result)
                "bind" -> {
                    val scope = call.argument<String>("scope")
                    val expiresAt = call.argument<Number>("expiresAt")?.toLong()
                    if (scope == null || expiresAt == null) {
                        result.error("INVALID_PUSH_SCOPE", "Registro de avisos inválido.", null)
                    } else {
                        OrderNotifications.bind(this, scope, expiresAt)
                        result.success(null)
                    }
                }
                "clear" -> {
                    OrderNotifications.clear(this)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun getPushToken(result: MethodChannel.Result) {
        if (FirebaseApp.getApps(this).isEmpty()) {
            result.success(null)
            return
        }
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            if (permissionRequests.isNotEmpty()) {
                permissionRequests.add(result)
            } else if (OrderNotifications.markPermissionRequested(this)) {
                permissionRequests.add(result)
                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), ORDER_PERMISSION)
            } else {
                result.success(null)
            }
            return
        }
        resolvePushToken(listOf(result))
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != ORDER_PERMISSION) return
        val results = permissionRequests.toList()
        permissionRequests.clear()
        resolvePushToken(results)
    }

    private fun resolvePushToken(results: List<MethodChannel.Result>) {
        if (!OrderNotifications.allowed(this)) {
            results.forEach { it.success(null) }
            return
        }
        val messaging = FirebaseMessaging.getInstance()
        messaging.isAutoInitEnabled = true
        messaging.token.addOnCompleteListener { task ->
            val token = if (task.isSuccessful) task.result else null
            results.forEach { it.success(token) }
        }
    }

    private companion object {
        const val CHANNEL = "com.lidia.labflow_mobile/order_push"
        const val ORDER_PERMISSION = 417
    }
}
