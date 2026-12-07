# IQRA QURAN for Wear OS (Galaxy Watch)

A native Wear OS app (Kotlin + Jetpack Compose for Wear OS) that pairs with the IQRA QURAN phone app. It runs on Wear OS 3 and newer (Galaxy Watch4 and later), works on its own, and syncs with the phone over Bluetooth / Wi‑Fi when the phone app is installed.

## Features

| On the watch | What it does |
|---|---|
| **Tasbeeh** | Tap anywhere or turn the bezel to count (turning back undoes), with a haptic tick on each count and a stronger buzz at the target (33 / 99 / 100 / ∞). Choose from the app's 52 adhkar. Syncs with the phone's tasbeeh. |
| **Tasbeeh tile** | Count with **+1** straight from the tile, without opening the app. |
| **Quran — listen** | Mishary Alafasy, verse by verse, Bismillah before each surah except At-Tawbah (same files and rules as the phone app). Keeps playing with the screen off, and on Bluetooth earbuds. Bezel = volume. |
| **Quran — read** | All 114 surahs in the Quran font with Kanz-ul-Irfan / Kanz-ul-Iman. The verse being recited is highlighted and followed. Tap a verse to recite from it. |
| **Continue reading** | Picks up the phone's last read, and the watch's reading/listening updates the phone. |
| **Prayer times** | Today's five prayers with a live countdown, Hanafi/Shafi and the calculation method from the phone. |
| **Prayer tile + complication** | Next prayer and all five times on a tile; "Asr 3:30" (or a progress ring) on any watch face. |
| **Qibla** | Compass with the Kaaba marker; buzzes when you face the Qibla. |
| **Ayah of the day** | The same verse as the phone's daily notification; listen, or open it on the phone for the tafseer. |
| **Hijri date** | On the home screen and the prayer tile, with the phone's offset. |

## Sync

See [SYNC.md](SYNC.md) for the exact contract. In short:

- **Phone → watch:** settings (translation, madhab, calculation method, Hijri offset, theme colour), location, and the next 7 days of Daily Ayah.
- **Both ways:**
  - **Tasbeeh:** count and dhikr. Taps on both devices while apart are kept (the larger count wins), and a reset wins over older counting.
  - **Last read:** the newer one wins.
- Works whether either app is open or closed (both sides have a `WearableListenerService`).
- The watch and phone apps **must have the same application id (`com.devsinntechnologies.iqraquran`) and the same signing key**, or the Data Layer won't connect them. Release builds here are signed with the phone's key from `../android/key.properties`.

## Build

Requirements: JDK 17 and the Android SDK (`local.properties` with `sdk.dir`).

```bash
cd wear
./gradlew :app:assembleDebug      # app/build/outputs/apk/debug/app-debug.apk
./gradlew :app:assembleRelease    # signed with ../android/key.properties
./gradlew :app:bundleRelease      # AAB for Google Play
```

## Install on your Galaxy Watch

1. On the watch: **Settings → About watch → Software → tap "Software version" 5 times** to enable Developer options.
2. **Settings → Developer options → ADB debugging** and **Debug over Wi‑Fi** on. Note the IP and port shown.
3. On the computer (same Wi‑Fi):
   ```bash
   adb connect <watch-ip>:<port>     # accept the prompt on the watch
   adb -s <watch-ip>:<port> install -r app/build/outputs/apk/release/app-release.apk
   ```
4. Install the phone app built from this repo (it includes the sync bridge) on the paired phone, and open it once.

## Publish on Google Play (same listing as the phone app)

1. Play Console → your app → **Setup → Advanced settings → Form factors → add Wear OS** and accept the Wear OS terms.
2. **Release → Production (Wear OS)** → upload `app-release.aab` from `bundleRelease`. Wear builds use version codes from `200001` up (see `app/build.gradle.kts`) so they never clash with the phone's.
3. Add Wear OS screenshots (round, 384×384 or larger) and a short description of the watch features.
4. Google reviews Wear OS apps against its [Wear OS app quality guidelines](https://developer.android.com/docs/quality-guidelines/wear-app-quality); this app follows them: round-screen layouts, rotary input, tiles, standalone mode, and media playback via a `MediaSessionService`.

## Code map

- `data/`: the persisted synced state (`Store`), plus the bundled Quran text and tasbeeh list (`Quran`). Assets in `src/main/assets` come from `iqra-web/public/quran-data/surah` and the app's `tasbeeh.json`.
- `sync/`: the Data Layer client (`Sync`) and the background listener.
- `prayer/`: prayer times (adhan, the app's methods), Qibla bearing and Hijri date.
- `audio/`: `PlaybackService` (Media3) and the recitation queue.
- `ui/`: Compose screens.
- `tiles/`: the Prayer and Tasbeeh tiles.
- `complication/`: the next-prayer complication.
