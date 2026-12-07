import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../Helper/preference/saved_preferences.dart';
import '../Models/aya_list_model.dart';
import '../Provider/quran_data_provider.dart';
import '../Screens/MainPage/Quran/Quranview.dart';
import '../Widgets/audio_controller_overlay.dart' show appNavigatorKey;
import 'analytics_service.dart';
import 'prayer_notification_service.dart';

/// A daily "Ayah of the day" notification.
///
/// Every install gets its own order of verses: the pool of short verses
/// (like the home screen's daily verse) is shuffled with a seed saved on the
/// device, and day N of the calendar shows entry N of that order, so no verse
/// repeats until the whole pool has been shown, and rescheduling the same day
/// always picks the same verse.
///
/// The next [_days] days are scheduled one by one (each day's text differs),
/// and rescheduled on every app start and whenever the settings change.
/// Tapping a notification opens that verse in the reader.
class DailyAyahService {
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  /// Notification ids 200..206; prayer alerts use 1-5, 11-15 and 99.
  static const int _firstId = 200;
  static const int _days = 7;
  static const String payloadPrefix = 'ayah:';
  static const String _seedKey = 'daily_ayah_seed';

  // ─── Scheduling ──────────────────────────────────────────────────────────

  /// Cancels this feature's notifications and, when it is on, schedules the
  /// next [_days] days. Needs the Quran data to be loaded.
  static Future<void> reschedule(QuranDataProvider quran) async {
    try {
      await PrayerNotificationService.initialize();
      await cancel();

      if (!await SavedPrefernces.getDailyAyahEnabled()) return;
      final verseFor = await _picker(quran);
      if (verseFor == null) return;

      final time = _parseTime(await SavedPrefernces.getDailyAyahTime());
      final translation = await SavedPrefernces.getSelectedTranslation();
      final now = DateTime.now();

      var scheduled = 0;
      for (var d = 0; scheduled < _days && d <= _days; d++) {
        final day = DateTime(now.year, now.month, now.day + d);
        // Device-local time, so "8:00" means 8:00 on the phone's clock.
        final at = DateTime(day.year, day.month, day.day, time[0], time[1]);
        if (!at.isAfter(now)) continue;

        final aya = verseFor(day);
        await _schedule(
          id: _firstId + scheduled,
          at: at,
          aya: aya,
          quran: quran,
          translation: translation,
        );
        scheduled++;
      }
    } catch (e) {
      debugPrint('Daily ayah scheduling failed: $e');
    }
  }

  /// This install's verse for each calendar day: short verses shuffled with
  /// a seed saved on the device, day N of the calendar showing entry N.
  static Future<Aya Function(DateTime day)?> _picker(
      QuranDataProvider quran) async {
    if (!quran.isLoaded || quran.quranData.isEmpty) return null;
    final pool = quran.quranData
        .where((a) =>
            a.ayatNumber != '0' &&
            a.surahId != null &&
            a.arabicText.length < 200)
        .toList(growable: false);
    if (pool.isEmpty) return null;
    final order = List<int>.generate(pool.length, (i) => i)
      ..shuffle(Random(await _seed()));
    return (day) => pool[order[_dayNumber(day) % pool.length]];
  }

  /// The verses for today and the next days, the same ones the
  /// notifications show — for the watch (wear/SYNC.md `/iqra/dailyAyah`).
  static Future<List<Map<String, dynamic>>> upcomingDays(
      QuranDataProvider quran,
      {int days = _days}) async {
    final verseFor = await _picker(quran);
    if (verseFor == null) return const [];
    final now = DateTime.now();
    return [
      for (var d = 0; d < days; d++)
        () {
          final day = DateTime(now.year, now.month, now.day + d);
          final aya = verseFor(day);
          return {
            'date': '${day.year.toString().padLeft(4, '0')}-'
                '${day.month.toString().padLeft(2, '0')}-'
                '${day.day.toString().padLeft(2, '0')}',
            'surah': int.tryParse(aya.surahId ?? '') ?? 1,
            'ayah': aya.ayatNumberInt,
          };
        }(),
    ];
  }

  static Future<void> cancel() async {
    for (var i = 0; i < _days; i++) {
      await _notifications.cancel(_firstId + i);
    }
  }

