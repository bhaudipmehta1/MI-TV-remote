package com.example.mi_tv_test

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothHidDevice
import android.bluetooth.BluetoothHidDeviceAppSdpSettings
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Handler
import android.os.Looper
import java.util.concurrent.Executors

@SuppressLint("MissingPermission")
class BluetoothHidManager(
    private val context: Context,
    private val onStateChanged: (String, String?, String?, String?) -> Unit
) {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val bluetoothAdapter: BluetoothAdapter? =
        (context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter

    private var hidDevice: BluetoothHidDevice? = null
    private var connectedHost: BluetoothDevice? = null
    private var pendingConnectDevice: BluetoothDevice? = null
    private var isRegistered = false
    private var bondReceiverRegistered = false

    private val compositeDescriptor = byteArrayOf(
        // Report ID 1: Consumer Control
        0x05.toByte(), 0x0C.toByte(),
        0x09.toByte(), 0x01.toByte(),
        0xA1.toByte(), 0x01.toByte(),
        0x85.toByte(), 0x01.toByte(),
        0x19.toByte(), 0x00.toByte(),
        0x2A.toByte(), 0x9C.toByte(), 0x02.toByte(),
        0x15.toByte(), 0x00.toByte(),
        0x26.toByte(), 0x9C.toByte(), 0x02.toByte(),
        0x95.toByte(), 0x01.toByte(),
        0x75.toByte(), 0x10.toByte(),
        0x81.toByte(), 0x00.toByte(),
        0xC0.toByte(),
        // Report ID 2: Standard Keyboard
        0x05.toByte(), 0x01.toByte(),
        0x09.toByte(), 0x06.toByte(),
        0xA1.toByte(), 0x01.toByte(),
        0x85.toByte(), 0x02.toByte(),
        0x05.toByte(), 0x07.toByte(),
        0x19.toByte(), 0xE0.toByte(),
        0x29.toByte(), 0xE7.toByte(),
        0x15.toByte(), 0x00.toByte(),
        0x25.toByte(), 0x01.toByte(),
        0x75.toByte(), 0x01.toByte(),
        0x95.toByte(), 0x08.toByte(),
        0x81.toByte(), 0x02.toByte(),
        0x95.toByte(), 0x01.toByte(),
        0x75.toByte(), 0x08.toByte(),
        0x81.toByte(), 0x01.toByte(),
        0x95.toByte(), 0x06.toByte(),
        0x75.toByte(), 0x08.toByte(),
        0x15.toByte(), 0x00.toByte(),
        0x25.toByte(), 0x65.toByte(),
        0x05.toByte(), 0x07.toByte(),
        0x19.toByte(), 0x00.toByte(),
        0x29.toByte(), 0x65.toByte(),
        0x81.toByte(), 0x00.toByte(),
        0xC0.toByte()
    )

    private val bondReceiver = object : BroadcastReceiver() {
        override fun onReceive(ctx: Context?, intent: Intent?) {
            if (intent?.action != BluetoothDevice.ACTION_BOND_STATE_CHANGED) return
            val device: BluetoothDevice? = intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
            val bondState = intent.getIntExtra(BluetoothDevice.EXTRA_BOND_STATE, BluetoothDevice.ERROR)
            val prevState = intent.getIntExtra(BluetoothDevice.EXTRA_PREVIOUS_BOND_STATE, BluetoothDevice.ERROR)
            val target = pendingConnectDevice
            if (device == null || (target != null && device.address != target.address)) return

            when (bondState) {
                BluetoothDevice.BOND_BONDING -> emitState("PAIRING", device.name, device.address, "Pairing with ${device.name ?: device.address}...")
                BluetoothDevice.BOND_BONDED -> {
                    emitState("CONNECTING", device.name, device.address, "Paired. Connecting HID...")
                    pendingConnectDevice = null
                    connectHidInternal(device)
                }
                BluetoothDevice.BOND_NONE -> {
                    pendingConnectDevice = null
                    val reason = if (prevState == BluetoothDevice.BOND_BONDING) "Pairing failed or was rejected by the TV." else "Device is not paired."
                    emitState("DISCONNECTED", device.name, device.address, reason)
                }
            }
        }
    }

    private val hidCallback = object : BluetoothHidDevice.Callback() {
        override fun onAppStatusChanged(pluggedDevice: BluetoothDevice?, registered: Boolean) {
            isRegistered = registered
            emitState(
                if (registered) "HID_READY" else "HID_UNREGISTERED",
                pluggedDevice?.name,
                pluggedDevice?.address,
                if (registered) null else "Bluetooth HID profile could not register."
            )
        }

        override fun onConnectionStateChanged(device: BluetoothDevice?, state: Int) {
            when (state) {
                BluetoothProfile.STATE_CONNECTED -> {
                    connectedHost = device
                    emitState("CONNECTED", device?.name, device?.address, null)
                }
                BluetoothProfile.STATE_CONNECTING -> emitState("CONNECTING", device?.name, device?.address, "Connecting...")
                BluetoothProfile.STATE_DISCONNECTED -> {
                    if (connectedHost?.address == device?.address) connectedHost = null
                    emitState("DISCONNECTED", device?.name, device?.address, "Disconnected from TV.")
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
            emitState("DISCONNECTED", null, null, "Bluetooth HID service disconnected.")
        }
    }

    private fun ensureBondReceiver() {
        if (!bondReceiverRegistered) {
            context.registerReceiver(bondReceiver, IntentFilter(BluetoothDevice.ACTION_BOND_STATE_CHANGED))
            bondReceiverRegistered = true
        }
    }

    fun initHid(): Boolean {
        ensureBondReceiver()
        val adapter = bluetoothAdapter ?: run {
            emitState("ERROR", null, null, "Bluetooth adapter unavailable on this device.")
            return false
        }
        if (!adapter.isEnabled) {
            emitState("ERROR", null, null, "Bluetooth is turned off. Please enable Bluetooth.")
            return false
        }
        if (hidDevice != null && isRegistered) {
            emitState(
                if (connectedHost != null) "CONNECTED" else "HID_READY",
                connectedHost?.name,
                connectedHost?.address,
                null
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
        ensureBondReceiver()
        val adapter = bluetoothAdapter ?: run {
            emitState("ERROR", null, address, "Bluetooth adapter unavailable.")
            return false
        }
        if (!adapter.isEnabled) {
            emitState("ERROR", null, address, "Turn on Bluetooth before connecting.")
            return false
        }
        val device = try {
            adapter.getRemoteDevice(address)
        } catch (_: IllegalArgumentException) {
            emitState("ERROR", null, address, "Invalid Bluetooth address.")
            return false
        }
        return if (device.bondState == BluetoothDevice.BOND_BONDED) {
            emitState("CONNECTING", device.name, device.address, "Connecting to ${device.name ?: device.address}...")
            connectHidInternal(device)
        } else {
            pendingConnectDevice = device
            emitState("PAIRING", device.name, device.address, "Starting Bluetooth pairing with ${device.name ?: device.address}...")
            val started = device.createBond()
            if (!started) {
                pendingConnectDevice = null
                emitState("DISCONNECTED", device.name, device.address, "Could not start pairing. Ensure TV is in pairing mode.")
            }
            started
        }
    }

    private fun connectHidInternal(device: BluetoothDevice): Boolean {
        val hid = hidDevice ?: run {
            initHid()
            emitState("CONNECTING", device.name, device.address, "Initializing Bluetooth HID profile...")
            return false
        }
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
        mainHandler.postDelayed({ hid.sendReport(host, 1, byteArrayOf(0x00, 0x00)) }, 55)
        return pressed
    }

    fun sendKeyboardKey(modifier: Int, hidKeyCode: Int): Boolean {
        val hid = hidDevice ?: return false
        val host = connectedHost ?: return false
        val report = byteArrayOf((modifier and 0xFF).toByte(), 0x00, (hidKeyCode and 0xFF).toByte(), 0x00, 0x00, 0x00, 0x00, 0x00)
        val pressed = hid.sendReport(host, 2, report)
        mainHandler.postDelayed({ hid.sendReport(host, 2, ByteArray(8)) }, 55)
        return pressed
    }

    fun sendText(text: String): Boolean {
        val hid = hidDevice ?: return false
        val host = connectedHost ?: return false
        ioExecutor.execute {
            for (ch in text) {
                val mapped = asciiToHid(ch) ?: continue
                val report = byteArrayOf(mapped.first.toByte(), 0x00, mapped.second.toByte(), 0x00, 0x00, 0x00, 0x00, 0x00)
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
            else -> null
        }
    }

    fun dispose() {
        if (bondReceiverRegistered) {
            try { context.unregisterReceiver(bondReceiver) } catch (_: Exception) {}
            bondReceiverRegistered = false
        }
    }

    private fun emitState(state: String, deviceName: String?, deviceAddress: String?, error: String?) {
        mainHandler.post { onStateChanged(state, deviceName, deviceAddress, error) }
    }
}
