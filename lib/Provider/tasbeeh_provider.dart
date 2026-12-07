import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../Models/tasbeeh_model.dart';

class TasbeehProvider extends ChangeNotifier {
  TasbeehModel? _selectedTasbeeh;
  static const String _selectedTasbeehKey = 'selected_tasbeeh';
  // One-time clear of the old “first item auto-selected” default.
  static const String _clearedDefaultKey = 'tasbeeh_cleared_auto_default_v1';

  TasbeehProvider() {
    _loadSelectedTasbeeh();
  }

  TasbeehModel? get selectedTasbeeh => _selectedTasbeeh;

  Future<void> _loadSelectedTasbeeh() async {
    final prefs = await SharedPreferences.getInstance();

    // Drop the previous auto-picked first ayat so default is empty.
    if (prefs.getBool(_clearedDefaultKey) != true) {
      await prefs.remove(_selectedTasbeehKey);
      await prefs.setBool(_clearedDefaultKey, true);
    }

    final tasbeehJson = prefs.getString(_selectedTasbeehKey);
    if (tasbeehJson != null) {
      try {
        _selectedTasbeeh = TasbeehModel.fromJson(json.decode(tasbeehJson));
        notifyListeners();
        return;
      } catch (e) {
        debugPrint('Error loading selected tasbeeh: $e');
        await prefs.remove(_selectedTasbeehKey);
      }
    }

    // Default: nothing selected — user picks a dhikr via +.
    _selectedTasbeeh = null;
    notifyListeners();
  }

  Future<void> setSelectedTasbeeh(TasbeehModel tasbeeh) async {
    _selectedTasbeeh = tasbeeh;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_selectedTasbeehKey, json.encode(tasbeeh.toJson()));
    notifyListeners();
  }

  Future<void> clearSelectedTasbeeh() async {
    _selectedTasbeeh = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_selectedTasbeehKey);
    notifyListeners();
  }

  bool get hasSelectedTasbeeh => _selectedTasbeeh != null;
}
