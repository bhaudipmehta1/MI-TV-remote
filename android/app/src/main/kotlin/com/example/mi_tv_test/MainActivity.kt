package com.example.mi_tv_test

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "mi_tv_remote/bt_hid"
    private lateinit var btManager: BluetoothHidManager
    private var methodChannel: MethodChannel? = null

    @SuppressLint("MissingPermission")
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)

        btManager = BluetoothHidManager(this) { state, deviceName ->
            methodChannel?.invokeMethod("onBtState", mapOf("state" to state, "device" to deviceName))
        }

        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "initHid" -> {
                    if (!ensureBluetoothPermissions()) {
                        result.error("PERM_NEEDED", "Grant Bluetooth permissions and tap Init again.", null)
                        return@setMethodCallHandler
                    }
                    result.success(btManager.initHid())
                }
                "makeDiscoverable" -> {
                    if (!ensureBluetoothPermissions()) {
                        result.error("PERM_NEEDED", "Grant Bluetooth permissions first.", null)
                        return@setMethodCallHandler
                    }
                    val intent = Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE).apply {
                        putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, 120)
                    }
                    startActivity(intent)
                    result.success(true)
                }
                "getPairedDevices" -> {
                    if (!ensureBluetoothPermissions()) {
                        result.error("PERM_NEEDED", "Bluetooth permission required.", null)
                        return@setMethodCallHandler
                    }
                    result.success(btManager.getPairedDevices())
                }
                "connect" -> {
                    if (!ensureBluetoothPermissions()) {
                        result.error("PERM_NEEDED", "Bluetooth permission required.", null)
                        return@setMethodCallHandler
                    }
                    val addr = call.argument<String>("address") ?: ""
                    result.success(btManager.connect(addr))
                }
                "disconnect" -> {
                    if (!ensureBluetoothPermissions()) {
                        result.error("PERM_NEEDED", "Bluetooth permission required.", null)
                        return@setMethodCallHandler
                    }
                    result.success(btManager.disconnect())
                }
                "sendKey" -> {
                    if (!ensureBluetoothPermissions()) {
                        result.error("PERM_NEEDED", "Bluetooth permission required.", null)
                        return@setMethodCallHandler
                    }
                    val usage = call.argument<Int>("usage") ?: 0
                    result.success(btManager.sendConsumerKey(usage))
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun ensureBluetoothPermissions(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        val needed = arrayOf(
            Manifest.permission.BLUETOOTH_CONNECT,
            Manifest.permission.BLUETOOTH_SCAN,
            Manifest.permission.BLUETOOTH_ADVERTISE
        )
        val missing = needed.filter {
            ContextCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED
        }
        if (missing.isNotEmpty()) {
            ActivityCompat.requestPermissions(this, missing.toTypedArray(), 1001)
            return false
        }
        return true
    }
}
