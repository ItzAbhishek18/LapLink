import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persistent storage. The access token and everything else lives in the platform
/// secure store (Android Keystore-backed).
class LaplinkStorageService {
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  static const String _tokenKey = 'laplink_access_token';
  static const String _deviceIdKey = 'laplink_device_id';
  static const String _deviceNameKey = 'laplink_device_name';
  static const String _hostKey = 'laplink_server_host';
  static const String _portKey = 'laplink_server_port';
  static const String _laptopNameKey = 'laplink_laptop_name';
  static const String _lastConnectedKey = 'laplink_last_connected';
  static const String _autoReconnectKey = 'laplink_auto_reconnect';
  static const String _qualityKey = 'laplink_screen_quality';
  static const String _scaleKey = 'laplink_screen_scale';
  static const String _fpsKey = 'laplink_screen_fps';

  // Previously hard-coded address, kept only as the first-run default.
  static const String defaultHost = '192.168.1.4';
  static const int defaultPort = 8765;

  Future<void> saveCredentials({
    required String accessToken,
    required String deviceId,
    required String deviceName,
  }) async {
    await _storage.write(key: _tokenKey, value: accessToken);
    await _storage.write(key: _deviceIdKey, value: deviceId);
    await _storage.write(key: _deviceNameKey, value: deviceName);
  }

  Future<String?> getAccessToken() => _storage.read(key: _tokenKey);
  Future<String?> getDeviceId() => _storage.read(key: _deviceIdKey);
  Future<String?> getDeviceName() => _storage.read(key: _deviceNameKey);

  Future<void> clearCredentials() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _deviceIdKey);
    await _storage.delete(key: _deviceNameKey);
    await _storage.delete(key: _laptopNameKey);
    await _storage.delete(key: _lastConnectedKey);
  }

  Future<bool> isPaired() async {
    final token = await getAccessToken();
    return token != null && token.isNotEmpty;
  }

  // ---- server address (editable, persistent) ---------------------------
  Future<String> getHost() async =>
      (await _storage.read(key: _hostKey)) ?? defaultHost;

  Future<int> getPort() async =>
      int.tryParse(await _storage.read(key: _portKey) ?? '') ?? defaultPort;

  Future<void> saveServer(String host, int port) async {
    await _storage.write(key: _hostKey, value: host.trim());
    await _storage.write(key: _portKey, value: port.toString());
  }

  Future<String> getBaseUrl() async => 'http://${await getHost()}:${await getPort()}';

  // ---- misc state -------------------------------------------------------
  Future<String?> getLaptopName() => _storage.read(key: _laptopNameKey);
  Future<void> saveLaptopName(String v) => _storage.write(key: _laptopNameKey, value: v);

  Future<DateTime?> getLastConnected() async {
    final s = await _storage.read(key: _lastConnectedKey);
    return s == null ? null : DateTime.tryParse(s);
  }

  Future<void> saveLastConnected(DateTime t) =>
      _storage.write(key: _lastConnectedKey, value: t.toIso8601String());

  Future<bool> getAutoReconnect() async =>
      (await _storage.read(key: _autoReconnectKey)) != 'false';

  Future<void> setAutoReconnect(bool v) =>
      _storage.write(key: _autoReconnectKey, value: v.toString());

  Future<({int quality, double scale, int fps})> getScreenPrefs() async {
    return (
      quality: int.tryParse(await _storage.read(key: _qualityKey) ?? '') ?? 50,
      scale: double.tryParse(await _storage.read(key: _scaleKey) ?? '') ?? 0.5,
      fps: int.tryParse(await _storage.read(key: _fpsKey) ?? '') ?? 10,
    );
  }

  Future<void> saveScreenPrefs(int quality, double scale, int fps) async {
    await _storage.write(key: _qualityKey, value: quality.toString());
    await _storage.write(key: _scaleKey, value: scale.toString());
    await _storage.write(key: _fpsKey, value: fps.toString());
  }
}
