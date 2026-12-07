import 'dart:async';
import 'dart:developer';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:iqra/Provider/form_validate.dart';
import 'package:iqra/Provider/tasbih_count.dart';
import 'package:iqra/Provider/tasbeeh_provider.dart';
import 'package:iqra/Provider/theme_provider.dart';
import 'package:iqra/material_screen.dart';
import 'package:provider/provider.dart';
import 'Helper/tasbih_helper.dart';
import 'Provider/main_provider.dart';
import 'Provider/quran_data_provider.dart';
import 'Provider/audio_provider.dart';
import 'Provider/prayer_provider.dart';
import 'Provider/reciter_provider.dart';
import 'Helper/preference/saved_preferences.dart';
import 'Services/analytics_service.dart';
import 'Services/prayer_notification_service.dart';
import 'Services/quran_audio_handler.dart';
import 'Services/recitation_downloads.dart';
import 'features/hajj_live/hajj_live_module.dart';

late ObjectBox objectbox;
late QuranAudioHandler audioHandler;

/// Connects recitation to the system media session (notification, lock
/// screen, headset and Bluetooth controls). Falls back to in-app playback
/// if the platform service cannot start, or does not answer within a few
/// seconds: on some phones AudioService.init never completes, and the app
/// must not wait on it behind the launch screen.
Future<QuranAudioHandler> _initAudioHandler() async {
  try {
    return await AudioService.init(
      builder: () => QuranAudioHandler(),
      config: const AudioServiceConfig(
        androidNotificationChannelId:
            'com.devsinntechnologies.iqraquran.recitation',
        androidNotificationChannelName: 'Quran Recitation',
        androidNotificationChannelDescription:
            'Playback controls for Quran recitation',
        androidNotificationIcon: 'drawable/ic_stat_recitation',
        notificationColor: Color(0xff227C9E),
        // Leaves the foreground on pause so a paused notification can be
        // swiped away and stop() can remove it. Resuming from the
        // notification, lock screen or a headset is still allowed on
        // Android 12+ because media controls are exempt from the
        // background-start limits.
        androidStopForegroundOnPause: true,
        androidNotificationClickStartsActivity: true,
        androidResumeOnClick: true,
      ),
    ).timeout(const Duration(seconds: 5));
  } catch (e) {
    log('Media session unavailable, using in-app playback only: $e');
    return QuranAudioHandler();
  }
}

/// Startup does only what the first screen needs (the local database and
/// the player), then draws. Everything else starts in the background, so
/// nothing can hold the app on the launch screen.
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]));

  final ready = await Future.wait<Object>([
    ObjectBox.init(),
    _initAudioHandler(),
  ]);
  objectbox = ready[0] as ObjectBox;
  audioHandler = ready[1] as QuranAudioHandler;

  // Fresh install / restored prefs: clear tutorial flags before UI so
  // home steppers are not skipped by Auto Backup leftovers.
  await SavedPrefernces.ensureFreshInstallPreferences();

  unawaited(AnalyticsService.initialize());
  unawaited(RecitationDownloads.instance.init());
  // Sets up notifications (and opens a tapped daily ayah once home shows).
  unawaited(PrayerNotificationService.initialize());

  runApp(const MyApp());

  // Ask for notification permissions once the app is on screen; the
  // dialogs no longer stand between the user and the app.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(PrayerNotificationService.requestPermissions());
  });
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // GeneratedRoutes _appRoutes = GeneratedRoutes();
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (context) => MyProvider()),
        ChangeNotifierProvider(create: ((context) => TasbeeCount())),
        ChangeNotifierProvider(create: ((context) => FormValidate())),
        ChangeNotifierProvider(create: ((context) => ThemeProvider())),
        ChangeNotifierProvider(create: ((context) => TasbeehProvider())),
        ChangeNotifierProvider(create: (context) => AudioProvider(audioHandler)),
        ChangeNotifierProvider(create: (_) => ReciterProvider()),
        ChangeNotifierProvider.value(value: RecitationDownloads.instance),
        ChangeNotifierProvider(create: (context) => PrayerProvider()),
        ChangeNotifierProvider(create: ((context) => QuranDataProvider())),
        ChangeNotifierProvider(create: (_) => HajjLiveProvider()),
      ],
      // child: const Demo(),
      child: const MaterialScreen(),
    );
  }
}
