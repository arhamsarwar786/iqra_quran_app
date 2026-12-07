import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../Helper/preference/saved_preferences.dart';
import '../Models/tasbeeh_model.dart';
import '../Provider/prayer_provider.dart';
import '../Provider/quran_data_provider.dart';
import '../Provider/tasbeeh_provider.dart';
import '../Provider/tasbih_count.dart';
import '../Provider/theme_provider.dart';
import '../main.dart' show objectbox;
import 'daily_ayah_service.dart';

/// Phone side of the phone ⇄ watch sync (wear/SYNC.md).
///
/// Publishes the tasbeeh, last read, settings, location and daily verses to
/// the IQRA watch app through the Wearable Data Layer (native bridge:
/// android/.../WearSync.kt), and applies what the watch sends back. When the
/// app isn't running, PhoneWearListenerService.kt applies watch changes to
/// the same preferences, so the app picks them up on its next start.
///
/// Does nothing on iOS or when no Wear OS watch / Play services are present.
class WearSync {
  WearSync._();

  static const _channel = MethodChannel('com.devsinntechnologies.iqraquran/wear');

  static const _tasbeehPath = '/iqra/tasbeeh';
  static const _lastReadPath = '/iqra/lastRead';
  static const _settingsPath = '/iqra/settings';
  static const _locationPath = '/iqra/location';
  static const _dailyPath = '/iqra/dailyAyah';

  // Last state published or applied, in SYNC.md form plus `updatedAt`.
  // PhoneWearListenerService.kt reads and writes the same keys.
  static const _tasbeehStateKey = 'wear_tasbeeh_state';
  static const _lastReadStateKey = 'wear_lastread_state';
  static const _bgAppliedKey = 'wear_tasbeeh_bg_applied';

  static bool _started = false;
  static bool _available = true;
  static bool _applying = false;

  static late TasbeeCount _count;
  static late TasbeehProvider _tasbeeh;
  static late ThemeProvider _theme;
  static late PrayerProvider _prayer;
  static late QuranDataProvider _quran;

  static Timer? _tasbeehTimer;
  static Timer? _lastReadTimer;
  static Timer? _settingsTimer;
  static List<TasbeehModel>? _catalogue;

  /// Starts syncing. Call once the providers are loaded (MainScreen).
  static Future<void> start(BuildContext context) async {
    if (_started || !Platform.isAndroid) return;
    _started = true;
    _count = context.read<TasbeeCount>();
    _tasbeeh = context.read<TasbeehProvider>();
    _theme = context.read<ThemeProvider>();
    _prayer = context.read<PrayerProvider>();
    _quran = context.read<QuranDataProvider>();
    _channel.setMethodCallHandler(_onCall);

    // A verse the watch asked to open, which launched the app.
    try {
      final ayah = await _channel.invokeMethod<String>('takeLaunchAyah');
      if (ayah != null) {
        DailyAyahService.handlePayload('${DailyAyahService.payloadPrefix}$ayah');
      }
    } on MissingPluginException {
      _available = false;
    } catch (_) {}

    await _finishBackgroundApply();

    // Merge what the watch wrote while the app was closed.
    if (_available) {
      try {
        final snapshot = await _channel.invokeMethod<Map>('snapshot');
        for (final e in (snapshot ?? const {}).entries) {
          final v = Map<String, dynamic>.from(e.value as Map);
          await _applyRemote(
              e.key as String, v['json'] as String, (v['updatedAt'] as num).toInt());
        }
      } catch (_) {}
    }

    _count.addListener(_onTasbeehChanged);
    _tasbeeh.addListener(_onTasbeehChanged);
    _theme.addListener(_onSettingsChanged);
    _prayer.addListener(_onSettingsChanged);
    SavedPrefernces.onLastReadChanged = _onLastReadChanged;

    await _publishAll();
  }

  static Future<dynamic> _onCall(MethodCall call) async {
    switch (call.method) {
      case 'remoteChanged':
        final a = Map<String, dynamic>.from(call.arguments as Map);
        await _applyRemote(a['path'] as String, a['json'] as String,
            (a['updatedAt'] as num).toInt());
        break;
      case 'republish':
        await _publishAll();
        break;
      case 'openAyah':
        DailyAyahService.handlePayload(
            '${DailyAyahService.payloadPrefix}${call.arguments}');
        break;
    }
    return null;
  }

  static Future<void> _publishAll() async {
    await _publishTasbeeh(force: true);
    await _publishLastRead(force: true);
    await _publishSettings(force: true);
  }

