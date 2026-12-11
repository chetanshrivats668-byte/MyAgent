import 'dart:io';
import 'package:battery_plus/battery_plus.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:torch_light/torch_light.dart';

/// Real on-device control (Android; iOS returns "unsupported").
///
/// Honest limits (OS-enforced, no app can bypass them):
/// - Rename = Bluetooth device name (Settings "Device name" has no API).
/// - Hotspot = local-only hotspot (internet-sharing toggle needs system rights).
/// - Wi-Fi / mobile-data toggles are blocked since Android 10 — the app opens
///   the system Internet panel for one-tap change + reports live status.
class DeviceControlService {
  static const _ch = MethodChannel('mybot/device');
  static bool get _android => Platform.isAndroid;

  static Future<bool> _btPerms() async {
    var s = await Permission.bluetoothConnect.status;
    if (!s.isGranted) s = await Permission.bluetoothConnect.request();
    return s.isGranted;
  }

  static Future<bool> _locationPerm() async {
    var s = await Permission.location.status;
    if (!s.isGranted) s = await Permission.location.request();
    return s.isGranted;
  }

  // ── Rename (Bluetooth device name) ──────────────────────────────────────
  static Future<String> renameDevice(String name) async {
    final n = name.trim();
    if (n.isEmpty) return 'Give me a name first.';
    if (!_android) return 'Device rename is Android-only.';
    if (!await _btPerms()) return 'Bluetooth permission denied.';
    try {
      final ok = await _ch.invokeMethod<bool>('btRename', {'name': n});
      return ok == true
          ? 'Device renamed to "$n" (Bluetooth name — visible to nearby devices).'
          : 'Rename failed on this device.';
    } on PlatformException catch (e) {
      return 'Rename failed: ${e.message ?? e.code}';
    }
  }

  // ── Bluetooth power ─────────────────────────────────────────────────────
  static Future<String> bluetoothPower(bool on) async {
    if (!_android) return 'Bluetooth control is Android-only.';
    if (!await _btPerms()) return 'Bluetooth permission denied.';
    try {
      final ok = await _ch.invokeMethod<bool>('btPower', {'on': on});
      return ok == true
          ? 'Bluetooth turned ${on ? 'on' : 'off'}.'
          : 'Bluetooth change failed.';
    } on PlatformException catch (e) {
      return 'Bluetooth failed: ${e.message ?? e.code}';
    }
  }

  // ── Hotspot (local-only) ────────────────────────────────────────────────
  static Future<String> hotspot(bool on) async {
    if (!_android) return 'Hotspot control is Android-only.';
    if (on && !await _locationPerm()) {
      return 'Location permission denied (required for hotspot).';
    }
    try {
      if (!on) {
        await _ch.invokeMethod('hotspotStop');
        return 'Hotspot turned off.';
      }
      final res = await _ch.invokeMapMethod<String, dynamic>('hotspotStart');
      final ssid = res?['ssid']?.toString() ?? '?';
      final pass = res?['password']?.toString() ?? '';
      return 'Hotspot ON (local-only, no internet sharing on stock Android).\n'
          'SSID: $ssid${pass.isNotEmpty ? '\nPassword: $pass' : ''}';
    } on PlatformException catch (e) {
      return 'Hotspot failed: ${e.message ?? e.code}. '
          'Full internet-sharing hotspot needs system/carrier rights.';
    }
  }

  // ── Internet / Wi-Fi ────────────────────────────────────────────────────
  static Future<String> internetStatus() async {
    try {
      final results = await Connectivity().checkConnectivity();
      if (results.contains(ConnectivityResult.none) || results.isEmpty) {
        return 'Offline — no internet connection.';
      }
      final kinds = results
          .map((r) => r.toString().split('.').last)
          .toSet()
          .join(', ');
      var wifi = '';
      if (_android) {
        try {
          final on = await _ch.invokeMethod<bool>('wifiEnabled');
          wifi = on == true ? ' (Wi-Fi on)' : ' (Wi-Fi off)';
        } catch (_) {}
      }
      return 'Online via $kinds$wifi.';
    } catch (e) {
      return 'Status check failed: $e';
    }
  }

  /// Wi-Fi/data toggles are OS-blocked — open the system panel instead.
  static Future<String> openInternetPanel() async {
    if (!_android) {
      return 'Open Settings → Wi-Fi to change this (iOS blocks app toggles).';
    }
    try {
      await _ch.invokeMethod('openInternetPanel');
      return 'Opened the system Internet panel — toggle Wi-Fi / data there '
          '(Android blocks apps from flipping it directly).';
    } on PlatformException catch (e) {
      return 'Could not open panel: ${e.message ?? e.code}';
    }
  }

