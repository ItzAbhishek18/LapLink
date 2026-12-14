import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/io_client.dart';

import '../models/device_profile.dart';
import '../networking/connection_service.dart';
import '../networking/pinned_http.dart';
import '../security/profile_store.dart';

/// All paired laptops (multi-device). Switching activates a different laptop; each keeps its own token and certificate pin.
class DeviceRegistry extends ChangeNotifier {
  DeviceRegistry._();
  static final DeviceRegistry instance = DeviceRegistry._();

  final _store = ProfileStore();
  final ConnectionService link = ConnectionService.instance;
  List<DeviceProfile> profiles = [];
  String? activeId;
  final Map<String, bool> reachable = {};
  bool loaded = false;

  DeviceProfile? get active {
    for (final p in profiles) {
      if (p.agentId == activeId) return p;
    }
    return null;
  }

  Future<void> init() async {
    profiles = await _store.load();
    activeId = await _store.activeId();
    if (active == null && profiles.isNotEmpty)
      activeId = profiles.first.agentId;
    loaded = true;
    link.onMacsLearned = () => _store.save(profiles);
    notifyListeners();
    await link.activate(active);
  }

  Future<void> add(DeviceProfile p) async {
    profiles = [...profiles.where((x) => x.agentId != p.agentId), p];
    await _store.save(profiles);
    await switchTo(p.agentId);
  }

  Future<void> switchTo(String agentId) async {
    activeId = agentId;
    await _store.setActive(agentId);
    notifyListeners();
    await link.activate(active);
  }

  Future<void> rename(String agentId, String label) async {
    for (final p in profiles) {
      if (p.agentId == agentId) p.label = label;
    }
    await _store.save(profiles);
    notifyListeners();
  }

  /// Forget this laptop on the phone. If [tellLaptop], also revoke this phone's token on the laptop (best effort).
  Future<void> remove(String agentId, {bool tellLaptop = true}) async {
    final p = profiles.where((x) => x.agentId == agentId).firstOrNull;
    if (p == null) return;
    if (tellLaptop) {
      final c = IOClient(pinnedHttpClient(p));
      try {
        await c
            .post(
              p.http('/unpair'),
              headers: {'Authorization': 'Bearer ${p.token}'},
            )
            .timeout(const Duration(seconds: 4));
      } catch (_) {
      } finally {
        c.close();
      }
    }
    profiles = profiles.where((x) => x.agentId != agentId).toList();
    await _store.save(profiles);
    final wasActive = activeId == agentId;
    if (wasActive) {
      activeId = profiles.isEmpty ? null : profiles.first.agentId;
      await _store.setActive(activeId);
    }
    notifyListeners();
    if (wasActive) await link.activate(active);
  }

  /// Which laptops answer right now (they need not share a network with each other).
  Future<void> probeAll() async {
    await Future.wait(
      profiles.map((p) async {
        final c = IOClient(
          pinnedHttpClient(p, connectTimeout: const Duration(seconds: 2)),
        );
        try {
          final r = await c
              .get(p.http('/health'))
              .timeout(const Duration(seconds: 3));
          reachable[p.agentId] =
              r.statusCode == 200 &&
              (jsonDecode(r.body) as Map)['application'] == 'LAPLINK';
        } catch (_) {
          reachable[p.agentId] = false;
        } finally {
          c.close();
        }
      }),
    );
    notifyListeners();
  }
}
