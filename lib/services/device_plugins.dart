import 'device_control_service.dart';
import 'plugin_service.dart';

/// Full device-control plugins. System-level actions default to
/// approval-required (autoByDefault = false); read-only ones auto-run.
class DeviceRenamePlugin extends ToolPlugin {
  @override
  String get id => 'device_rename';
  @override
  String get title => 'Rename device';
  @override
  String get description =>
      'Sets the Bluetooth device name (OS exposes no other rename API).';
  @override
  String get usage => 'device_rename {"name":"..."}';
  @override
  bool get autoByDefault => false;

  @override
  Future<PluginResult> run(Map<String, String> args) async {
    final msg = await DeviceControlService.renameDevice(args['name'] ?? '');
    return PluginResult(
      ok:
          !msg.startsWith('Rename failed') &&
          !msg.startsWith('Give me') &&
          !msg.contains('denied'),
      message: msg,
    );
  }
}

class HotspotPlugin extends ToolPlugin {
  @override
  String get id => 'hotspot';
  @override
  String get title => 'Hotspot on/off';
  @override
  String get description =>
      'Local-only hotspot (internet-sharing toggle needs system rights).';
  @override
  String get usage => 'hotspot {"on":"true|false"}';
  @override
  bool get autoByDefault => false;

  @override
  Future<PluginResult> run(Map<String, String> args) async {
    final on = (args['on'] ?? 'true').toLowerCase() == 'true';
    final msg = await DeviceControlService.hotspot(on);
    return PluginResult(
      ok: !msg.contains('failed') && !msg.contains('denied'),
      message: msg,
    );
  }
}

class InternetStatusPlugin extends ToolPlugin {
  @override
  String get id => 'internet_status';
  @override
  String get title => 'Internet status';
  @override
  String get description => 'Reports live connection (Wi-Fi/data/offline).';
  @override
  String get usage => 'internet_status {}';
  @override
  bool get autoByDefault => true;

  @override
  Future<PluginResult> run(Map<String, String> args) async {
    return PluginResult(
      ok: true,
      message: await DeviceControlService.internetStatus(),
    );
  }
}

class FlashlightPlugin extends ToolPlugin {
  @override
  String get id => 'flashlight';
  @override
  String get title => 'Flashlight';
  @override
  String get description => 'Torch on/off.';
  @override
  String get usage => 'flashlight {"on":"true|false"}';
  @override
  bool get autoByDefault => false;

  @override
  Future<PluginResult> run(Map<String, String> args) async {
    final on = (args['on'] ?? 'true').toLowerCase() == 'true';
    final msg = await DeviceControlService.flashlight(on);
    return PluginResult(
      ok: !msg.contains('failed') && !msg.contains('No flashlight'),
      message: msg,
    );
  }
}

class BatteryPlugin extends ToolPlugin {
  @override
  String get id => 'battery';
  @override
  String get title => 'Battery level';
  @override
  String get description => 'Battery % + saver state.';
  @override
  String get usage => 'battery {}';
  @override
  bool get autoByDefault => true;

  @override
  Future<PluginResult> run(Map<String, String> args) async {
    return PluginResult(
      ok: true,
      message: await DeviceControlService.battery(),
    );
  }
}

class DeviceInfoPlugin extends ToolPlugin {
  @override
  String get id => 'device_info';
  @override
  String get title => 'Device info';
  @override
  String get description => 'Model, maker, OS version.';
  @override
  String get usage => 'device_info {}';
  @override
  bool get autoByDefault => true;

  @override
  Future<PluginResult> run(Map<String, String> args) async {
    return PluginResult(
      ok: true,
      message: await DeviceControlService.deviceInfo(),
    );
  }
}

class BluetoothPlugin extends ToolPlugin {
  @override
  String get id => 'bluetooth';
  @override
  String get title => 'Bluetooth on/off';
  @override
  String get description => 'Bluetooth radio toggle.';
  @override
  String get usage => 'bluetooth {"on":"true|false"}';
  @override
  bool get autoByDefault => false;

  @override
  Future<PluginResult> run(Map<String, String> args) async {
    final on = (args['on'] ?? 'true').toLowerCase() == 'true';
    final msg = await DeviceControlService.bluetoothPower(on);
    return PluginResult(
      ok: !msg.contains('failed') && !msg.contains('denied'),
      message: msg,
    );
  }
}