  // ── Flashlight ──────────────────────────────────────────────────────────
  static Future<String> flashlight(bool on) async {
    try {
      if (!await TorchLight.isTorchAvailable()) {
        return 'No flashlight on this device.';
      }
      if (on) {
        await TorchLight.enableTorch();
      } else {
        await TorchLight.disableTorch();
      }
      return 'Flashlight turned ${on ? 'on' : 'off'}.';
    } catch (e) {
      return 'Flashlight failed: $e';
    }
  }

  // ── Battery ─────────────────────────────────────────────────────────────
  static Future<String> battery() async {
    try {
      final level = await Battery().batteryLevel;
      final saver = await Battery().isInBatterySaveMode;
      return 'Battery: $level%${saver ? ' (saver on)' : ''}.';
    } catch (e) {
      return 'Battery check failed: $e';
    }
  }

  // ── Device info ─────────────────────────────────────────────────────────
  static Future<String> deviceInfo() async {
    try {
      final plugin = DeviceInfoPlugin();
      if (_android) {
        final a = await plugin.androidInfo;
        return 'Model: ${a.model} (${a.manufacturer}), '
            'Android ${a.version.release} (SDK ${a.version.sdkInt}), '
            'board ${a.board}.';
      }
      final i = await plugin.iosInfo;
      return 'iPhone: ${i.model}, iOS ${i.systemVersion}, ${i.name}.';
    } catch (e) {
      return 'Device info failed: $e';
    }
  }

  // ── Natural-language parsing (unit-tested) ──────────────────────────────
  static String? parseRename(String text) {
    final m = RegExp(
      r'(?:rename|change\s+(?:device|phone|bluetooth)\s+name|set\s+(?:device|bluetooth)\s+name)\s+(?:(?:my|this|the)\s+)?(?:(?:device|phone)\s+)?(?:to\s+)?(.+)',
      caseSensitive: false,
    ).firstMatch(text.trim());
    if (m == null) return null;
    final name = m.group(1)!.trim().replaceAll(RegExp(r'[.?!]+$'), '');
    return name.isEmpty ? null : name;
  }

  /// true = on, false = off, null = not a hotspot command.
  static bool? parseHotspot(String text) {
    final t = text.trim().toLowerCase();
    if (!t.contains('hotspot') && !t.contains('hot spot')) return null;
    if (RegExp(r'\b(on|enable|start|open)\b').hasMatch(t)) return true;
    if (RegExp(r'\b(off|disable|stop|close)\b').hasMatch(t)) return false;
    return null;
  }

  /// 'status' | 'panel' | null.
  static String? parseInternet(String text) {
    final t = text.trim().toLowerCase();
    final mentions =
        t.contains('wifi') ||
        t.contains('wi-fi') ||
        t.contains('internet') ||
        t.contains('mobile data') ||
        t.contains('data connection') ||
        t.contains('online') ||
        t.contains('offline') ||
        t.contains('connected');
    if (!mentions) return null;
    if (t.contains('status') ||
        t.contains('connected') ||
        t.contains('online') ||
        t.endsWith('?')) {
      return 'status';
    }
    if (RegExp(r'\b(on|off|enable|disable|toggle|turn|switch)\b').hasMatch(t)) {
      return 'panel';
    }
    return 'status';
  }

  /// true = on, false = off, null = not a flashlight command.
  static bool? parseFlashlight(String text) {
    final t = text.trim().toLowerCase();
    if (!t.contains('flashlight') &&
        !t.contains('torch') &&
        !t.contains('flash light')) {
      return null;
    }
    if (RegExp(r'\b(on|enable|start)\b').hasMatch(t)) return true;
    if (RegExp(r'\b(off|disable|stop)\b').hasMatch(t)) return false;
    return null;
  }

  static bool parseBattery(String text) {
    final t = text.trim().toLowerCase();
    return t.contains('battery') &&
        (t.contains('%') ||
            t.contains('level') ||
            t.contains('percent') ||
            t.contains('status') ||
            t.contains('left') ||
            t.endsWith('?'));
  }

  static bool parseDeviceInfo(String text) {
    final t = text.trim().toLowerCase();
    return (t.contains('device info') ||
            t.contains('phone info') ||
            t.contains('phone model') ||
            t.contains('device model') ||
            t.contains('storage left') ||
            t.contains('free storage')) &&
        !t.contains('rename');
  }
}
