import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TasbeeCount extends ChangeNotifier {
  int count = 0;
  static const String _countKey = 'tasbeeh_count';
  static const String _resetAtKey = 'tasbeeh_reset_at';

  /// When the count was last reset (epoch ms), so the watch sync can tell a
  /// reset from counting (wear/SYNC.md).
  int resetAt = 0;

  TasbeeCount() {
    _loadCount();
  }

  Future<void> _loadCount() async {
    final prefs = await SharedPreferences.getInstance();
    count = prefs.getInt(_countKey) ?? 0;
    resetAt = prefs.getInt(_resetAtKey) ?? 0;
    notifyListeners();
  }

  Future<void> _saveCount() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_countKey, count);
  }

  Future<void> increment() async {
    count++;
    await _saveCount();
    notifyListeners();
  }

  Future<void> resetCount() async {
    count = 0;
    resetAt = DateTime.now().millisecondsSinceEpoch;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_resetAtKey, resetAt);
    await _saveCount();
    notifyListeners();
  }

  /// Applies a count that came from the watch.
  Future<void> applySynced(int value, int syncedResetAt) async {
    count = value;
    resetAt = syncedResetAt;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_resetAtKey, resetAt);
    await _saveCount();
    notifyListeners();
  }

  Future<void> setValue(int val) async {
    count = val;
    await _saveCount();
    notifyListeners();
  }

  int get currentStep => count;
}
