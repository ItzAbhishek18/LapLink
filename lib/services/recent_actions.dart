import 'package:flutter/foundation.dart';

import '../core/recent_list.dart';

/// "Recently used" controls for the Overview tab (kept for the current app session).
class RecentActions extends ChangeNotifier {
  RecentActions._();
  static final RecentActions instance = RecentActions._();

  final RecentList<String> _recent = RecentList<String>(max: 4);
  List<String> get ids => _recent.items;

  void use(String id) {
    _recent.use(id);
    notifyListeners();
  }
}
