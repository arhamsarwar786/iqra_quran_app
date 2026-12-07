import 'dart:convert';
import 'dart:math';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../Models/aya_list_model.dart';
import '../Models/para_metadata_model.dart';
import '../Models/ruko_model.dart';
import '../Models/sajda_model.dart';
import '../Models/surah_metadata_model.dart';
import '../Services/analytics_service.dart';
import '../Services/recitation_downloads.dart';
import '../Services/recitation_playlist.dart';

// ─── Top-level compute functions (must be top-level for isolate use) ──────────

/// Decodes raw UTF-8 bytes → String in an isolate (avoids blocking UI thread).
String _bytesToString(Uint8List bytes) => utf8.decode(bytes);

/// The raw asset files, sent to the parsing isolate.
class _RawQuran {
  final Uint8List quran;
  final String para;
  final String sajda;
  final String surah;
  const _RawQuran(this.quran, this.para, this.sajda, this.surah);
}

/// Everything parsed, returned from the isolate in one go.
class _ParsedQuran {
  final List<Aya> ayats;
  final List<ParaMetadata> paras;
  final List<RukoModel> rukus;
  final List<SajdaModel> sajdas;
  final List<SurahMetadata> surahs;
  const _ParsedQuran(
      this.ayats, this.paras, this.rukus, this.sajdas, this.surahs);
}

_ParsedQuran _parseAll(_RawQuran raw) {
  final ayats = _parseQuranJson(_bytesToString(raw.quran));
  final paras = (json.decode(raw.para) as List<dynamic>)
      .map((j) => ParaMetadata.fromJson(j as Map<String, dynamic>))
      .toList(growable: false);
  return _ParsedQuran(
    ayats,
    paras,
    _generateRukuIsolate(ayats),
    _parseSajdaIsolate(raw.sajda),
    _parseSurahIsolate(raw.surah),
  );
}

/// Parses the full JSON string and returns a List<Aya> in an isolate.
/// Using compute() here is safe — Flutter's compute() uses Isolate.run()
/// internally which supports transferring arbitrary Dart objects.
List<Aya> _parseQuranJson(String jsonString) {
  final List<dynamic> raw = json.decode(jsonString) as List<dynamic>;
  return raw
      .map((j) => Aya.fromJson(j as Map<String, dynamic>))
      .toList(growable: false);
}

/// Generates RukoModel list from ayat list in an isolate.
List<RukoModel> _generateRukuIsolate(List<Aya> data) {
  final List<RukoModel> list = [];
  int serial = 1;
  String? curSurah;
  String? curPara;
  int rukoInSurah = 0;
  int rukoInPara = 0;
  int ayatsSinceLast = 0;

  for (final aya in data) {
    if (aya.ayatNumber == '0') continue;
    if (curSurah != aya.surahId) {
      curSurah = aya.surahId;
      rukoInSurah = 0;
    }
    if (curPara != aya.paraId) {
      curPara = aya.paraId;
      rukoInPara = 0;
    }
    ayatsSinceLast++;
    if (aya.hasRuko) {
      rukoInSurah++;
      rukoInPara++;
      list.add(RukoModel(
        serial: serial++,
        surat: int.tryParse(aya.surahId ?? '0') ?? 0,
        rakuNumber: rukoInSurah,
        ayaAfterRako: aya.ayatNumberInt,
        place: 'ع',
        ayaBeforeRako: aya.ayatNumberInt + 1,
        diff: ayatsSinceLast,
        bottomNumber: rukoInPara,
      ));
      ayatsSinceLast = 0;
    }
  }
  return list;
}

// ─── Provider ─────────────────────────────────────────────────────────────────

class QuranDataProvider extends ChangeNotifier {
  // Singleton
  static final QuranDataProvider _instance = QuranDataProvider._internal();
  factory QuranDataProvider() => _instance;
  QuranDataProvider._internal();

  List<Aya> _quranData = [];
  List<ParaMetadata> _paraMetadata = [];
  List<RukoModel> _rukoData = [];
  List<SajdaModel> _sajdaData = [];
  List<SurahMetadata> _surahMetadata = [];
  final Map<String, int> _paraAyatCounts = {};
  final Map<String, int> _paraRukuCounts = {};

