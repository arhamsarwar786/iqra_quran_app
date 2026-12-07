import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SavedPrefernces {
  /// Folder Android does not Auto-Backup (same base as offline recitation).
  static Future<Directory> _noBackupDir() async {
    final support = await getApplicationSupportDirectory();
    final base =
        Platform.isAndroid ? '${support.parent.path}/no_backup' : support.path;
    return Directory(base);
  }

  /// After uninstall, Google Auto Backup can still restore SharedPreferences.
  /// A marker in no_backup is never restored — if it is missing, clear
  /// first-run flags so the home steppers show again on a fresh install.
  static Future<void> ensureFreshInstallPreferences() async {
    try {
      final dir = await _noBackupDir();
      await dir.create(recursive: true);
      final marker = File('${dir.path}/install_marker');
      if (await marker.exists()) return;

      final pref = await SharedPreferences.getInstance();
      await pref.remove('show_tutorials');
      for (final key in pref.getKeys().toList()) {
        if (key.startsWith('tutorial_seen_')) {
          await pref.remove(key);
        }
      }
      await marker.writeAsString(DateTime.now().toIso8601String());
    } catch (_) {}
  }

  static Future<void> _clearAllTutorialSeen(SharedPreferences pref) async {
    for (final key in pref.getKeys().toList()) {
      if (key.startsWith('tutorial_seen_')) {
        await pref.remove(key);
      }
    }
  }
  static setTheme(theme) async {
    final pref = await SharedPreferences.getInstance();
    await pref.setString('theme', jsonEncode(theme));
  }

  static getTheme() async {
    var data;
    final pref = await SharedPreferences.getInstance();
    pref.reload();
    var theme = pref.getString('theme');
    if (theme != null) {
      data = jsonDecode(theme);
    }
    return data;
  }

  ///// Arabic Font Family
  static setArabicFontFamily(theme) async {
    final pref = await SharedPreferences.getInstance();
    await pref.setString('arabicFamily', jsonEncode(theme));
  }

  static getArabicFontFamily() async {
    var data;
    final pref = await SharedPreferences.getInstance();
    pref.reload();
    var fontFamily = pref.getString('arabicFamily');
    if (fontFamily != null) {
      data = jsonDecode(fontFamily);
    }
    return data;
  }

  ///// Arabic Font Size
  static setArabicFontSize(theme) async {
    final pref = await SharedPreferences.getInstance();
    await pref.setString('arabicSize', jsonEncode(theme));
  }

  static getArabicFontSize() async {
    var data;
    final pref = await SharedPreferences.getInstance();
    pref.reload();
    var fontSize = pref.getString('arabicSize');
    if (fontSize != null) {
      data = jsonDecode(fontSize);
    }
    return data;
  }

  ///// Urdu Font Size
  static setUrduFontSize(theme) async {
    final pref = await SharedPreferences.getInstance();
    await pref.setString('urduSize', jsonEncode(theme));
  }

  static getUrduFontSize() async {
    var data;
    final pref = await SharedPreferences.getInstance();
    pref.reload();
    var fontSize = pref.getString('urduSize');
    if (fontSize != null) {
      data = jsonDecode(fontSize);
    }
    return data;
  }

  static setUrduFontFamily(theme) async {
    final pref = await SharedPreferences.getInstance();
    await pref.setString('urduFamily', jsonEncode(theme));
  }

  static getUrduFontFamily() async {
    var data;
    final pref = await SharedPreferences.getInstance();
    pref.reload();
    var fontFamily = pref.getString('urduFamily');
    if (fontFamily != null) {
      data = jsonDecode(fontFamily);
    }
    return data;
  }

  ///// Madhab (Fiqa)
  static setMadhab(String madhab) async {
    final pref = await SharedPreferences.getInstance();
    await pref.setString('madhab', madhab);
  }

  static Future<String> getMadhab() async {
    final pref = await SharedPreferences.getInstance();
    return pref.getString('madhab') ?? 'hanafi';
  }

  ///// Prayer Notifications
  static setPrayerNotificationsEnabled(bool enabled) async {
    final pref = await SharedPreferences.getInstance();
    await pref.setBool('prayer_notifications_enabled', enabled);
  }

  static Future<bool> getPrayerNotificationsEnabled() async {
    final pref = await SharedPreferences.getInstance();
    return pref.getBool('prayer_notifications_enabled') ?? true;
  }

  ///// Prayer Notifications — per-prayer toggles
  static const List<String> prayerKeys = [
    'fajr',
    'zuhr',
    'asr',
    'maghrib',
    'isha'
  ];

  static Future<void> setPrayerNotificationEnabled(
      String prayer, bool enabled) async {
    final pref = await SharedPreferences.getInstance();
    await pref.setBool('notif_$prayer', enabled);
  }

  static Future<bool> getPrayerNotificationEnabled(String prayer) async {
    final pref = await SharedPreferences.getInstance();
    return pref.getBool('notif_$prayer') ?? true;
  }

  /// Returns a map like {'fajr': true, 'zuhr': false, ...}
  static Future<Map<String, bool>> getAllPrayerNotificationToggles() async {
    final pref = await SharedPreferences.getInstance();
    return {
      for (final k in prayerKeys) k: pref.getBool('notif_$k') ?? true,
    };
  }

  ///// Custom Azan Sound
  static Future<void> setCustomAzanPath(String? path) async {
    final pref = await SharedPreferences.getInstance();
    if (path == null) {
      await pref.remove('custom_azan_path');
    } else {
      await pref.setString('custom_azan_path', path);
    }
  }

  static Future<String?> getCustomAzanPath() async {
    final pref = await SharedPreferences.getInstance();
    return pref.getString('custom_azan_path');
  }

  ///// Calculation Method
  static Future<void> setCalculationMethod(String method) async {
    final pref = await SharedPreferences.getInstance();
    await pref.setString('calc_method', method);
  }

  static Future<String> getCalculationMethod() async {
    final pref = await SharedPreferences.getInstance();
    return pref.getString('calc_method') ?? 'karachi';
  }

  ///// Last Read Tracking

  /// Called after the last-read position changes (used by the watch sync).
  static void Function()? onLastReadChanged;

  static setLastRead(Map<String, dynamic> lastReadData) async {
    final pref = await SharedPreferences.getInstance();
    
    // Check if we already have this same item saved, and preserve its offset if so
    String? existingData = pref.getString('lastRead');
    if (existingData != null) {
      Map<String, dynamic> existing = jsonDecode(existingData);
      if (existing['type'] == lastReadData['type'] && 
          existing['id'].toString() == lastReadData['id'].toString()) {
        // Carry over the existing scroll offset so we don't wipe it on screen load
        lastReadData['scrollOffset'] = existing['scrollOffset'];
      }
    }
    
    await pref.setString('lastRead', jsonEncode(lastReadData));
    onLastReadChanged?.call();
  }

  static Future<Map<String, dynamic>?> getLastRead() async {
    final pref = await SharedPreferences.getInstance();
    String? data = pref.getString('lastRead');
    if (data != null) {
      return jsonDecode(data);
    }
    return null;
  }

  static updateLastReadOffset(double offset, {int? ayatNumber}) async {
    final pref = await SharedPreferences.getInstance();
    String? data = pref.getString('lastRead');
    if (data != null) {
      Map<String, dynamic> lastReadData = jsonDecode(data);
      lastReadData['scrollOffset'] = offset;
      if (ayatNumber != null) {
        lastReadData['lastReadAyat'] = ayatNumber;
      }
      await pref.setString('lastRead', jsonEncode(lastReadData));
      onLastReadChanged?.call();
    }
  }

  ///// Translation Selection
  static setSelectedTranslation(String? type) async {
    final pref = await SharedPreferences.getInstance();
    await pref.setString('selectedTranslation', type ?? 'irfan');
  }

  static Future<String> getSelectedTranslation() async {
    final pref = await SharedPreferences.getInstance();
    return pref.getString('selectedTranslation') ?? 'irfan';
  }

  ///// Selected Quran reciter (everyayah folder id)
  static Future<void> setSelectedReciterId(String id) async {
    final pref = await SharedPreferences.getInstance();
    await pref.setString('selected_reciter_id', id);
  }

  static Future<String> getSelectedReciterId() async {
    final pref = await SharedPreferences.getInstance();
    return pref.getString('selected_reciter_id') ?? 'alafasy_128';
  }

  ///// Daily Ayah notification
  static Future<void> setDailyAyahEnabled(bool enabled) async {
    final pref = await SharedPreferences.getInstance();
    await pref.setBool('daily_ayah_enabled', enabled);
  }

  static Future<bool> getDailyAyahEnabled() async {
    final pref = await SharedPreferences.getInstance();
    return pref.getBool('daily_ayah_enabled') ?? true;
  }

  /// "HH:mm", 24-hour.
  static Future<void> setDailyAyahTime(String time) async {
    final pref = await SharedPreferences.getInstance();
    await pref.setString('daily_ayah_time', time);
  }

  static Future<String> getDailyAyahTime() async {
    final pref = await SharedPreferences.getInstance();
    return pref.getString('daily_ayah_time') ?? '08:00';
  }

  ///// Hijri Offset
  static setHijriOffset(int offset) async {
    final pref = await SharedPreferences.getInstance();
    await pref.setInt('hijri_offset', offset);
  }

  static Future<int> getHijriOffset() async {
    final pref = await SharedPreferences.getInstance();
    return pref.getInt('hijri_offset') ?? 0;
  }

  static setHijriManual(bool isManual) async {
    final pref = await SharedPreferences.getInstance();
    await pref.setBool('hijri_manual', isManual);
  }

  static Future<bool> getHijriManual() async {
    final pref = await SharedPreferences.getInstance();
    return pref.getBool('hijri_manual') ?? false;
  }

  static setLastCountry(String country) async {
    final pref = await SharedPreferences.getInstance();
    await pref.setString('last_country', country);
  }

  static Future<String?> getLastCountry() async {
    final pref = await SharedPreferences.getInstance();
    return pref.getString('last_country');
  }

  static setLat(double lat) async {
    final pref = await SharedPreferences.getInstance();
    await pref.setDouble('last_lat', lat);
  }

  static Future<double> getLat() async {
    final pref = await SharedPreferences.getInstance();
    return pref.getDouble('last_lat') ?? 0.0;
  }

  static setLng(double lng) async {
    final pref = await SharedPreferences.getInstance();
    await pref.setDouble('last_lng', lng);
  }

  static Future<double> getLng() async {
    final pref = await SharedPreferences.getInstance();
    return pref.getDouble('last_lng') ?? 0.0;
  }

  ///// App Tutorials
  static Future<void> setShowTutorials(bool show) async {
    final pref = await SharedPreferences.getInstance();
    await pref.setBool('show_tutorials', show);
    if (show) {
      // Re-enable: clear every screen's "seen" flag so guides play again.
      await _clearAllTutorialSeen(pref);
    }
  }

  static Future<bool> getShowTutorials() async {
    final pref = await SharedPreferences.getInstance();
    return pref.getBool('show_tutorials') ?? true; // Default to true on fresh install
  }

  static Future<void> markTutorialSeen(String screenName) async {
    final pref = await SharedPreferences.getInstance();
    await pref.setBool('tutorial_seen_$screenName', true);
  }

  static Future<bool> hasSeenTutorial(String screenName) async {
    final pref = await SharedPreferences.getInstance();
    return pref.getBool('tutorial_seen_$screenName') ?? false;
  }
}
