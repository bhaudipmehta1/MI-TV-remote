package com.example.mi_tv_test

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothHidDevice
import android.bluetooth.BluetoothHidDeviceAppSdpSettings
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.Context
import android.content.BroadcastReceiver
import android.content.Intent
import android.content.IntentFilter
import android.os.Handler
import android.os.Looper
import android.os.Build
import android.content.pm.PackageManager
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
    private var pendingHost: BluetoothDevice? = null
    private var pairingAddress: String? = null
    private var isRegistered = false
    private var receiverRegistered = false
    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                (intent.action == BluetoothDevice.ACTION_FOUND ||
                    intent.action == BluetoothDevice.ACTION_BOND_STATE_CHANGED)
            ) {
                val required = listOf(Manifest.permission.BLUETOOTH_CONNECT) +
                    if (intent.action == BluetoothDevice.ACTION_FOUND) {
                        listOf(Manifest.permission.BLUETOOTH_SCAN)
                    } else {
                        emptyList()
                    }
                if (required.any {
                        context.checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED
                    }
                ) return
            }
            when (intent.action) {
                BluetoothDevice.ACTION_FOUND -> {
                    val device = intent.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE)
                    emitState("DEVICE_FOUND:${device?.address ?: ""}", device?.name)
                }
                BluetoothAdapter.ACTION_DISCOVERY_FINISHED -> emitState("SCAN_FINISHED", null)
                BluetoothDevice.ACTION_BOND_STATE_CHANGED -> {
                    val device = intent.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE)
                    when (intent.getIntExtra(BluetoothDevice.EXTRA_BOND_STATE, BluetoothDevice.ERROR)) {
                        BluetoothDevice.BOND_BONDED -> {
                            emitState("BONDED:${device?.address ?: ""}", device?.name)
                            if (device != null &&
                                (pairingAddress == device.address || pendingHost?.address == device.address)
                            ) {
                                pairingAddress = null
                                connectDevice(device)
                            }
                        }
                        BluetoothDevice.BOND_NONE -> {
                            if (device?.address == pairingAddress) {
                                pairingAddress = null
                                emitState("PAIRING_FAILED", device?.name)
                            }
                        }
                        BluetoothDevice.BOND_BONDING -> {
                            pairingAddress = device?.address
                            emitState("PAIRING", device?.name)
                        }
                    }
                }
                BluetoothAdapter.ACTION_STATE_CHANGED -> {
                    val state = intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, BluetoothAdapter.ERROR)
                    emitState(if (state == BluetoothAdapter.STATE_ON) "BLUETOOTH_ON" else "BLUETOOTH_OFF", null)
                }
            }
        }
    }

    init {
        val filter = IntentFilter().apply {
            addAction(BluetoothDevice.ACTION_FOUND)
            addAction(BluetoothAdapter.ACTION_DISCOVERY_FINISHED)
            addAction(BluetoothDevice.ACTION_BOND_STATE_CHANGED)
            addAction(BluetoothAdapter.ACTION_STATE_CHANGED)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
        } else {
            context.registerReceiver(receiver, filter)
        }
        receiverRegistered = true
    }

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
        0xC0.toByte(),                      // End Collection
        0x05.toByte(), 0x01.toByte(),       // Usage Page (Generic Desktop)
        0x09.toByte(), 0x06.toByte(),       // Usage (Keyboard)
        0xA1.toByte(), 0x01.toByte(),       // Collection (Application)
        0x85.toByte(), 0x02.toByte(),       // Report ID (2)
        0x05.toByte(), 0x07.toByte(),       // Usage Page (Keyboard)
        0x19.toByte(), 0xE0.toByte(),       // Usage Minimum (Left Control)
        0x29.toByte(), 0xE7.toByte(),       // Usage Maximum (Right GUI)
        0x15.toByte(), 0x00.toByte(),
        0x25.toByte(), 0x01.toByte(),
        0x75.toByte(), 0x01.toByte(),
        0x95.toByte(), 0x08.toByte(),
        0x81.toByte(), 0x02.toByte(),       // Modifier bits
        0x95.toByte(), 0x01.toByte(),
        0x75.toByte(), 0x08.toByte(),
        0x81.toByte(), 0x01.toByte(),       // Reserved byte
        0x95.toByte(), 0x06.toByte(),
        0x75.toByte(), 0x08.toByte(),
        0x15.toByte(), 0x00.toByte(),
        0x25.toByte(), 0x65.toByte(),
        0x05.toByte(), 0x07.toByte(),
        0x19.toByte(), 0x00.toByte(),
        0x29.toByte(), 0x65.toByte(),
        0x81.toByte(), 0x00.toByte(),       // Key array
        0xC0.toByte()
    )

    private val hidCallback = object : BluetoothHidDevice.Callback() {
        override fun onAppStatusChanged(pluggedDevice: BluetoothDevice?, registered: Boolean) {
            isRegistered = registered
            emitState(if (registered) "HID_READY" else "HID_UNREGISTERED", pluggedDevice?.name)
            if (registered) {
                (pluggedDevice ?: pendingHost)?.let { connectDevice(it) }
            }
        }

        override fun onConnectionStateChanged(device: BluetoothDevice?, state: Int) {
            when (state) {
                BluetoothProfile.STATE_CONNECTED -> {
                    connectedHost = device
                    pendingHost = null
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
                val accepted = hidDevice?.registerApp(
                    sdp,
                    null,
                    null,
                    Executors.newSingleThreadExecutor(),
                    hidCallback
                ) == true
                if (!accepted) emitState("HID_UNAVAILABLE", null)
            }
        }

        override fun onServiceDisconnected(profile: Int) {
            hidDevice = null
            connectedHost = null
            pendingHost = null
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

    fun startDiscovery(): Boolean {
        val adapter = bluetoothAdapter ?: return false
        if (!adapter.isEnabled) return false
        if (adapter.isDiscovering) adapter.cancelDiscovery()
        return adapter.startDiscovery()
    }

    fun pairDevice(address: String): Boolean {
        val adapter = bluetoothAdapter ?: return false
        if (!adapter.isEnabled) return false
        if (!BluetoothAdapter.checkBluetoothAddress(address)) return false
        val device = adapter.getRemoteDevice(address)
        if (device.bondState == BluetoothDevice.BOND_BONDED) return connectDevice(device)
        if (adapter.isDiscovering) adapter.cancelDiscovery()
        pairingAddress = address
        val started = device.createBond()
        if (!started) pairingAddress = null
        return started
    }

    fun connect(address: String): Boolean {
        if (!BluetoothAdapter.checkBluetoothAddress(address)) return false
        val device = bluetoothAdapter?.getRemoteDevice(address) ?: return false
        return connectDevice(device)
    }

    private fun connectDevice(device: BluetoothDevice): Boolean {
        val hid = hidDevice ?: run {
            pendingHost = device
            emitState("HID_NOT_READY", device.name)
            return true
        }
        if (!isRegistered) {
            pendingHost = device
            emitState("HID_NOT_REGISTERED", device.name)
            return true
        }
        pendingHost = device
        return hid.connect(device)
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

    fun sendText(text: String): Boolean {
        if (text.isEmpty()) return true
        var sent = true
        for (char in text) {
            val upper = char.uppercaseChar()
            val key = when (upper) {
                in 'A'..'Z' -> upper.code - 'A'.code + 4
                in '1'..'9' -> upper.code - '1'.code + 30
                '0' -> 39
                ' ' -> 44
                '.' -> 55
                ',' -> 54
                '-' -> 45
                '_' -> 45
                '\'' -> 52
                '!' -> 30
                '?' -> 56
                else -> return false
            }
            val shifted = char.isUpperCase() || char in "!?_"
            sent = sendKeyboardKey(key, shifted) && sent
            if (!sent) return false
        }
        return sent
    }

    fun sendKeyboardUsage(usage: Int): Boolean = sendKeyboardKey(usage, false)

    private fun sendKeyboardKey(key: Int, shifted: Boolean): Boolean {
        if (key !in 1..0x65) return false
        val hid = hidDevice ?: return false
        val host = connectedHost ?: return false
        if (!isRegistered) return false
        val report = ByteArray(8)
        if (shifted) report[0] = 0x02
        report[2] = key.toByte()
        val pressed = hid.sendReport(host, 2, report)
        hid.sendReport(host, 2, ByteArray(8))
        return pressed
    }

    fun close() {
        if (receiverRegistered) {
            context.unregisterReceiver(receiver)
            receiverRegistered = false
        }
        hidDevice?.let { bluetoothAdapter?.closeProfileProxy(BluetoothProfile.HID_DEVICE, it) }
        hidDevice = null
    }

    private fun emitState(state: String, deviceName: String?) {
        mainHandler.post { onStateChanged(state, deviceName) }
    }
}