  bool _isLoading = false;
  bool _isLoaded = false;

  /// 0.0 – 1.0 fine-grained loading progress (drives the splash-screen bar).
  double _loadProgress = 0.0;

  Aya? _currentRandomAyat;
  Timer? _rotationTimer;

  // ── Initialization Logic for Splash ──
  double _simulatedProgress = 0.0;
  Timer? _splashTicker;

  // ── Getters ────────────────────────────────────────────────────
  List<Aya> get quranData => _quranData;
  List<ParaMetadata> get paraMetadata => _paraMetadata;
  List<RukoModel> get rukoData => _rukoData;
  List<SajdaModel> get sajdaData => _sajdaData;
  List<SurahMetadata> get surahMetadata => _surahMetadata;
  Map<String, int> get paraAyatCounts => _paraAyatCounts;
  Map<String, int> get paraRukuCounts => _paraRukuCounts;
  bool get isLoading => _isLoading;
  bool get isLoaded => _isLoaded;
  double get loadProgress => _loadProgress;
  double get displayProgress => _simulatedProgress;
  Aya? get currentRandomAyat => _currentRandomAyat;

  // ── Main load entry-point ──────────────────────────────────────

  /// Orchestrates the entire app startup sequence.
  /// Moves logic out of SplashScreen and into the Provider.
  Future<void> appInitialize() async {
    if (_isLoaded || _isLoading) return;

    _simulatedProgress = 0.0;
    _loadProgress = 0.0;

    // Start the "Smooth ticker" for the UI
    _splashTicker?.cancel();
    _splashTicker = Timer.periodic(const Duration(milliseconds: 40), (timer) {
      if (_isLoaded) {
        timer.cancel();
        return;
      }

      // Auto-step: advances by ~0.4% every 40ms (reaches 100% in ~10s if loading is slow)
      double next = _simulatedProgress + 0.004;

      // Sync with real progress if real progress jumps ahead
      if (_loadProgress > next) {
        next = _loadProgress;
      }

      // Cap at 99% until fully loaded
      if (next > 0.99) next = 0.99;

      if (next > _simulatedProgress) {
        _simulatedProgress = next;
        notifyListeners();
      }
    });

    await loadQuranData();
  }

  /// Loads all Quran data.  On failure it auto-releases memory and retries
  /// up to [maxRetries] times before silently continuing so the app can
  /// still open (Quran screens will just be empty rather than crashing).
  Future<void> loadQuranData({int maxRetries = 3}) async {
    if (_isLoaded || _isLoading) return;

    for (int attempt = 1; attempt <= maxRetries; attempt++) {
      _isLoading = true;
      _loadProgress = 0.0;
      notifyListeners();

      try {
        await _doLoad();
        return; // success
      } catch (e) {
        debugPrint('QuranData [attempt $attempt/$maxRetries]: ERROR – $e');
        _clearData(); // free memory before next attempt
        _isLoading = false;
        notifyListeners();

        if (attempt < maxRetries) {
          // Brief pause before retrying — gives the GC time to reclaim memory
          await Future.delayed(Duration(milliseconds: 400 * attempt));
        }
      }
    }

    // All attempts failed — app continues without Quran data
    debugPrint('QuranData: All $maxRetries attempts failed. '
        'Quran screens will be empty.');
    _isLoading = false;
    _loadProgress = 0.0;
    notifyListeners();
  }

