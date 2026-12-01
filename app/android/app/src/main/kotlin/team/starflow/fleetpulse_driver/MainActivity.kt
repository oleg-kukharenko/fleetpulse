package team.starflow.fleetpulse_driver

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Channel "fleetpulse/session": runtime permissions and the foreground
// service that keeps the BLE gateway running in the background (ADR 0004).
class MainActivity : FlutterActivity() {
    private var pendingPermissions: MethodChannel.Result? = null

    private fun neededPermissions(): Array<String> {
        val list = mutableListOf<String>()
        if (Build.VERSION.SDK_INT >= 31) {
            list += Manifest.permission.BLUETOOTH_SCAN
            list += Manifest.permission.BLUETOOTH_CONNECT
        } else {
            list += Manifest.permission.ACCESS_FINE_LOCATION
        }
        // Android 13+: without it the service runs, but its notification is hidden.
        if (Build.VERSION.SDK_INT >= 33) list += Manifest.permission.POST_NOTIFICATIONS
        return list.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }.toTypedArray()
    }

    private fun bluetoothGranted(): Boolean {
        val bt = if (Build.VERSION.SDK_INT >= 31) {
            listOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
        } else {
            listOf(Manifest.permission.ACCESS_FINE_LOCATION)
        }
        return bt.all { checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == PERMISSIONS_REQUEST) {
            pendingPermissions?.success(bluetoothGranted())
            pendingPermissions = null
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fleetpulse/session")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "requestPermissions" -> {
                            val missing = neededPermissions()
                            if (missing.isEmpty() || pendingPermissions != null) {
                                result.success(bluetoothGranted())
                            } else {
                                pendingPermissions = result
                                requestPermissions(missing, PERMISSIONS_REQUEST)
                            }
                        }
                        "startService" -> {
                            val text = call.argument<String>("text") ?: ""
                            startForegroundService(
                                Intent(this, SessionService::class.java).putExtra(SessionService.EXTRA_TEXT, text))
                            result.success(true)
                        }
                        "stopService" -> {
                            stopService(Intent(this, SessionService::class.java))
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    // e.g. ForegroundServiceStartNotAllowedException while not visible
                    result.error("session", e.toString(), null)
                }
            }
    }

    companion object {
        private const val PERMISSIONS_REQUEST = 1
    }
}
