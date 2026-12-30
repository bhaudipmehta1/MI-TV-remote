package com.example.mi_tv_test

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothHidDevice
import android.bluetooth.BluetoothHidDeviceAppSdpSettings
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.Context
import android.os.Handler
import android.os.Looper
import java.util.concurrent.Executors

@SuppressLint("MissingPermission")
class BluetoothHidManager(
    private val context: Context,
    private val onStateChanged: (String, String?, String?) -> Unit
) {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val bluetoothAdapter: BluetoothAdapter? =
        (context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter

    private var hidDevice: BluetoothHidDevice? = null
    private var connectedHost: BluetoothDevice? = null
    private var isRegistered = false

    // Composite HID Descriptor:
    // Report ID 1: Consumer Control (Power, Home, Back, Menu, D-pad, OK, Vol, Ch, Media)
    // Report ID 2: Standard Keyboard (Digits 0-9, Letters, Enter, Esc, Backspace, Symbols)
    private val compositeDescriptor = byteArrayOf(
        // --- Report ID 1: Consumer Control ---
        0x05.toByte(), 0x0C.toByte(),       // Usage Page (Consumer)
        0x09.toByte(), 0x01.toByte(),       // Usage (Consumer Control)
        0xA1.toByte(), 0x01.toByte(),       // Collection (Application)
        0x85.toByte(), 0x01.toByte(),       //   Report ID (1)
        0x19.toByte(), 0x00.toByte(),       //   Usage Minimum (0x00)
        0x2A.toByte(), 0x9C.toByte(), 0x02.toByte(), // Usage Maximum (0x029C)
        0x15.toByte(), 0x00.toByte(),       //   Logical Minimum (0)
        0x26.toByte(), 0x9C.toByte(), 0x02.toByte(), // Logical Maximum (0x029C)
        0x95.toByte(), 0x01.toByte(),       //   Report Count (1)
        0x75.toByte(), 0x10.toByte(),       //   Report Size (16 bits)
        0x81.toByte(), 0x00.toByte(),       //   Input (Data, Array, Abs)
        0xC0.toByte(),                      // End Collection

        // --- Report ID 2: Keyboard ---
        0x05.toByte(), 0x01.toByte(),       // Usage Page (Generic Desktop)
        0x09.toByte(), 0x06.toByte(),       // Usage (Keyboard)
        0xA1.toByte(), 0x01.toByte(),       // Collection (Application)
        0x85.toByte(), 0x02.toByte(),       //   Report ID (2)
        0x05.toByte(), 0x07.toByte(),       //   Usage Page (Key Codes)
        0x19.toByte(), 0xE0.toByte(),       //   Usage Minimum (224)
        0x29.toByte(), 0xE7.toByte(),       //   Usage Maximum (231)
        0x15.toByte(), 0x00.toByte(),       //   Logical Minimum (0)
        0x25.toByte(), 0x01.toByte(),       //   Logical Maximum (1)
        0x75.toByte(), 0x01.toByte(),       //   Report Size (1)
        0x95.toByte(), 0x08.toByte(),       //   Report Count (8) - Modifiers
        0x81.toByte(), 0x02.toByte(),       //   Input (Data, Variable, Absolute)
        0x95.toByte(), 0x01.toByte(),       //   Report Count (1) - Reserved
        0x75.toByte(), 0x08.toByte(),       //   Report Size (8)
        0x81.toByte(), 0x01.toByte(),       //   Input (Constant)
        0x95.toByte(), 0x06.toByte(),       //   Report Count (6) - Keys
        0x75.toByte(), 0x08.toByte(),       //   Report Size (8)
        0x15.toByte(), 0x00.toByte(),       //   Logical Minimum (0)
        0x25.toByte(), 0x65.toByte(),       //   Logical Maximum (101)
        0x05.toByte(), 0x07.toByte(),       //   Usage Page (Key Codes)
        0x19.toByte(), 0x00.toByte(),       //   Usage Minimum (0)
        0x29.toByte(), 0x65.toByte(),       //   Usage Maximum (101)
        0x81.toByte(), 0x00.toByte(),       //   Input (Data, Array)
        0xC0.toByte()                       // End Collection
    )

    private val hidCallback = object : BluetoothHidDevice.Callback() {
        override fun onAppStatusChanged(pluggedDevice: BluetoothDevice?, registered: Boolean) {
            isRegistered = registered
            emitState(
                if (registered) "HID_READY" else "HID_UNREGISTERED",
                pluggedDevice?.name,
                pluggedDevice?.address
            )
        }

        override fun onConnectionStateChanged(device: BluetoothDevice?, state: Int) {
            when (state) {
                BluetoothProfile.STATE_CONNECTED -> {
                    connectedHost = device
                    emitState("CONNECTED", device?.name, device?.address)
                }
                BluetoothProfile.STATE_CONNECTING -> emitState("CONNECTING", device?.name, device?.address)
                BluetoothProfile.STATE_DISCONNECTED -> {
                    if (connectedHost?.address == device?.address) connectedHost = null
                    emitState("DISCONNECTED", device?.name, device?.address)
                }
            }
        }
    }

    private val profileListener = object : BluetoothProfile.ServiceListener {
        override fun onServiceConnected(profile: Int, proxy: BluetoothProfile) {
            if (profile == BluetoothProfile.HID_DEVICE) {
                hidDevice = proxy as BluetoothHidDevice
                val sdp = BluetoothHidDeviceAppSdpSettings(
                    "Mi Pro Remote",
                    "Custom Android TV Remote",
                    "Custom",
                    BluetoothHidDevice.SUBCLASS2_REMOTE_CONTROL,
                    compositeDescriptor
                )
                hidDevice?.registerApp(sdp, null, null, Executors.newSingleThreadExecutor(), hidCallback)
            }
        }

        override fun onServiceDisconnected(profile: Int) {
            hidDevice = null
            connectedHost = null
            isRegistered = false
            emitState("DISCONNECTED", null, null)
        }
    }

    fun initHid(): Boolean {
        val adapter = bluetoothAdapter ?: return false
        if (!adapter.isEnabled) return false
        if (hidDevice != null && isRegistered) {
            emitState(
                if (connectedHost != null) "CONNECTED" else "HID_READY",
                connectedHost?.name,
                connectedHost?.address
            )
            return true
        }
        return adapter.getProfileProxy(context, profileListener, BluetoothProfile.HID_DEVICE)
    }

    fun getPairedDevices(): List<Map<String, String>> {
        val bonded = bluetoothAdapter?.bondedDevices ?: return emptyList()
        return bonded.map {
            mapOf("name" to (it.name ?: "Unknown"), "address" to it.address)
        }
    }

    fun connect(address: String): Boolean {
        val device = bluetoothAdapter?.getRemoteDevice(address) ?: return false
        return hidDevice?.connect(device) ?: false
    }

    fun disconnect(): Boolean {
        val host = connectedHost ?: return false
        return hidDevice?.disconnect(host) ?: false
    }

    fun sendConsumerKey(usageCode: Int): Boolean {
        val hid = hidDevice ?: return false
        val host = connectedHost ?: return false
        val low = (usageCode and 0xFF).toByte()
        val high = ((usageCode shr 8) and 0xFF).toByte()

        val pressed = hid.sendReport(host, 1, byteArrayOf(low, high))
        mainHandler.postDelayed({
            hid.sendReport(host, 1, byteArrayOf(0x00, 0x00))
        }, 55)
        return pressed
    }

    fun sendKeyboardKey(modifier: Int, hidKeyCode: Int): Boolean {
        val hid = hidDevice ?: return false
        val host = connectedHost ?: return false
        val report = byteArrayOf(
            (modifier and 0xFF).toByte(),
            0x00,
            (hidKeyCode and 0xFF).toByte(),
            0x00, 0x00, 0x00, 0x00, 0x00
        )
        val pressed = hid.sendReport(host, 2, report)
        mainHandler.postDelayed({
            hid.sendReport(host, 2, ByteArray(8))
        }, 55)
        return pressed
    }

    fun sendText(text: String): Boolean {
        val hid = hidDevice ?: return false
        val host = connectedHost ?: return false
        ioExecutor.execute {
            for (ch in text) {
                val mapped = asciiToHid(ch) ?: continue
                val report = byteArrayOf(
                    mapped.first.toByte(),
                    0x00,
                    mapped.second.toByte(),
                    0x00, 0x00, 0x00, 0x00, 0x00
                )
                hid.sendReport(host, 2, report)
                Thread.sleep(32)
                hid.sendReport(host, 2, ByteArray(8))
                Thread.sleep(28)
            }
        }
        return true
    }

    private fun asciiToHid(c: Char): Pair<Int, Int>? {
        val shift = 0x02
        return when (c) {
            in 'a'..'z' -> 0 to (0x04 + (c - 'a'))
            in 'A'..'Z' -> shift to (0x04 + (c - 'A'))
            in '1'..'9' -> 0 to (0x1E + (c - '1'))
            '0' -> 0 to 0x27
            ' ' -> 0 to 0x2C
            '\n' -> 0 to 0x28
            '-' -> 0 to 0x2D
            '_' -> shift to 0x2D
            '=' -> 0 to 0x2E
            '+' -> shift to 0x2E
            '.' -> 0 to 0x37
            ',' -> 0 to 0x36
            '/' -> 0 to 0x38
            '?' -> shift to 0x38
            ':' -> shift to 0x33
            ';' -> 0 to 0x33
            '!' -> shift to 0x1E
            '@' -> shift to 0x1F
            '#' -> shift to 0x20
            '$' -> shift to 0x21
            '%' -> shift to 0x22
            '&' -> shift to 0x24
            '*' -> shift to 0x25
            '(' -> shift to 0x26
            ')' -> shift to 0x27
            else -> null
        }
    }

    private fun emitState(state: String, deviceName: String?, deviceAddress: String?) {
        mainHandler.post { onStateChanged(state, deviceName, deviceAddress) }
    }
}