  Future<void> _doLoad() async {
    debugPrint('QuranData: Reading quran2026.json bytes…');

    // ── 1. Read the asset files (native reads; quick) ────────────
    final results = await Future.wait<Object>([
      rootBundle.load('assets/extraction/quran2026.json'),
      rootBundle.loadString('assets/extraction/para.json'),
      rootBundle.loadString('assets/extraction/sajda.json'),
      rootBundle.loadString('assets/extraction/surah.json'),
    ]);
    _setProgress(0.12);

    // ── 2. Decode and parse everything in ONE background isolate ─
    // The 12 MB of JSON never touches the UI thread, and the parsed
    // lists come back without being copied (Isolate.exit), so the
    // splash keeps animating. Earlier this took several isolates and
    // copied the whole Quran into and out of them.
    final parsed = await compute(
      _parseAll,
      _RawQuran(
        (results[0] as ByteData).buffer.asUint8List(),
        results[1] as String,
        results[2] as String,
        results[3] as String,
      ),
    );
    _quranData = parsed.ayats;
    _paraMetadata = parsed.paras;
    _rukoData = parsed.rukus;
    _sajdaData = parsed.sajdas;
    _surahMetadata = parsed.surahs;
    _setProgress(0.85);
    debugPrint('QuranData: Parsed ${_quranData.length} ayats');

    // ── 5. Build fast lookup counts ───────────────────────────────
    _buildCounts();
    _setProgress(0.95);

    // ── 6. Done ───────────────────────────────────────────────────
    _isLoaded = true;
    _simulatedProgress = 1.0;
    _splashTicker?.cancel();

    _currentRandomAyat = _pickDailyAyat();
    _setProgress(1.0);
    _isLoading = false;

    // Start rotation timer
    _rotationTimer?.cancel();
    _rotationTimer = Timer.periodic(const Duration(seconds: 200), (timer) {
      rotateRandomAyat();
    });

    notifyListeners();
    debugPrint('QuranData: Ready and auto-rotation started.');
  }

  void _setProgress(double value) {
    _loadProgress = value.clamp(0.0, 1.0);
    notifyListeners();
  }

  void _buildCounts() {
    _paraAyatCounts.clear();
    for (final aya in _quranData) {
      final String p = aya.paraId?.toString() ?? '0';
      if (p != '0') _paraAyatCounts[p] = (_paraAyatCounts[p] ?? 0) + 1;
    }

    // Fast lookup map: "surahId|ayatNum" → paraId
    final Map<String, String> lookup = {};
    for (final aya in _quranData) {
      if (aya.surahId != null && aya.paraId != null) {
        lookup['${aya.surahId}|${aya.ayatNumberInt}'] = aya.paraId!;
      }
    }

    _paraRukuCounts.clear();
    for (final ruko in _rukoData) {
      final String p = lookup['${ruko.surat}|${ruko.ayaAfterRako}'] ?? '0';
      if (p != '0') _paraRukuCounts[p] = (_paraRukuCounts[p] ?? 0) + 1;
    }
  }

  /// Unused dummy method for backward compatibility
  Future<void> buildSearchIndex() async {}

  /// Unused dummy method for backward compatibility
  void clearSearchIndex() {}

  // ── Memory management ──────────────────────────────────────────

  /// Clears all parsed data and resets state.
  /// Called automatically between retry attempts, or call manually
  /// from a screen's dispose() if you want to free RAM.
  void releaseMemory() {
    _clearData();
    notifyListeners();
    debugPrint('QuranData: Memory released.');
  }

  void _clearData() {
    _quranData = [];
    _rukoData = [];
    _sajdaData = [];
    _paraMetadata = [];
    _surahMetadata = [];
    _paraAyatCounts.clear();
    _paraRukuCounts.clear();
    _currentRandomAyat = null;
    _rotationTimer?.cancel();
    _splashTicker?.cancel();
    _isLoaded = false;
    _isLoading = false;
    _loadProgress = 0.0;
    _simulatedProgress = 0.0;
  }

  void rotateRandomAyat() {
    if (_quranData.isEmpty) return;
    var small = _quranData
        .where((a) =>
            a.arabicText.length < 200 && // Slightly larger limit for variety
            a.ayatNumber != '0' &&
            a.surahId != null &&
            a.paraId != null)
        .toList();
    if (small.isEmpty) small = _quranData;
    _currentRandomAyat = small[Random().nextInt(small.length)];
    notifyListeners();
  }

  List<Aya> getAyatsBySurah(int surahId) => _quranData
      .where((a) => (int.tryParse(a.surahId ?? '0') ?? 0) == surahId)
      .toList();

