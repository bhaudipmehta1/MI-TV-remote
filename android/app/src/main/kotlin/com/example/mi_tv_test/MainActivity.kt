package com.example.mi_tv_test

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import android.speech.RecognizerIntent
import android.provider.Settings
import android.view.KeyEvent
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    private val btChannelName = "mi_tv_remote/bt_hid"
    private val sysChannelName = "mi_tv_remote/system"
    private val pickMediaRequestCode = 2002
    private val voiceRequestCode = 2003
    private var pendingVoiceResult: MethodChannel.Result? = null

    private lateinit var btManager: BluetoothHidManager
    private lateinit var discoveryManager: TvDiscoveryManager
    private var btChannel: MethodChannel? = null
    private var sysChannel: MethodChannel? = null

    private var pendingMediaResult: MethodChannel.Result? = null
    private var hardwareVolumeKeysEnabled = false

    @SuppressLint("MissingPermission")
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        btChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, btChannelName)
        sysChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, sysChannelName)

        btManager = BluetoothHidManager(this) { state, deviceName, deviceAddress, error ->
            btChannel?.invokeMethod(
                "onBtState",
                mapOf("state" to state, "device" to deviceName, "address" to deviceAddress, "error" to error)
            )
        }

        discoveryManager = TvDiscoveryManager(this) { tvMap ->
            sysChannel?.invokeMethod("onTvDiscovered", tvMap)
        }

        btChannel?.setMethodCallHandler { call, result ->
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
                "sendKeyboardKey" -> {
                    if (!ensureBluetoothPermissions()) {
                        result.error("PERM_NEEDED", "Bluetooth permission required.", null)
                        return@setMethodCallHandler
                    }
                    val modifier = call.argument<Int>("modifier") ?: 0
                    val keyCode = call.argument<Int>("keyCode") ?: 0
                    result.success(btManager.sendKeyboardKey(modifier, keyCode))
                }
                "sendText" -> {
                    if (!ensureBluetoothPermissions()) {
                        result.error("PERM_NEEDED", "Bluetooth permission required.", null)
                        return@setMethodCallHandler
                    }
                    val text = call.argument<String>("text") ?: ""
                    result.success(btManager.sendText(text))
                }
                else -> result.notImplemented()
            }
        }

        sysChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "startNsdScan" -> {
                    discoveryManager.startDiscovery()
                    result.success(true)
                }
                "stopNsdScan" -> {
                    discoveryManager.stopDiscovery()
                    result.success(true)
                }
                "getLocalWifiIp" -> {
                    result.success(discoveryManager.getLocalWifiIp())
                }
                "openCastSettings" -> {
                    result.success(openNativeCastSettings())
                }
                "pickMedia" -> {
                    val mime = call.argument<String>("mimeType") ?: "*/*"
                    pendingMediaResult = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = mime
                    }
                    try {
                        startActivityForResult(intent, pickMediaRequestCode)
                    } catch (e: Exception) {
                        pendingMediaResult = null
                        result.error("PICKER_ERROR", e.message, null)
                    }
                }
                "startVoiceInput" -> {
                    val prompt = call.argument<String>("prompt") ?: "Speak to search on TV"
                    pendingVoiceResult = result
                    val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                        putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                        putExtra(RecognizerIntent.EXTRA_PROMPT, prompt)
                    }
                    try {
                        startActivityForResult(intent, voiceRequestCode)
                    } catch (e: Exception) {
                        pendingVoiceResult = null
                        result.error("VOICE_UNAVAILABLE", "Speech recognition is not available on this phone.", null)
                    }
                }
                "setVolumeKeysEnabled" -> {
                    hardwareVolumeKeysEnabled = call.argument<Boolean>("enabled") ?: false
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        if (hardwareVolumeKeysEnabled) {
            if (keyCode == KeyEvent.KEYCODE_VOLUME_UP) {
                sysChannel?.invokeMethod("onHardwareVolumeKey", "up")
                return true
            }
            if (keyCode == KeyEvent.KEYCODE_VOLUME_DOWN) {
                sysChannel?.invokeMethod("onHardwareVolumeKey", "down")
                return true
            }
        }
        return super.onKeyDown(keyCode, event)
    }

    private fun openNativeCastSettings(): Boolean {
        val intents = listOf(
            Intent(Settings.ACTION_CAST_SETTINGS),
            Intent("android.settings.WIFI_DISPLAY_SETTINGS"),
            Intent("com.samsung.wfd.LAUNCH_WFD_PICKER_DLG"),
            Intent(Settings.ACTION_SETTINGS)
        )
        for (intent in intents) {
            try {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(intent)
                return true
            } catch (_: Exception) {
            }
        }
        return false
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == voiceRequestCode) {
            val res = pendingVoiceResult
            pendingVoiceResult = null
            if (res == null) return
            if (resultCode != Activity.RESULT_OK || data == null) {
                res.success(null)
                return
            }
            val matches = data.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)
            res.success(matches?.firstOrNull())
            return
        }
        if (requestCode == pickMediaRequestCode) {
            val res = pendingMediaResult
            pendingMediaResult = null
            if (res == null) return

            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                res.success(null)
                return
            }

            val uri: Uri = data.data!!
            try {
                val fileName = resolveFileName(uri) ?: "media_file"
                val mimeType = contentResolver.getType(uri) ?: "application/octet-stream"
                val cacheFolder = File(cacheDir, "cast_media").apply { mkdirs() }
                // Clean old cached media files to avoid filling storage
                cacheFolder.listFiles()?.forEach { it.delete() }
                val safeName = fileName.replace(Regex("[^a-zA-Z0-9._-]"), "_")
                val outFile = File(cacheFolder, safeName)

                contentResolver.openInputStream(uri)?.use { input ->
                    FileOutputStream(outFile).use { output ->
                        input.copyTo(output)
                    }
                }

                res.success(
                    mapOf(
                        "path" to outFile.absolutePath,
                        "name" to fileName,
                        "mimeType" to mimeType
                    )
                )
            } catch (e: Exception) {
                res.error("COPY_ERROR", e.message, null)
            }
        }
    }

    private fun resolveFileName(uri: Uri): String? {
        contentResolver.query(uri, null, null, null, null)?.use { cursor ->
            val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
            if (idx >= 0 && cursor.moveToFirst()) {
                return cursor.getString(idx)
            }
        }
        return uri.lastPathSegment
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

    override fun onDestroy() {
        btManager.dispose()
        discoveryManager.stopDiscovery()
        super.onDestroy()
    }
}
