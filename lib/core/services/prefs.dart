import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Non-secret user preferences.
class Prefs extends ChangeNotifier {
  Prefs._();
  static final Prefs instance = Prefs._();
  late SharedPreferences _p;

  double sensitivity = 1.6;
  bool naturalScroll = false, tapToClick = true, twoFingerRightClick = true;
  Set<String> hiddenTiles = {};
  bool liveTyping = false;
  String voiceLocale = '';
  bool voiceConfirmAll = false;

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    sensitivity = _p.getDouble('sens') ?? 1.6;
    naturalScroll = _p.getBool('natural') ?? false;
    tapToClick = _p.getBool('tap') ?? true;
    hiddenTiles = (_p.getStringList('hidden') ?? const []).toSet();
    liveTyping = _p.getBool('live') ?? false;
    voiceLocale = _p.getString('vloc') ?? '';
    voiceConfirmAll = _p.getBool('vconf') ?? false;
  }

  void update({
    double? sens,
    bool? natural,
    bool? tap,
    Set<String>? hidden,
    bool? live,
    String? voiceLocale,
    bool? voiceConfirmAll,
  }) {
    if (sens != null) {
      sensitivity = sens;
      _p.setDouble('sens', sens);
    }
    if (natural != null) {
      naturalScroll = natural;
      _p.setBool('natural', natural);
    }
    if (tap != null) {
      tapToClick = tap;
      _p.setBool('tap', tap);
    }
    if (hidden != null) {
      hiddenTiles = hidden;
      _p.setStringList('hidden', hidden.toList());
    }
    if (live != null) {
      liveTyping = live;
      _p.setBool('live', live);
    }
    if (voiceLocale != null) {
      this.voiceLocale = voiceLocale;
      _p.setString('vloc', voiceLocale);
    }
    if (voiceConfirmAll != null) {
      this.voiceConfirmAll = voiceConfirmAll;
      _p.setBool('vconf', voiceConfirmAll);
    }
    notifyListeners();
  }
}