  // ─── Sending ─────────────────────────────────────────────────────────────

  static int get _now => DateTime.now().millisecondsSinceEpoch;

  static String _today() {
    final d = DateTime.now();
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  static Future<Map<String, dynamic>?> _readJson(String key) async {
    final s = (await SharedPreferences.getInstance()).getString(key);
    if (s == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(s) as Map);
    } catch (_) {
      return null;
    }
  }

  static Future<void> _writeJson(String key, Map<String, dynamic> value) async =>
      (await SharedPreferences.getInstance()).setString(key, jsonEncode(value));

  /// Puts a data item and remembers it, so PhoneWearListenerService can
  /// republish it when the watch asks while the app is closed.
  static Future<void> _put(
      String path, String name, Map<String, dynamic> payload, int updatedAt) async {
    final json = jsonEncode(payload);
    await _writeJson('wear_out_$name', {'json': json, 'updatedAt': updatedAt});
    if (!_available) return;
    try {
      await _channel.invokeMethod('put', {
        'path': path,
        'json': json,
        'updatedAt': updatedAt,
      });
    } on MissingPluginException {
      _available = false;
    } catch (_) {}
  }

  /// Puts [payload] when it differs from what was last sent (or [force]
  /// re-sends it with its original time).
  static Future<void> _putIfChanged(
      String path, String name, Map<String, dynamic> payload, bool force) async {
    final last = await _readJson('wear_out_$name');
    final same = last != null && last['json'] == jsonEncode(payload);
    if (same && !force) return;
    final updatedAt = same ? (last['updatedAt'] as num).toInt() : _now;
    await _put(path, name, payload, updatedAt);
  }

  // ─── Tasbeeh ─────────────────────────────────────────────────────────────

  static String _dhikrKey(Map<String, dynamic> m) {
    final no = (m['no'] ?? '').toString();
    return no.isNotEmpty && no != 'null' ? 'no:$no' : 'ar:${m['arabic']}';
  }

  static Map<String, dynamic>? _currentTasbeeh() {
    final t = _tasbeeh.selectedTasbeeh;
    if (t == null) return null;
    return {
      'no': t.no ?? '',
      'arabic': t.arabic ?? '',
      'transliteration': t.transliteration ?? '',
      'urdu': t.urduMeaning ?? '',
      'count': _count.count,
      'resetAt': _count.resetAt,
    };
  }

  /// SYNC.md tasbeeh merge; mirrors WearPrefs.remoteTasbeehWins in Kotlin.
  static bool _remoteWins(
      Map<String, dynamic>? local, Map<String, dynamic> remote, int remoteAt) {
    if (local == null) return true;
    if (_dhikrKey(local) == _dhikrKey(remote) && local['day'] == remote['day']) {
      final lr = (local['resetAt'] as num?)?.toInt() ?? 0;
      final rr = (remote['resetAt'] as num?)?.toInt() ?? 0;
      if (rr != lr) return rr > lr;
      return ((remote['count'] as num?)?.toInt() ?? 0) >
          ((local['count'] as num?)?.toInt() ?? 0);
    }
    return remoteAt > ((local['updatedAt'] as num?)?.toInt() ?? 0);
  }

  static void _onTasbeehChanged() {
    if (_applying) return;
    // At most one publish per 400 ms while counting, always the latest count.
    _tasbeehTimer ??= Timer(const Duration(milliseconds: 400), () {
      _tasbeehTimer = null;
      _publishTasbeeh();
    });
  }

  static Future<void> _publishTasbeeh({bool force = false}) async {
    final current = _currentTasbeeh();
    if (current == null) return;
    final previous = await _readJson(_tasbeehStateKey);
    final changed = previous == null ||
        _dhikrKey(previous) != _dhikrKey(current) ||
        previous['count'] != current['count'] ||
        ((previous['resetAt'] as num?)?.toInt() ?? 0) != current['resetAt'];
    Map<String, dynamic> state;
    if (changed) {
      state = {...current, 'day': _today(), 'updatedAt': _now};
      await _writeJson(_tasbeehStateKey, state);
    } else {
      if (!force) return;
      state = previous;
    }
    final updatedAt = (state['updatedAt'] as num?)?.toInt() ?? _now;
    final payload = Map<String, dynamic>.from(state)..remove('updatedAt');
    await _put(_tasbeehPath, 'tasbeeh', payload, updatedAt);
  }