  SurahMetadata? getSurahMetadata(int surahId) {
    if (_surahMetadata.isEmpty) return null;
    try {
      return _surahMetadata.firstWhere(
        (e) => (int.tryParse(e.index) ?? 0) == surahId,
        orElse: () => _surahMetadata.first,
      );
    } catch (_) {
      return (surahId > 0 && surahId <= _surahMetadata.length)
          ? _surahMetadata[surahId - 1]
          : null;
    }
  }

  /// Surah name for the recitation notification and mini player.
  String recitationTitle(int surahId) {
    final metadata = getSurahMetadata(surahId);
    if (metadata == null) return "Surah $surahId";
    return metadata.ename.isNotEmpty ? metadata.ename : metadata.name;
  }

  List<Aya> getAyatsByPara(int paraId) => _quranData
      .where((a) => (int.tryParse(a.paraId ?? '0') ?? 0) == paraId)
      .toList();

  List<Aya> getAyatsBySurahAndPara(int surahId, int paraId) =>
      _quranData.where((a) {
        final int s = int.tryParse(a.surahId ?? '0') ?? 0;
        final int p = int.tryParse(a.paraId ?? '0') ?? 0;
        return s == surahId && p == paraId;
      }).toList();

  int getGlobalAyatIndex(String? surahIdStr, String? ayatNumberStr) {
    final int surahId = int.tryParse(surahIdStr ?? '1') ?? 1;
    int ayatNumber = int.tryParse(ayatNumberStr ?? '1') ?? 1;
    if (surahId < 1 || surahId > 114) return 1;

    int globalIndex = 0;
    for (int i = 0; i < surahId - 1; i++) {
      if (i < _surahMetadata.length) {
        globalIndex += _surahMetadata[i].surahTotalAyaat;
      }
    }
    int effectiveAyah = ayatNumber == 0 ? 1 : ayatNumber;
    if (surahId <= _surahMetadata.length) {
      effectiveAyah =
          effectiveAyah.clamp(1, _surahMetadata[surahId - 1].surahTotalAyaat);
    }
    return globalIndex + effectiveAyah;
  }

  /// Verse-accurate recitation URL (current qari) for a verse as numbered in the
  /// app's data. See [RecitationPlaylist] for the Al-Fatiha mapping.
  static String recitationUrl(String? surahIdStr, String? ayatNumberStr) {
    final int surahId = (int.tryParse(surahIdStr ?? '1') ?? 1).clamp(1, 114);
    int ayah = int.tryParse(ayatNumberStr ?? '1') ?? 1;
    if (ayah < 1) ayah = 1;
    // A downloaded recording plays from the device.
    return RecitationDownloads.instance
        .resolve(RecitationPlaylist.urlForAyah(surahId, ayah));
  }

