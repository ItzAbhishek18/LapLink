import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/device_profile.dart';

/// Paired laptops incl. their access tokens, in the Android Keystore-backed secure store.
class ProfileStore {
  static const _s = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static const _kProfiles = 'profiles_v2', _kActive = 'active_v2';

  Future<List<DeviceProfile>> load() async {
    final raw = await _s.read(key: _kProfiles);
    if (raw == null || raw.isEmpty) return [];
    try {
      return DeviceProfile.decodeList(raw);
    } catch (_) {
      return [];
    }
  }

  Future<void> save(List<DeviceProfile> l) =>
      _s.write(key: _kProfiles, value: DeviceProfile.encodeList(l));
  Future<String?> activeId() => _s.read(key: _kActive);
  Future<void> setActive(String? id) => id == null
      ? _s.delete(key: _kActive)
      : _s.write(key: _kActive, value: id);
}