  static Future<List<TasbeehModel>> _loadCatalogue() async {
    if (_catalogue != null) return _catalogue!;
    try {
      final raw = await rootBundle.loadString('assets/json_data/tasbeeh.json');
      _catalogue = [
        for (final j in jsonDecode(raw) as List)
          TasbeehModel.fromJson(Map<String, dynamic>.from(j as Map)),
      ];
    } catch (_) {
      _catalogue = const [];
    }
    return _catalogue!;
  }

  /// The app's own entry for a dhikr from the watch, or a custom one.
  static Future<TasbeehModel> _modelFor(Map<String, dynamic> remote) async {
    final catalogue = await _loadCatalogue();
    final no = (remote['no'] ?? '').toString();
    final arabic = (remote['arabic'] ?? '').toString();
    for (final t in catalogue) {
      if (no.isNotEmpty && t.no == no) return t;
    }
    for (final t in catalogue) {
      if (t.arabic == arabic) return t;
    }
    final urdu = (remote['urdu'] ?? '').toString();
    return TasbeehModel(
      arabic: arabic,
      transliteration: (remote['transliteration'] ?? '').toString(),
      urduMeaning: urdu.isEmpty ? 'Custom Tasbeeh' : urdu,
    );
  }

  static Future<void> _applyTasbeeh(String json, int updatedAt) async {
    final remote = Map<String, dynamic>.from(jsonDecode(json) as Map);
    var local = await _readJson(_tasbeehStateKey);
    final current = _currentTasbeeh();
    local ??= current == null ? null : {...current, 'day': '', 'updatedAt': 0};
    if (!_remoteWins(local, remote, updatedAt)) {
      // Ours is newer or has more counts: make sure the watch has it.
      if (local != null &&
          (_dhikrKey(local) != _dhikrKey(remote) || local['count'] != remote['count'])) {
        await _publishTasbeeh(force: true);
      }
      return;
    }
    _applying = true;
    try {
      final selected = _tasbeeh.selectedTasbeeh;
      if (selected == null ||
          _dhikrKey({'no': selected.no, 'arabic': selected.arabic}) !=
              _dhikrKey(remote)) {
        await _tasbeeh.setSelectedTasbeeh(await _modelFor(remote));
      }
      final count = (remote['count'] as num?)?.toInt() ?? 0;
      await _count.applySynced(count, (remote['resetAt'] as num?)?.toInt() ?? 0);
      await _writeJson(_tasbeehStateKey, {...remote, 'updatedAt': updatedAt});
      _saveHistory(_tasbeeh.selectedTasbeeh?.arabic, count);
    } finally {
      _applying = false;
    }
  }

  /// Records today's count in the tasbeeh history, as switching dhikr does.
  static void _saveHistory(String? virdh, int count) {
    if (virdh == null || virdh.isEmpty) return;
    try {
      objectbox.saveDailyTasbih(virdh, count);
    } catch (_) {}
  }