  Future<List<Aya>> searchQuran(
    String query, {
    bool searchArabic = true,
    bool searchTranslation = true,
    bool searchTafseer = true,
  }) async {
    if (query.trim().isEmpty) return [];

    // 1. Direct Verse Lookup (e.g. "2:255" or "18 10")
    final String q = query.trim().toLowerCase();
    final match = RegExp(r'^(\d+)\s*[:：\-]\s*(\d+)$').firstMatch(q) ??
        RegExp(r'^(\d+)\s+(\d+)$').firstMatch(q);
    if (match != null) {
      return _quranData
          .where((a) =>
              a.surahId == match.group(1) && a.ayatNumber == match.group(2))
          .toList();
    }

    // 2. Direct Linear Search (Zero-RAM Overhead, highly optimized for 1GB devices)
    final String normalizedQuery = normalizeArabic(q);
    final hasArabicQuery = normalizedQuery.isNotEmpty &&
        RegExp(r'[\u0600-\u06FF]').hasMatch(normalizedQuery);

    // Process search synchronously in memory. 6236 records takes ~1-3ms in Dart.
    final List<Aya> results = [];
    for (final aya in _quranData) {
      bool isMatch = false;

      // Check Arabic
      if (searchArabic && hasArabicQuery) {
        // Use the pre-cleaned "withoutArab" field for much faster and more accurate plain Arabic search
        final String targetArabic =
            (aya.withoutArab != null && aya.withoutArab!.isNotEmpty)
                ? aya.withoutArab!
                : aya.arabicText;

        if (normalizeArabic(targetArabic.toLowerCase())
            .contains(normalizedQuery)) {
          isMatch = true;
        }
      } else if (searchArabic && !hasArabicQuery && normalizedQuery.isNotEmpty) {
        // Latin query against stripped Arabic rarely helps; skip.
      }

      // Check Translation (Irfan + Hind/Pak)
      if (!isMatch && searchTranslation) {
        final irfan = aya.tarjumaIrfan?.toLowerCase() ?? '';
        final hind = aya.tarjumaHind?.toLowerCase() ?? '';
        final pak = aya.tarjumaPak?.toLowerCase() ?? '';
        if (irfan.contains(q) || hind.contains(q) || pak.contains(q)) {
          isMatch = true;
        }
      }

      // Check Tafseer
      if (!isMatch && searchTafseer && aya.withoutHtmlTafseer != null) {
        if (aya.withoutHtmlTafseer!.toLowerCase().contains(q)) {
          isMatch = true;
        }
      }

      if (isMatch) {
        results.add(aya);
      }
    }

    return results;
  }

  /// Surahs whose Arabic / Roman / English name matches [query].
  List<SurahMetadata> searchSurahs(String query) {
    final q = query.trim().toLowerCase();
    if (q.length < 2) return const [];
    final nq = normalizeArabic(q);
    return [
      for (final s in _surahMetadata)
        if (s.ename.toLowerCase().contains(q) ||
            s.tname.toLowerCase().contains(q) ||
            s.romanEngName.toLowerCase().contains(q) ||
            s.romanName.toLowerCase().contains(q) ||
            s.searchSurahName.toLowerCase().contains(q) ||
            normalizeArabic(s.name).contains(nq) ||
            normalizeArabic(s.surahName).contains(nq) ||
            s.index == q)
          s,
    ];
  }

  // ── Internal helpers ───────────────────────────────────────────

  Aya? _pickDailyAyat() {
    if (_quranData.isEmpty) return null;
    var small = _quranData
        .where((a) =>
            a.arabicText.length < 200 &&
            a.ayatNumber != '0' &&
            a.surahId != null &&
            a.paraId != null)
        .toList();
    if (small.isEmpty) small = _quranData;
    return small[Random().nextInt(small.length)];
  }

  static final _diacriticsRx = RegExp(
      r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u06DF-\u06E4\u06E7-\u06E8\u06EA-\u06EB]');
  static final _alifRx = RegExp(r'[\u0622\u0623\u0625\u0671]');
  static final _yehRx = RegExp(r'[\u06CC\u06D2]');
  static final _ornamentRx = RegExp(r'[\uEFB0-\uEFFF]');
  static final _zwRx = RegExp(r'[\u200B-\u200D\uFEFF]');
  static final _verseNumRx = RegExp(r'\(\d+\)');
  static final _digitsRx = RegExp(r'[0-9\u0660-\u0669]');

  static String normalizeArabic(String text) {
    if (text.isEmpty) return '';
    return text
        .replaceAll(_diacriticsRx, '')
        .replaceAll(_alifRx, '\u0627')
        .replaceAll('\u0629', '\u0647')
        .replaceAll('\u0649', '\u064A')
        .replaceAll(_yehRx, '\u064A')
        .replaceAll('\u06A9', '\u0643')
        .replaceAll(_ornamentRx, '')
        .replaceAll(_zwRx, '')
        .replaceAll(_verseNumRx, '')
        .replaceAll(_digitsRx, '')
        .trim();
  }
}

// ── Background Parse Helpers ──────────
List<SajdaModel> _parseSajdaIsolate(String json) => sajdaModelFromJson(json);
List<SurahMetadata> _parseSurahIsolate(String json) =>
    surahMetadataFromJson(json);
