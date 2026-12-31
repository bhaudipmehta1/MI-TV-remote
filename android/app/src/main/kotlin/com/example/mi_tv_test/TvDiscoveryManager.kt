package com.example.mi_tv_test

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.net.wifi.WifiManager
import android.os.Handler
import android.os.Looper
import java.net.InetAddress
import java.util.ArrayDeque

class TvDiscoveryManager(
    private val context: Context,
    private val onTvFound: (Map<String, Any>) -> Unit
) {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val nsdManager = context.getSystemService(Context.NSD_SERVICE) as? NsdManager
    private val wifiManager = context.applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
    private var multicastLock: WifiManager.MulticastLock? = null

    private val activeListeners = mutableListOf<NsdManager.DiscoveryListener>()
    private val resolveQueue = ArrayDeque<NsdServiceInfo>()
    private var isResolving = false
    private var isScanning = false

    fun startDiscovery() {
        stopDiscovery()
        isScanning = true

        try {
            multicastLock = wifiManager?.createMulticastLock("mi_tv_nsd_lock")?.apply {
                setReferenceCounted(false)
                acquire()
            }
        } catch (_: Exception) {
        }

        startServiceType("_androidtvremote2._tcp.")
        startServiceType("_androidtvremote._tcp.")
    }

    fun stopDiscovery() {
        isScanning = false
        synchronized(resolveQueue) {
            resolveQueue.clear()
            isResolving = false
        }
        for (listener in activeListeners) {
            try {
                nsdManager?.stopServiceDiscovery(listener)
            } catch (_: Exception) {
            }
        }
        activeListeners.clear()

        try {
            if (multicastLock?.isHeld == true) {
                multicastLock?.release()
            }
        } catch (_: Exception) {
        }
        multicastLock = null
    }

    private fun startServiceType(serviceType: String) {
        val manager = nsdManager ?: return
        val listener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(regType: String) {}

            override fun onServiceFound(serviceInfo: NsdServiceInfo) {
                if (!isScanning) return
                synchronized(resolveQueue) {
                    resolveQueue.addLast(serviceInfo)
                    if (!isResolving) {
                        resolveNext()
                    }
                }
            }

            override fun onServiceLost(serviceInfo: NsdServiceInfo) {}
            override fun onDiscoveryStopped(serviceType: String) {}
            override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) {
                try {
                    manager.stopServiceDiscovery(this)
                } catch (_: Exception) {
                }
            }

            override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) {
                try {
                    manager.stopServiceDiscovery(this)
                } catch (_: Exception) {
                }
            }
        }

        try {
            activeListeners.add(listener)
            manager.discoverServices(serviceType, NsdManager.PROTOCOL_DNS_SD, listener)
        } catch (_: Exception) {
        }
    }

    @Suppress("DEPRECATION")
    private fun resolveNext() {
        val manager = nsdManager ?: return
        val next = synchronized(resolveQueue) {
            if (resolveQueue.isEmpty() || !isScanning) {
                isResolving = false
                return
            }
            isResolving = true
            resolveQueue.removeFirst()
        }

        try {
            manager.resolveService(next, object : NsdManager.ResolveListener {
                override fun onResolveFailed(serviceInfo: NsdServiceInfo, errorCode: Int) {
                    resolveNext()
                }

                override fun onServiceResolved(serviceInfo: NsdServiceInfo) {
                    val hostAddress = serviceInfo.host?.hostAddress
                    if (!hostAddress.isNullOrBlank()) {
                        val payload = mapOf<String, Any>(
                            "name" to (serviceInfo.serviceName ?: "Android TV"),
                            "host" to hostAddress,
                            "port" to serviceInfo.port,
                            "serviceType" to (serviceInfo.serviceType ?: "")
                        )
                        mainHandler.post { onTvFound(payload) }
                    }
                    resolveNext()
                }
            })
        } catch (_: Exception) {
            resolveNext()
        }
    }

    @Suppress("DEPRECATION")
    fun getLocalWifiIp(): String? {
        try {
            val wifi = wifiManager ?: return null
            if (!wifi.isWifiEnabled) return null
            val ip = wifi.connectionInfo?.ipAddress ?: return null
            if (ip == 0) return null
            val bytes = byteArrayOf(
                (ip and 0xff).toByte(),
                (ip shr 8 and 0xff).toByte(),
                (ip shr 16 and 0xff).toByte(),
                (ip shr 24 and 0xff).toByte()
            )
            return InetAddress.getByAddress(bytes).hostAddress
        } catch (_: Exception) {
        }
        return null
    }
}
