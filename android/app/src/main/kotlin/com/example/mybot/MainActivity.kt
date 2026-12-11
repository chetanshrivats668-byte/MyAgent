package com.example.mybot

import android.bluetooth.BluetoothManager
import android.content.Context
import android.content.Intent
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channel = "mybot/device"
    private var hotspotReservation: WifiManager.LocalOnlyHotspotReservation? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            channel,
        ).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "btRename" -> {
                        val name = call.argument<String>("name") ?: ""
                        val adapter =
                            (getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter
                        if (adapter == null) {
                            result.success(false)
                        } else {
                            result.success(adapter.setName(name))
                        }
                    }
                    "btPower" -> {
                        val on = call.argument<Boolean>("on") ?: true
                        val adapter =
                            (getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter
                        if (adapter == null) {
                            result.success(false)
                        } else {
                            @Suppress("Deprecation")
                            result.success(if (on) adapter.enable() else adapter.disable())
                        }
                    }
                    "wifiEnabled" -> {
                        val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                        result.success(wm.isWifiEnabled)
                    }
                    "hotspotStart" -> {
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                            result.error("UNSUPPORTED", "Needs Android 8+", null)
                        } else {
                            val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                            wm.startLocalOnlyHotspot(
                                object : WifiManager.LocalOnlyHotspotCallback() {
                                    override fun onStarted(
                                        reservation: WifiManager.LocalOnlyHotspotReservation,
                                    ) {
                                        hotspotReservation = reservation
                                        val config = reservation.softApConfiguration
                                        result.success(
                                            mapOf(
                                                "ssid" to "${config?.ssid}",
                                                "password" to "${config?.passphrase}",
                                            ),
                                        )
                                    }

                                    override fun onFailed(reason: Int) {
                                        result.error("HOTSPOT_FAILED", "reason=$reason", null)
                                    }
                                },
                                Handler(Looper.getMainLooper()),
                            )
                        }
                    }
                    "hotspotStop" -> {
                        try {
                            hotspotReservation?.close()
                        } catch (_: Exception) {
                        }
                        hotspotReservation = null
                        result.success(true)
                    }
                    "openInternetPanel" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                            startActivity(Intent(Settings.Panel.ACTION_INTERNET_CONNECTIVITY))
                        } else {
                            startActivity(Intent(Settings.ACTION_WIRELESS_SETTINGS))
                        }
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: SecurityException) {
                result.error("NO_PERM", e.message, null)
            } catch (e: Exception) {
                result.error("ERR", e.message, null)
            }
        }
    }
}
