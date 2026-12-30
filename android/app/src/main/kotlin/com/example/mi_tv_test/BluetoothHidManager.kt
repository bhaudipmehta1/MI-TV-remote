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
    private val onStateChanged: (String, String?) -> Unit
) {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val bluetoothAdapter: BluetoothAdapter? =
        (context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter

    private var hidDevice: BluetoothHidDevice? = null
    private var connectedHost: BluetoothDevice? = null
    private var isRegistered = false

    // Minimal Consumer Control HID Descriptor (Report ID 1, 16-bit Usage up to 0x029C)
    // Covers Power (0x0030), Home (0x0223), Back (0x0224), D-pad/OK (0x0041-0x0045), Vol/Mute (0x00E2-0x00EA)
    private val consumerDescriptor = byteArrayOf(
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
        0xC0.toByte()                       // End Collection
    )

    private val hidCallback = object : BluetoothHidDevice.Callback() {
        override fun onAppStatusChanged(pluggedDevice: BluetoothDevice?, registered: Boolean) {
            isRegistered = registered
            emitState(if (registered) "HID_READY" else "HID_UNREGISTERED", pluggedDevice?.name)
        }

        override fun onConnectionStateChanged(device: BluetoothDevice?, state: Int) {
            when (state) {
                BluetoothProfile.STATE_CONNECTED -> {
                    connectedHost = device
                    emitState("CONNECTED", device?.name)
                }
                BluetoothProfile.STATE_CONNECTING -> emitState("CONNECTING", device?.name)
                BluetoothProfile.STATE_DISCONNECTED -> {
                    if (connectedHost?.address == device?.address) connectedHost = null
                    emitState("DISCONNECTED", device?.name)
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
                    consumerDescriptor
                )
                hidDevice?.registerApp(sdp, null, null, Executors.newSingleThreadExecutor(), hidCallback)
            }
        }

        override fun onServiceDisconnected(profile: Int) {
            hidDevice = null
            connectedHost = null
            isRegistered = false
            emitState("DISCONNECTED", null)
        }
    }

    fun initHid(): Boolean {
        val adapter = bluetoothAdapter ?: return false
        if (!adapter.isEnabled) return false
        if (hidDevice != null && isRegistered) {
            emitState("HID_READY", connectedHost?.name)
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
        }, 60)
        return pressed
    }

    private fun emitState(state: String, deviceName: String?) {
        mainHandler.post { onStateChanged(state, deviceName) }
    }
}