  static Future<void> _schedule({
    required int id,
    required DateTime at,
    required Aya aya,
    required QuranDataProvider quran,
    required String translation,
  }) async {
    final surahId = int.tryParse(aya.surahId ?? '') ?? 1;
    final surah = quran.getSurahMetadata(surahId);
    final surahName = surah?.tname ?? 'Surah $surahId';
    final arabic = _arabicOf(aya);
    final urdu = _translationOf(aya, translation);

    final title = '📖 آج کی آیت · $surahName $surahId:${aya.ayatNumber}';
    final bigText = urdu.isEmpty ? arabic : '$arabic\n\n$urdu';

    final details = AndroidNotificationDetails(
      'daily_ayah',
      'Daily Ayah',
      channelDescription: 'A verse of the Quran every day',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      icon: '@mipmap/ic_launcher',
      styleInformation: BigTextStyleInformation(
        bigText,
        contentTitle: title,
        summaryText: 'IQRA QURAN',
      ),
    );

    await _notifications.zonedSchedule(
      id,
      title,
      urdu.isEmpty ? arabic : urdu,
      tz.TZDateTime.from(at, tz.local),
      NotificationDetails(android: details),
      // Inexact is fine for a daily verse and needs no exact-alarm
      // permission (Android 14 denies it by default).
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: '$payloadPrefix$surahId:${aya.ayatNumber}',
    );
  }

  static Future<int> _seed() async {
    final pref = await SharedPreferences.getInstance();
    var seed = pref.getInt(_seedKey);
    if (seed == null) {
      seed = Random().nextInt(1 << 31);
      await pref.setInt(_seedKey, seed);
    }
    return seed;
  }

  /// Days since a fixed date, so the same calendar day maps to the same
  /// verse every time it is rescheduled.
  static int _dayNumber(DateTime day) =>
      DateTime.utc(day.year, day.month, day.day)
          .difference(DateTime.utc(2024, 1, 1))
          .inDays;

  /// "HH:mm" → [hour, minute]; falls back to 08:00.
  static List<int> _parseTime(String value) {
    final parts = value.split(':');
    final h = int.tryParse(parts.isNotEmpty ? parts[0] : '');
    final m = int.tryParse(parts.length > 1 ? parts[1] : '');
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      return [8, 0];
    }
    return [h, m];
  }

  /// The verse's Arabic without its "(n)" and trailing pause marks, as the
  /// reader shows it.
  static String _arabicOf(Aya aya) => aya.arabicText
      .trim()
      .replaceAll(RegExp(r'\s*\(\d+\)\s*$'), '')
      .replaceAll(RegExp(r'[ۖ-ۭ\s]+$'), '')
      .replaceAll(RegExp(r'\s+'), ' ');

  /// The selected translation, with the app's fallback when it is empty.
  static String _translationOf(Aya aya, String translation) {
    var text = translation == 'irfan'
        ? (aya.tarjumaIrfan ?? '')
        : (aya.tarjumaHind ?? '');
    if (text.trim().isEmpty) text = aya.tarjumaIrfan ?? aya.tarjumaPak ?? '';
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  // ─── Opening a tapped notification ───────────────────────────────────────

  static String? _pending;
  static bool _homeReady = false;

  /// Called for every notification tap (running app) and for the
  /// notification that launched the app (cold start).
  static void handlePayload(String? payload) {
    if (payload == null || !payload.startsWith(payloadPrefix)) return;
    _pending = payload;
    if (_homeReady) openPending();
  }

  /// Called by MainScreen once the app has passed the splash screen and the
  /// Quran data is loaded; opens a verse whose notification was tapped.
  static void markHomeReady() {
    _homeReady = true;
    openPending();
  }

  static void openPending() {
    final payload = _pending;
    final navigator = appNavigatorKey.currentState;
    final context = appNavigatorKey.currentContext;
    if (payload == null || navigator == null || context == null) return;

    final quran = Provider.of<QuranDataProvider>(context, listen: false);
    if (!quran.isLoaded) return;
    _pending = null;

    final parts = payload.substring(payloadPrefix.length).split(':');
    final surahId = int.tryParse(parts.isNotEmpty ? parts[0] : '');
    final ayah = int.tryParse(parts.length > 1 ? parts[1] : '');
    if (surahId == null || ayah == null) return;
    final surah = quran.getSurahMetadata(surahId);
    if (surah == null) return;

    AnalyticsService.logEvent('daily_ayah_opened',
        parameters: {'surah': surahId, 'ayah': ayah});

    navigator.push(CupertinoPageRoute(
      builder: (_) => QuranView(
        suratNumber: surahId,
        surahName: surah.tname,
        ayatCount: surah.ayas,
        targetAyatNumber: ayah,
        saveLastRead: false,
      ),
    ));
  }
}