  /// The listener service applied a watch tasbeeh while the app was closed:
  /// fill in what it couldn't (the English meaning, today's history).
  static Future<void> _finishBackgroundApply() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_bgAppliedKey) != true) return;
    await prefs.remove(_bgAppliedKey);
    final selected = _tasbeeh.selectedTasbeeh;
    if (selected == null) return;
    if ((selected.englishMeaning ?? '').isEmpty) {
      final model = await _modelFor({
        'no': selected.no,
        'arabic': selected.arabic,
        'transliteration': selected.transliteration,
        'urdu': selected.urduMeaning,
      });
      _applying = true;
      try {
        await _tasbeeh.setSelectedTasbeeh(model);
      } finally {
        _applying = false;
      }
    }
    _saveHistory(_tasbeeh.selectedTasbeeh?.arabic, _count.count);
  }

  // ─── Last read ───────────────────────────────────────────────────────────

  static void _onLastReadChanged() {
    if (_applying) return;
    // Scrolling updates it often; send once it settles.
    _lastReadTimer?.cancel();
    _lastReadTimer = Timer(const Duration(milliseconds: 1500), _publishLastRead);
  }

  static Future<void> _publishLastRead({bool force = false}) async {
    final previous = await _readJson(_lastReadStateKey);
    final lastRead = await SavedPrefernces.getLastRead();
    // Para positions don't record the surah, so only surahs are shared.
    if (lastRead == null || lastRead['type'] != 'surah') {
      if (force && previous != null) {
        final payload = Map<String, dynamic>.from(previous)..remove('updatedAt');
        await _put(_lastReadPath, 'lastRead', payload,
            (previous['updatedAt'] as num?)?.toInt() ?? _now);
      }
      return;
    }
    final surah = int.tryParse('${lastRead['id']}');
    if (surah == null || surah < 1 || surah > 114) return;
    final ayah = (lastRead['lastReadAyat'] as num?)?.toInt() ?? 1;
    final current = {
      'surah': surah,
      'ayah': ayah,
      'name': _quran.getSurahMetadata(surah)?.tname ?? '${lastRead['name'] ?? ''}',
      'type': 'surah',
    };
    final changed =
        previous == null || previous['surah'] != surah || previous['ayah'] != ayah;
    if (!changed && !force) return;
    final updatedAt =
        changed ? _now : ((previous['updatedAt'] as num?)?.toInt() ?? _now);
    if (changed) await _writeJson(_lastReadStateKey, {...current, 'updatedAt': updatedAt});
    await _put(_lastReadPath, 'lastRead', current, updatedAt);
  }

  static Future<void> _applyLastRead(String json, int updatedAt) async {
    final remote = Map<String, dynamic>.from(jsonDecode(json) as Map);
    final local = await _readJson(_lastReadStateKey);
    if (((local?['updatedAt'] as num?)?.toInt() ?? 0) >= updatedAt) return;
    final surah = (remote['surah'] as num?)?.toInt();
    if (surah == null || surah < 1 || surah > 114) return;
    final ayah = ((remote['ayah'] as num?)?.toInt() ?? 1).clamp(1, 286);
    final meta = _quran.getSurahMetadata(surah);
    _applying = true;
    try {
      // Written directly (not through setLastRead) so an old scroll offset
      // doesn't override the watch's verse.
      await _writeJson('lastRead', {
        'type': 'surah',
        'id': surah,
        'name': meta?.name ?? remote['name'] ?? '',
        'count': meta?.ayas ?? '',
        'lastReadAyat': ayah,
      });
      await _writeJson(_lastReadStateKey, {...remote, 'updatedAt': updatedAt});
    } finally {
      _applying = false;
    }
  }

  // ─── Settings, location, daily verses ────────────────────────────────────

  static void _onSettingsChanged() {
    _settingsTimer?.cancel();
    _settingsTimer = Timer(const Duration(milliseconds: 800), _publishSettings);
  }

  static Future<void> _publishSettings({bool force = false}) async {
    final theme = await SavedPrefernces.getTheme();
    final primary = theme is Map ? theme['primary']?.toString() : null;
    await _putIfChanged(_settingsPath, 'settings', {
      'translation': _theme.selectedTranslation,
      'madhab': await SavedPrefernces.getMadhab(),
      'calcMethod': await SavedPrefernces.getCalculationMethod(),
      'hijriOffset': _theme.hijriOffset,
      'primary': primary ?? '#227C9E',
    }, force);

    final prefs = await SharedPreferences.getInstance();
    final data = _prayer.prayerData;
    final position = data?['position'];
    double? lat;
    double? lng;
    try {
      lat = (position?.latitude as num?)?.toDouble();
      lng = (position?.longitude as num?)?.toDouble();
    } catch (_) {}
    lat ??= prefs.getDouble('last_lat');
    lng ??= prefs.getDouble('last_lng');
    if (lat != null && lng != null && !(lat == 0 && lng == 0)) {
      final country = prefs.getString('last_country') ?? '';
      // Rounded to ~100 m so small GPS changes don't re-send.
      double round(double v) => (v * 1000).roundToDouble() / 1000;
      await _putIfChanged(_locationPath, 'location', {
        'lat': round(lat),
        'lng': round(lng),
        'place': (data?['location'] as String?) ?? country,
        'country': country,
      }, force);
    }

    final days = await DailyAyahService.upcomingDays(_quran);
    if (days.isNotEmpty) {
      await _putIfChanged(_dailyPath, 'dailyAyah', {'days': days}, force);
    }
  }

  // ─── Receiving ───────────────────────────────────────────────────────────

  static Future<void> _applyRemote(String path, String json, int updatedAt) async {
    try {
      if (path == _tasbeehPath) {
        await _applyTasbeeh(json, updatedAt);
      } else if (path == _lastReadPath) {
        await _applyLastRead(json, updatedAt);
      }
    } catch (e) {
      debugPrint('Watch sync: could not apply $path: $e');
    }
  }
}
