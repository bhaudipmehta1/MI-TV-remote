package com.example.mi_tv_test

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.EventChannel.EventSink
import io.flutter.plugin.common.EventChannel.StreamHandler

class MainActivity : FlutterActivity() {
    private val channelName = "mi_tv_remote/bt_hid"
    private val permissionRequest = 1001
    private val enableRequest = 1002
    private val speechRequest = 1003
    private val micPermissionRequest = 1004
    private val discoverableRequest = 1005
    private lateinit var btManager: BluetoothHidManager
    private var methodChannel: MethodChannel? = null
    private var pendingSpeechResult: MethodChannel.Result? = null
    private var audioRecord: AudioRecord? = null
    private var audioThread: Thread? = null
    private var audioSink: EventSink? = null
    private var audioRunning = false
    private var multicastLock: WifiManager.MulticastLock? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    @SuppressLint("MissingPermission")
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "mi_tv_remote/mic_audio")
            .setStreamHandler(object : StreamHandler {
                override fun onListen(arguments: Any?, events: EventSink?) {
                    audioSink = events
                }

                override fun onCancel(arguments: Any?) {
                    audioSink = null
                    stopAudioCapture()
                }
            })
        btManager = BluetoothHidManager(this) { state, deviceName ->
            methodChannel?.invokeMethod(
                "onBtState",
                mapOf("state" to state, "device" to deviceName)
            )
        }

        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "initHid", "getPairedDevices", "startScan", "pairDevice", "connect",
                "disconnect", "sendKey", "sendText", "sendKeyboardKey", "makeDiscoverable" -> {
                    if (!ensureBluetoothPermissions()) {
                        result.error("PERMISSION_DENIED", "Bluetooth permissions are required. Grant Nearby devices permission and retry.", null)
                        return@setMethodCallHandler
                    }
                    val adapter = (getSystemService(BLUETOOTH_SERVICE) as android.bluetooth.BluetoothManager).adapter
                    if (adapter == null) {
                        result.error("BLUETOOTH_UNAVAILABLE", "This phone does not support Bluetooth.", null)
                        return@setMethodCallHandler
                    }
                    if (!adapter.isEnabled) {
                        startActivityForResult(Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE), enableRequest)
                        result.error("BLUETOOTH_DISABLED", "Turn on Bluetooth in the system prompt, then retry.", null)
                        return@setMethodCallHandler
                    }
                    when (call.method) {
                        "initHid" -> {
                            if (btManager.initHid()) result.success(true)
                            else result.error("HID_UNAVAILABLE", "Bluetooth HID host is not supported or registered on this phone.", null)
                        }
                        "getPairedDevices" -> result.success(btManager.getPairedDevices())
                        "startScan" -> {
                            if (btManager.startDiscovery()) result.success(true)
                            else result.error("SCAN_FAILED", "Bluetooth scanning could not start. Check Nearby devices and Location permissions.", null)
                        }
                        "pairDevice" -> {
                            val address = call.argument<String>("address")
                            if (address.isNullOrBlank()) result.error("INVALID_DEVICE", "A Bluetooth device address is required.", null)
                            else if (btManager.pairDevice(address)) result.success(true)
                            else result.error("PAIRING_FAILED", "Pairing could not start. The TV may be asleep or unreachable.", null)
                        }
                        "connect" -> {
                            val address = call.argument<String>("address")
                            if (address.isNullOrBlank()) result.error("INVALID_DEVICE", "A Bluetooth device address is required.", null)
                            else if (btManager.connect(address)) result.success(true)
                            else result.error("HID_CONNECT_FAILED", "HID connection failed. Confirm the TV is paired and awake.", null)
                        }
                        "disconnect" -> {
                            if (btManager.disconnect()) result.success(true)
                            else result.error("HID_NOT_CONNECTED", "No Bluetooth TV is connected.", null)
                        }
                        "sendKey" -> {
                            if (btManager.sendConsumerKey(call.argument<Int>("usage") ?: 0)) result.success(true)
                            else result.error("HID_NOT_CONNECTED", "Bluetooth HID is not connected or rejected the key.", null)
                        }
                        "sendText" -> {
                            val text = call.argument<String>("text") ?: ""
                            if (btManager.sendText(text)) result.success(true)
                            else result.error("HID_TEXT_FAILED", "Could not type text over Bluetooth HID.", null)
                        }
                        "sendKeyboardKey" -> {
                            if (btManager.sendKeyboardUsage(call.argument<Int>("usage") ?: 0)) result.success(true)
                            else result.error("HID_KEY_UNSUPPORTED", "Bluetooth HID is not connected or this key is unsupported.", null)
                        }
                        "makeDiscoverable" -> {
                            startActivityForResult(Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE).apply {
                                putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, 120)
                            }, discoverableRequest)
                            result.success(true)
                        }
                    }
                }
                "openBluetoothSettings" -> {
                    startActivity(Intent(android.provider.Settings.ACTION_BLUETOOTH_SETTINGS))
                    result.success(true)
                }
                "wifiMulticastLock" -> {
                    val acquire = call.argument<Boolean>("acquire") ?: false
                    val wifi = applicationContext.getSystemService(WIFI_SERVICE) as WifiManager
                    if (acquire) {
                        if (multicastLock?.isHeld != true) {
                            multicastLock = wifi.createMulticastLock("mi-tv-remote-mdns").apply {
                                setReferenceCounted(false)
                                acquire()
                            }
                        }
                    } else {
                        multicastLock?.let { if (it.isHeld) it.release() }
                        multicastLock = null
                    }
                    result.success(true)
                }
                "startMic" -> {
                    if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                        ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.RECORD_AUDIO), micPermissionRequest)
                        result.error("MIC_PERMISSION_DENIED", "Grant microphone permission, then tap Voice Search again.", null)
                    } else {
                        try {
                            startAudioCapture()
                            result.success(true)
                        } catch (error: SecurityException) {
                            result.error("MIC_PERMISSION_DENIED", "Microphone permission is required for TV voice search.", null)
                        } catch (error: IllegalStateException) {
                            result.error("MIC_UNAVAILABLE", "The phone microphone could not be started.", null)
                        }
                    }
                }
                "stopMic" -> {
                    stopAudioCapture()
                    result.success(true)
                }
                "recognizeSpeech" -> {
                    if (pendingSpeechResult != null) {
                        result.error("SPEECH_BUSY", "Speech recognition is already active.", null)
                        return@setMethodCallHandler
                    }
                    if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                        ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.RECORD_AUDIO), micPermissionRequest)
                        result.error("MIC_PERMISSION_DENIED", "Microphone permission is required for voice input.", null)
                        return@setMethodCallHandler
                    }
                    val intent = Intent(android.speech.RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                        putExtra(android.speech.RecognizerIntent.EXTRA_LANGUAGE_MODEL, android.speech.RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                    }
                    if (intent.resolveActivity(packageManager) == null) {
                        result.error("SPEECH_UNAVAILABLE", "No speech recognition service is installed on this phone.", null)
                    } else {
                        pendingSpeechResult = result
                        startActivityForResult(intent, speechRequest)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun startAudioCapture() {
        stopAudioCapture()
        val sampleRate = 16000
        val minimumBuffer = AudioRecord.getMinBufferSize(
            sampleRate,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        )
        if (minimumBuffer <= 0) throw IllegalStateException("Unsupported microphone format")
        val record = AudioRecord(
            MediaRecorder.AudioSource.MIC,
            sampleRate,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
            maxOf(minimumBuffer, 4096)
        )
        if (record.state != AudioRecord.STATE_INITIALIZED) {
            record.release()
            throw IllegalStateException("Microphone initialization failed")
        }
        record.startRecording()
        audioRecord = record
        audioRunning = true
        audioThread = Thread {
            val samples = ShortArray(1024)
            while (audioRunning) {
                val count = record.read(samples, 0, samples.size)
                if (count > 0) {
                    val pcm = ByteArray(count * 2)
                    for (index in 0 until count) {
                        val sample = samples[index].toInt()
                        pcm[index * 2] = sample.toByte()
                        pcm[index * 2 + 1] = (sample shr 8).toByte()
                    }
                    mainHandler.post { audioSink?.success(pcm) }
                } else if (count < 0 && audioRunning) {
                    audioRunning = false
                    mainHandler.post {
                        audioSink?.error("MIC_CAPTURE_FAILED", "Microphone audio capture stopped unexpectedly.", null)
                    }
                    break
                }
            }
        }.apply {
            name = "mi-tv-microphone"
            start()
        }
    }

    private fun stopAudioCapture() {
        audioRunning = false
        audioRecord?.let {
            if (it.recordingState == AudioRecord.RECORDSTATE_RECORDING) it.stop()
            it.release()
        }
        audioRecord = null
        audioThread = null
    }

    private fun ensureBluetoothPermissions(): Boolean {
        val needed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            arrayOf(
                Manifest.permission.BLUETOOTH_CONNECT,
                Manifest.permission.BLUETOOTH_SCAN,
                Manifest.permission.BLUETOOTH_ADVERTISE
            )
        } else {
            arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
        }
        val missing = needed.filter {
            ContextCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED
        }
        if (missing.isNotEmpty()) {
            ActivityCompat.requestPermissions(this, missing.toTypedArray(), permissionRequest)
            return false
        }
        return true
    }

    @Deprecated("Deprecated in Android, retained for Flutter's Activity result flow")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            enableRequest -> if (resultCode != RESULT_OK) {
                methodChannel?.invokeMethod("onBtError", mapOf("code" to "BLUETOOTH_DISABLED", "message" to "Bluetooth was not enabled."))
            }
            discoverableRequest -> if (resultCode != RESULT_OK) {
                methodChannel?.invokeMethod("onBtError", mapOf("code" to "DISCOVERABILITY_DECLINED", "message" to "Phone discoverability was declined."))
            }
            speechRequest -> {
                val result = pendingSpeechResult ?: return
                pendingSpeechResult = null
                if (resultCode == RESULT_OK) {
                    result.success(data?.getStringArrayListExtra(android.speech.RecognizerIntent.EXTRA_RESULTS)?.firstOrNull())
                } else {
                    result.error("SPEECH_CANCELLED", "Speech recognition was cancelled or returned no result.", null)
                }
            }
        }
    }

    override fun onDestroy() {
        stopAudioCapture()
        multicastLock?.let { if (it.isHeld) it.release() }
        if (::btManager.isInitialized) btManager.close()
        super.onDestroy()
    }
}
