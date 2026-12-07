import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:provider/provider.dart';
import 'package:iqra/Provider/audio_provider.dart';
import 'package:iqra/Provider/quran_data_provider.dart';
import 'package:iqra/Provider/theme_provider.dart';
import 'package:iqra/Models/aya_list_model.dart';
import 'package:iqra/Models/surah_metadata_model.dart';
import 'package:iqra/Screens/MainPage/Quran/Quranview.dart';
import 'package:iqra/Screens/MainPage/Quran/verse_detail_screen.dart';
import 'package:iqra/widgets.dart';
import 'package:just_audio/just_audio.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'dart:developer' as dev;

class SearchScreen extends StatefulWidget {
  const SearchScreen({Key? key}) : super(key: key);

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static const _recentKey = 'quran_search_recent_v1';
  static const _maxRecent = 8;

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final stt.SpeechToText _speech = stt.SpeechToText();
  final AudioPlayer _audioPlayer = AudioPlayer();

  bool _isListening = false;
  bool _searchArabic = true;
  bool _searchTranslation = true;
  bool _searchTafseer = true;

  List<Aya> _results = [];
  List<SurahMetadata> _surahMatches = [];
  List<String> _recentSearches = [];
  bool _isSearching = false;
  Timer? _debounce;
  int? _playingIndex;

  // Discover content — Urdu words that exist widely in translations
  static const _urduTopics = [
    'اللہ',
    'جنت',
    'صبر',
    'رحمت',
    'ایمان',
    'ہدایت',
    'دعا',
    'نور',
    'شکر',
    'تقویٰ',
  ];

  static const _arabicWords = [
    'الرحمن',
    'صبر',
    'نور',
    'جنة',
    'هدى',
    'الصلاة',
    'الرحيم',
  ];

  static const List<Map<String, String>> _verseJumps = [
    {'ref': '2:255', 'label': 'آیۃ الکرسی'},
    {'ref': '36:1', 'label': 'یٰس'},
    {'ref': '67:1', 'label': 'الملک'},
    {'ref': '112:1', 'label': 'الاخلاص'},
    {'ref': '1:1', 'label': 'الفاتحہ'},
    {'ref': '18:1', 'label': 'الکہف'},
  ];

  static const List<Map<String, Object>> _popularSurahs = [
    {'id': 1, 'ar': 'الفاتحہ', 'en': 'Al-Fatiha'},
    {'id': 36, 'ar': 'یٰس', 'en': 'Ya-Sin'},
    {'id': 55, 'ar': 'الرحمٰن', 'en': 'Ar-Rahman'},
    {'id': 67, 'ar': 'الملک', 'en': 'Al-Mulk'},
    {'id': 18, 'ar': 'الکہف', 'en': 'Al-Kahf'},
    {'id': 56, 'ar': 'الواقعہ', 'en': "Al-Waqi'ah"},
  ];

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
    _requestMicrophonePermission();
    _loadRecent();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  Future<void> _loadRecent() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_recentKey) ?? [];
    if (mounted) setState(() => _recentSearches = list);
  }

  Future<void> _saveRecent(String query) async {
    final q = query.trim();
    if (q.length < 2) return;
    final prefs = await SharedPreferences.getInstance();
    final next = [q, ..._recentSearches.where((e) => e != q)].take(_maxRecent);
    final list = next.toList();
    await prefs.setStringList(_recentKey, list);
    if (mounted) setState(() => _recentSearches = list);
  }

  Future<void> _clearRecent() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_recentKey);
    if (mounted) setState(() => _recentSearches = []);
  }

  Future<void> _requestMicrophonePermission() async {
    var status = await Permission.microphone.status;
    if (status.isDenied) {
      await Permission.microphone.request();
    }
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _searchFocus.dispose();
    _debounce?.cancel();
    _audioPlayer.dispose();
    super.dispose();
  }

  bool _looksLikeVerseRef(String q) {
    final t = q.trim();
    return RegExp(r'^\d+\s*[:：\-]\s*\d+$').hasMatch(t) ||
        RegExp(r'^\d+\s+\d+$').hasMatch(t);
  }

  void _onSearchChanged() {
    if (_debounce?.isActive ?? false) _debounce!.cancel();

    final query = _searchController.text.trim();
    final ready = query.length >= 2 || _looksLikeVerseRef(query);
    if (ready) {
      if (mounted) setState(() => _isSearching = true);
    } else {
      if (mounted) {
        setState(() {
          _isSearching = false;
          _results = [];
          _surahMatches = [];
        });
      }
    }

    _debounce = Timer(const Duration(milliseconds: 380), () {
      _performSearch(_searchController.text);
    });
  }

  Future<void> _performSearch(String query, {bool saveRecent = false}) async {
    final trimmed = query.trim();
    final ready = trimmed.length >= 2 || _looksLikeVerseRef(trimmed);
    if (!ready) {
      if (mounted) {
        setState(() {
          _results = [];
          _surahMatches = [];
          _isSearching = false;
        });
      }
      return;
    }

    if (mounted) setState(() => _isSearching = true);

    final quranProvider =
        Provider.of<QuranDataProvider>(context, listen: false);
    final results = await quranProvider.searchQuran(
      trimmed,
      searchArabic: _searchArabic,
      searchTranslation: _searchTranslation,
      searchTafseer: _searchTafseer,
    );
    final surahs = quranProvider.searchSurahs(trimmed);

    if (mounted) {
      setState(() {
        _results = results;
        _surahMatches = surahs;
        _isSearching = false;
      });
    }
    if (saveRecent) await _saveRecent(trimmed);
  }

  void _applyQuery(String tip, {bool save = true}) {
    _searchController.text = tip;
    _searchController.selection = TextSelection.fromPosition(
      TextPosition(offset: tip.length),
    );
    _performSearch(tip, saveRecent: save);
  }

  void _openSurah(SurahMetadata surah, {int? ayah}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QuranView(
          suratNumber: surah.surahId,
          ayatCount: surah.ayas,
          surahName: surah.name,
          targetAyatNumber: ayah,
        ),
      ),
    );
  }

  void _openPopularSurah(int id, String arabicName) {
    final provider = context.read<QuranDataProvider>();
    final meta = provider.getSurahMetadata(id);
    if (meta != null) {
      _openSurah(meta);
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => QuranView(
            suratNumber: id,
            surahName: arabicName,
          ),
        ),
      );
    }
  }

  void _listen() async {
    var status = await Permission.microphone.status;

    if (status.isPermanentlyDenied) {
      _showSettingsDialog();
      return;
    }

    if (status.isDenied) {
      status = await Permission.microphone.request();
      if (!status.isGranted) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content:
                  Text("Microphone permission is required for voice search")),
        );
        return;
      }
    }

    bool available = await _speech.initialize(
      onStatus: (val) => dev.log("Speech status: $val"),
      onError: (val) => dev.log("Speech error: ${val.errorMsg}"),
    );

    if (available) {
      _showVoiceSearchDialog();
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("Speech recognition is not available or disabled")),
      );
    }
  }

  void _showVoiceSearchDialog() {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: "Voice Search",
      barrierColor: Colors.black.withOpacity(0.5),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, anim1, anim2) {
        return _VoiceSearchDialog(
          speech: _speech,
          onSearch: (text) {
            _searchController.text = text;
            _performSearch(text, saveRecent: true);
          },
        );
      },
      transitionBuilder: (context, anim1, anim2, child) {
        return FadeTransition(
          opacity: anim1,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.8, end: 1.0).animate(
              CurvedAnimation(parent: anim1, curve: Curves.easeOutBack),
            ),
            child: child,
          ),
        );
      },
    );
  }

  void _showSettingsDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Permission Required"),
        content: const Text(
            "Microphone access is permanently denied. Please enable it in your device settings to use voice search."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              openAppSettings();
            },
            child: const Text("Open Settings"),
          ),
        ],
      ),
    );
  }

  Future<void> _playRecitation(Aya aya, int index) async {
    try {
      if (_playingIndex == index) {
        await _audioPlayer.stop();
        if (mounted) setState(() => _playingIndex = null);
        return;
      }

      if (mounted) setState(() => _playingIndex = index);

      final recitation = context.read<AudioProvider>();
      if (recitation.isPlaying) await recitation.pausePlayback();

      final String audioUrl =
          QuranDataProvider.recitationUrl(aya.surahId, aya.ayatNumber);

      await _audioPlayer.setUrl(audioUrl);
      _audioPlayer.play();

      _audioPlayer.playerStateStream.listen((state) {
        if (state.processingState == ProcessingState.completed) {
          if (mounted) setState(() => _playingIndex = null);
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() => _playingIndex = null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content:
                  Text("Error playing audio: ${e.toString().split('\n')[0]}")),
        );
      }
    }
  }

  String? _bestTranslation(Aya aya, String query) {
    final q = query.toLowerCase();
    final candidates = [
      aya.tarjumaIrfan,
      aya.tarjumaHind,
      aya.tarjumaPak,
    ];
    for (final t in candidates) {
      if (t != null && t.isNotEmpty && t.toLowerCase().contains(q)) {
        return t;
      }
    }
    return aya.tarjumaIrfan?.isNotEmpty == true
        ? aya.tarjumaIrfan
        : (aya.tarjumaHind?.isNotEmpty == true
            ? aya.tarjumaHind
            : aya.tarjumaPak);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Provider.of<ThemeProvider>(context);
    final quranProvider = Provider.of<QuranDataProvider>(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      appBar: customAppBar(context, "SEARCH QURAN"),
      body: SafeArea(
        child: Column(
          children: [
            _buildSearchField(theme),
            _buildFilterChips(theme),
            Expanded(
              child: _buildBody(theme, quranProvider),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchField(ThemeProvider theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: theme.selectedTheme.withOpacity(0.14)),
          boxShadow: [
            BoxShadow(
              color: theme.selectedTheme.withOpacity(0.07),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: TextField(
          controller: _searchController,
          focusNode: _searchFocus,
          textInputAction: TextInputAction.search,
          style: TextStyle(
            fontSize: 16,
            color: Colors.black87,
            fontFamily: theme.urduFontFamily,
          ),
          decoration: InputDecoration(
            hintText: "سورہ، آیت (2:255)، عربی یا اردو لفظ…",
            hintStyle: TextStyle(
              color: Colors.grey.withOpacity(0.7),
              fontFamily: theme.urduFontFamily,
              fontSize: 14,
            ),
            prefixIcon: Icon(Icons.search_rounded, color: theme.selectedTheme),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_searchController.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.clear, size: 20),
                    onPressed: () {
                      _searchController.clear();
                      setState(() {
                        _results = [];
                        _surahMatches = [];
                      });
                    },
                  ),
                IconButton(
                  tooltip: 'Voice search',
                  icon: Icon(_isListening ? Icons.mic : Icons.mic_none,
                      color: _isListening ? Colors.red : theme.selectedTheme),
                  onPressed: _listen,
                ),
              ],
            ),
            border: InputBorder.none,
            contentPadding:
                const EdgeInsets.symmetric(vertical: 15, horizontal: 12),
          ),
          onSubmitted: (q) => _performSearch(q, saveRecent: true),
        ),
      ),
    );
  }

  Widget _buildFilterChips(ThemeProvider theme) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(
        children: [
          _filterChip("Arabic · عربی", _searchArabic,
              (val) => setState(() => _searchArabic = val), theme),
          const SizedBox(width: 8),
          _filterChip("Tarjuma · ترجمہ", _searchTranslation,
              (val) => setState(() => _searchTranslation = val), theme),
          const SizedBox(width: 8),
          _filterChip("Tafseer · تفسیر", _searchTafseer,
              (val) => setState(() => _searchTafseer = val), theme),
        ],
      ),
    );
  }

  Widget _filterChip(String label, bool selected, Function(bool) onSelected,
      ThemeProvider theme) {
    return FilterChip(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      label: Text(label),
      selected: selected,
      onSelected: (val) {
        onSelected(val);
        _performSearch(_searchController.text);
      },
      selectedColor: theme.selectedTheme.withOpacity(0.18),
      checkmarkColor: theme.selectedTheme,
      labelStyle: TextStyle(
        fontSize: 12,
        color: selected ? theme.selectedTheme : Colors.grey[700],
        fontWeight: selected ? FontWeight.bold : FontWeight.w500,
      ),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
            color: selected ? theme.selectedTheme : Colors.grey[300]!),
      ),
    );
  }

  Widget _buildBody(ThemeProvider theme, QuranDataProvider quranProvider) {
    final query = _searchController.text.trim();
    final ready = query.length >= 2 || _looksLikeVerseRef(query);

    if (!ready) {
      return _buildDiscover(theme, quranProvider);
    }

    if (_isSearching) {
      return Center(
        child: CircularProgressIndicator(color: theme.selectedTheme),
      );
    }

    if (_results.isEmpty && _surahMatches.isEmpty) {
      return _buildNoResults(theme, query);
    }

    return SelectionArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 28),
        children: [
          if (_surahMatches.isNotEmpty) ...[
            _sectionHeader(
              theme,
              'Surahs · سورتیں',
              '${_surahMatches.length}',
            ),
            const SizedBox(height: 8),
            ..._surahMatches.take(8).map((s) => _buildSurahCard(s, theme)),
            const SizedBox(height: 16),
          ],
          if (_results.isNotEmpty) ...[
            _sectionHeader(
              theme,
              'Ayahs · آیات',
              '${_results.length} found',
            ),
            const SizedBox(height: 8),
            ...List.generate(_results.length, (index) {
              final aya = _results[index];
              final surah = quranProvider
                  .getSurahMetadata(int.parse(aya.surahId ?? "1"));
              final isPlaying = _playingIndex == index;
              return _buildResultCard(
                  aya, surah, theme, quranProvider, index, isPlaying, query);
            }),
          ],
        ],
      ),
    );
  }

  Widget _sectionHeader(ThemeProvider theme, String title, String count) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.grey[800],
              fontSize: 15,
            ),
          ),
          const Spacer(),
          Text(
            count,
            style: TextStyle(
              color: theme.selectedTheme,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSurahCard(SurahMetadata surah, ThemeProvider theme) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.selectedTheme.withOpacity(0.12)),
      ),
      child: ListTile(
        onTap: () {
          _saveRecent(_searchController.text.trim());
          _openSurah(surah);
        },
        leading: CircleAvatar(
          backgroundColor: theme.selectedTheme.withOpacity(0.12),
          child: Text(
            '${surah.surahId}',
            style: TextStyle(
              color: theme.selectedTheme,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ),
        title: Text(
          surah.name,
          textAlign: TextAlign.right,
          style: TextStyle(
            fontFamily: theme.arabicFontFamily,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          '${surah.tname} · ${surah.ename} · ${surah.ayas} ayat',
          style: TextStyle(fontSize: 12, color: Colors.grey[600]),
        ),
        trailing: Icon(Icons.chevron_right, color: theme.selectedTheme),
      ),
    );
  }

  Widget _buildDiscover(ThemeProvider theme, QuranDataProvider quranProvider) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        _howToCard(theme),
        if (_recentSearches.isNotEmpty) ...[
          const SizedBox(height: 18),
          _rowTitle(
            theme,
            'Recent · حالیہ',
            action: TextButton(
              onPressed: _clearRecent,
              child: Text(
                'Clear',
                style: TextStyle(color: Colors.grey[600], fontSize: 12),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in _recentSearches)
                ActionChip(
                  avatar: Icon(Icons.history, size: 16, color: theme.selectedTheme),
                  label: Text(r),
                  backgroundColor: Colors.white,
                  side: BorderSide(color: theme.selectedTheme.withOpacity(0.2)),
                  labelStyle: TextStyle(
                    fontFamily: theme.urduFontFamily,
                    color: const Color(0xFF212121),
                    fontSize: 13,
                  ),
                  onPressed: () => _applyQuery(r, save: true),
                ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        _rowTitle(theme, 'Jump to verse · آیت کھولیں'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final v in _verseJumps)
              ActionChip(
                label: Text('${v['ref']}  ${v['label']}'),
                backgroundColor: theme.selectedTheme.withOpacity(0.08),
                side: BorderSide(color: theme.selectedTheme.withOpacity(0.25)),
                labelStyle: TextStyle(
                  fontFamily: theme.urduFontFamily,
                  color: theme.selectedTheme,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
                onPressed: () => _applyQuery(v['ref']!, save: true),
              ),
          ],
        ),
        const SizedBox(height: 20),
        _rowTitle(theme, 'Popular Surahs · مشہور سورتیں'),
        const SizedBox(height: 8),
        ..._popularSurahs.map((s) {
          final id = s['id'] as int;
          final ar = s['ar'] as String;
          final en = s['en'] as String;
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.grey.withOpacity(0.15)),
            ),
            child: ListTile(
              dense: true,
              onTap: () => _openPopularSurah(id, ar),
              leading: CircleAvatar(
                radius: 18,
                backgroundColor: theme.selectedTheme.withOpacity(0.1),
                child: Text(
                  '$id',
                  style: TextStyle(
                    color: theme.selectedTheme,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              title: Text(
                ar,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontFamily: theme.arabicFontFamily,
                  fontSize: 17,
                ),
              ),
              subtitle: Text(en, style: const TextStyle(fontSize: 12)),
              trailing: Icon(Icons.menu_book_rounded,
                  color: theme.selectedTheme.withOpacity(0.7), size: 20),
            ),
          );
        }),
        const SizedBox(height: 12),
        _rowTitle(theme, 'Urdu topics · اردو موضوعات'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final tip in _urduTopics)
              ActionChip(
                label: Text(tip),
                backgroundColor: Colors.white,
                side: BorderSide(color: theme.selectedTheme.withOpacity(0.22)),
                labelStyle: TextStyle(
                  fontFamily: theme.urduFontFamily,
                  color: theme.selectedTheme,
                  fontWeight: FontWeight.w600,
                ),
                onPressed: () => _applyQuery(tip),
              ),
          ],
        ),
        const SizedBox(height: 18),
        _rowTitle(theme, 'Arabic words · عربی الفاظ'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final tip in _arabicWords)
              ActionChip(
                label: Text(tip),
                backgroundColor: Colors.white,
                side: BorderSide(color: Colors.grey.withOpacity(0.3)),
                labelStyle: TextStyle(
                  fontFamily: theme.arabicFontFamily,
                  color: Colors.grey[800],
                  fontSize: 15,
                ),
                onPressed: () => _applyQuery(tip),
              ),
          ],
        ),
      ],
    );
  }

  Widget _howToCard(ThemeProvider theme) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            theme.selectedTheme.withOpacity(0.14),
            theme.selectedTheme.withOpacity(0.04),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.selectedTheme.withOpacity(0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.tips_and_updates_rounded,
                  color: theme.selectedTheme, size: 22),
              const SizedBox(width: 8),
              Text(
                'How to search',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: theme.selectedTheme,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _tipLine(theme, '2:255', 'Open a verse by number (Surah:Ayah)'),
          _tipLine(theme, 'Yasin / یٰس', 'Find a Surah by name'),
          _tipLine(theme, 'جنت · صبر', 'Search Urdu translation words'),
          _tipLine(theme, 'الرحمن', 'Search Arabic Quran text'),
          _tipLine(theme, '🎤', 'Tap mic for Urdu voice search'),
        ],
      ),
    );
  }

  Widget _tipLine(ThemeProvider theme, String sample, String desc) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.85),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              sample,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12,
                color: theme.selectedTheme,
                fontFamily: theme.urduFontFamily,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              desc,
              style: TextStyle(fontSize: 13, color: Colors.grey[800], height: 1.3),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rowTitle(ThemeProvider theme, String title, {Widget? action}) {
    return Row(
      children: [
        Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 15,
            color: const Color(0xFF212121),
          ),
        ),
        const Spacer(),
        if (action != null) action,
      ],
    );
  }

  Widget _buildNoResults(ThemeProvider theme, String query) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
      children: [
        Icon(Icons.search_off_rounded,
            size: 56, color: theme.selectedTheme.withOpacity(0.45)),
        const SizedBox(height: 16),
        Text(
          "No results for '$query'",
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Colors.grey[800],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Try a Surah name, Arabic word, Urdu word, or verse like 2:255.\n'
          'Turn filters on/off above if needed.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: Colors.grey[600], height: 1.4),
        ),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final tip in ['2:255', 'جنت', 'الرحمن', 'Yasin'])
              ActionChip(
                label: Text(tip),
                onPressed: () => _applyQuery(tip),
                backgroundColor: Colors.white,
                side: BorderSide(color: theme.selectedTheme.withOpacity(0.25)),
                labelStyle: TextStyle(color: theme.selectedTheme),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildHighlightedText(String text, String query, TextStyle style,
      ThemeProvider theme, TextAlign align,
      {int? maxLines}) {
    if (query.isEmpty) {
      return Text(
        text,
        style: style,
        textAlign: align,
        maxLines: maxLines,
      );
    }

    final String cleanQuery = QuranDataProvider.normalizeArabic(query).trim();
    if (cleanQuery.isEmpty) {
      return Text(text, style: style, textAlign: align, maxLines: maxLines);
    }

    List<TextSpan> spans = [];
    int start = 0;

    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();
    int literalIdx = lowerText.indexOf(lowerQuery);

    if (literalIdx != -1) {
      while (true) {
        final int index = lowerText.indexOf(lowerQuery, start);
        if (index < 0) {
          spans.add(TextSpan(text: text.substring(start)));
          break;
        }
        if (index > start) {
          spans.add(TextSpan(text: text.substring(start, index)));
        }
        spans.add(TextSpan(
          text: text.substring(index, index + lowerQuery.length),
          style: style.copyWith(
            backgroundColor: theme.selectedTheme.withOpacity(0.2),
            color: theme.selectedTheme,
            fontWeight: FontWeight.bold,
          ),
        ));
        start = index + lowerQuery.length;
      }
      return Text.rich(
        TextSpan(children: spans, style: style),
        textAlign: align,
        maxLines: maxLines,
      );
    }

    String diacritics =
        r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u06DF-\u06E4\u06E7-\u06E8\u06EA-\u06EB]*';
    StringBuffer regexBuf = StringBuffer();
    for (int i = 0; i < cleanQuery.length; i++) {
      String char = cleanQuery[i];
      if (r'\.^$*+?-()[]{}\|'.contains(char)) {
        regexBuf.write('\\$char');
      } else {
        regexBuf.write(char);
      }
      regexBuf.write(diacritics);
    }

    RegExp regex;
    try {
      regex = RegExp(regexBuf.toString(), caseSensitive: false);
    } catch (_) {
      regex = RegExp(RegExp.escape(cleanQuery), caseSensitive: false);
    }

    spans = [];
    start = 0;

    final matches = regex.allMatches(text);
    if (matches.isEmpty) {
      return Text(text, style: style, textAlign: align, maxLines: maxLines);
    }

    for (final match in matches) {
      if (match.start > start) {
        spans.add(TextSpan(text: text.substring(start, match.start)));
      }
      spans.add(TextSpan(
        text: text.substring(match.start, match.end),
        style: style.copyWith(
          backgroundColor: theme.selectedTheme.withOpacity(0.2),
          color: theme.selectedTheme,
          fontWeight: FontWeight.bold,
        ),
      ));
      start = match.end;
    }
    if (start < text.length) {
      spans.add(TextSpan(text: text.substring(start)));
    }

    return Text.rich(
      TextSpan(children: spans, style: style),
      textAlign: align,
      maxLines: maxLines,
    );
  }

  Widget _buildResultCard(
      Aya aya,
      SurahMetadata? surah,
      ThemeProvider theme,
      QuranDataProvider quranProvider,
      int index,
      bool isPlaying,
      String query) {
    final translation = _bestTranslation(aya, query);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
            color: theme.selectedTheme.withOpacity(0.14), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: theme.selectedTheme.withOpacity(0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              _saveRecent(query);
              push(
                context,
                VerseDetailScreen(
                  aya: aya,
                  surahMetadata: surah,
                  searchQuery: query,
                ),
              );
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: theme.selectedTheme.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.auto_stories_rounded,
                                size: 14, color: theme.selectedTheme),
                            const SizedBox(width: 6),
                            Text(
                              "${surah?.name ?? ""} : ${aya.ayatNumber}",
                              style: TextStyle(
                                color: theme.selectedTheme,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                fontFamily: theme.arabicFontFamily,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Play ayah',
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          isPlaying
                              ? Icons.stop_circle_outlined
                              : Icons.play_circle_outline,
                          color: theme.selectedTheme,
                        ),
                        onPressed: () => _playRecitation(aya, index),
                      ),
                      Icon(Icons.open_in_new_rounded,
                          size: 16, color: Colors.grey[400]),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _buildHighlightedText(
                    aya.arabicText,
                    query,
                    TextStyle(
                      fontSize: 24,
                      fontFamily: theme.arabicFontFamily,
                      height: 1.55,
                      color: const Color(0xFF1E272E),
                    ),
                    theme,
                    TextAlign.right,
                  ),
                  if (_searchTranslation &&
                      (translation?.isNotEmpty ?? false)) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: _buildHighlightedText(
                        translation!,
                        query,
                        TextStyle(
                          fontSize: 16,
                          fontFamily: theme.urduFontFamily,
                          color: const Color(0xFF485460),
                          height: 1.45,
                        ),
                        theme,
                        TextAlign.right,
                      ),
                    ),
                  ],
                  if (_searchTafseer &&
                      (aya.withoutHtmlTafseer?.isNotEmpty ?? false)) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.selectedTheme.withOpacity(0.04),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            "تفسیر",
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: theme.selectedTheme.withOpacity(0.75),
                              fontFamily: theme.urduFontFamily,
                            ),
                          ),
                          const SizedBox(height: 4),
                          _buildHighlightedText(
                            _getTafseerSnippet(aya.withoutHtmlTafseer!, query),
                            query,
                            TextStyle(
                              fontSize: 13,
                              color: const Color(0xFF576574),
                              fontFamily: theme.urduFontFamily,
                              height: 1.4,
                            ),
                            theme,
                            TextAlign.right,
                            maxLines: 3,
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _getTafseerSnippet(String fullTafseer, String query) {
    if (fullTafseer.isEmpty) return "";
    if (query.trim().isEmpty) {
      return fullTafseer.length > 180
          ? "${fullTafseer.substring(0, 180)}..."
          : fullTafseer;
    }

    final String cleanQuery = QuranDataProvider.normalizeArabic(query).trim();
    if (cleanQuery.isEmpty) {
      return fullTafseer.length > 180
          ? "${fullTafseer.substring(0, 180)}..."
          : fullTafseer;
    }

    int literalIdx = fullTafseer.toLowerCase().indexOf(query.toLowerCase());
    if (literalIdx != -1) {
      int start = literalIdx - 80;
      int end = literalIdx + query.length + 100;

      if (start < 0) start = 0;
      if (end > fullTafseer.length) end = fullTafseer.length;

      String snippet = fullTafseer.substring(start, end);
      if (start > 0) snippet = "...$snippet";
      if (end < fullTafseer.length) snippet = "$snippet...";

      return snippet;
    }

    String diacritics =
        r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u06DF-\u06E4\u06E7-\u06E8\u06EA-\u06EB]*';
    StringBuffer regexBuf = StringBuffer();
    for (int i = 0; i < cleanQuery.length; i++) {
      String char = cleanQuery[i];
      if (r'\.^$*+?-()[]{}\|'.contains(char)) {
        regexBuf.write('\\$char');
      } else {
        regexBuf.write(char);
      }
      regexBuf.write(diacritics);
    }

    RegExp regex;
    try {
      regex = RegExp(regexBuf.toString(), caseSensitive: false);
    } catch (_) {
      regex = RegExp(RegExp.escape(cleanQuery), caseSensitive: false);
    }

    final match = regex.firstMatch(fullTafseer);
    if (match != null) {
      int start = match.start - 80;
      int end = match.end + 100;

      if (start < 0) start = 0;
      if (end > fullTafseer.length) end = fullTafseer.length;

      String snippet = fullTafseer.substring(start, end);
      if (start > 0) snippet = "...$snippet";
      if (end < fullTafseer.length) snippet = "$snippet...";

      return snippet;
    }

    return fullTafseer.length > 180
        ? "${fullTafseer.substring(0, 180)}..."
        : fullTafseer;
  }
}

class _VoiceSearchDialog extends StatefulWidget {
  final stt.SpeechToText speech;
  final Function(String) onSearch;

  const _VoiceSearchDialog({
    Key? key,
    required this.speech,
    required this.onSearch,
  }) : super(key: key);

  @override
  State<_VoiceSearchDialog> createState() => _VoiceSearchDialogState();
}

class _VoiceSearchDialogState extends State<_VoiceSearchDialog> {
  double _level = 0.0;
  late TextEditingController _controller;
  late FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: "");
    _focusNode = FocusNode();
    _focusNode.addListener(() {
      if (_focusNode.hasFocus) {
        widget.speech.stop();
      }
    });
    _startListening();
  }

  @override
  void dispose() {
    widget.speech.stop();
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _startListening() {
    widget.speech.listen(
      localeId: "ur-PK",
      onResult: (val) {
        if (!_focusNode.hasFocus) {
          setState(() {
            _controller.text = val.recognizedWords;
            _controller.selection = TextSelection.fromPosition(
              TextPosition(offset: _controller.text.length),
            );
          });

          if (val.finalResult && val.recognizedWords.trim().isNotEmpty) {
            Future.delayed(const Duration(milliseconds: 500), () {
              if (mounted) {
                widget.onSearch(val.recognizedWords.trim());
                Navigator.pop(context);
              }
            });
          }
        }
      },
      onSoundLevelChange: (level) {
        setState(() {
          _level = level;
        });
      },
      listenFor: const Duration(seconds: 60),
      pauseFor: const Duration(seconds: 5),
      listenMode: stt.ListenMode.dictation,
      cancelOnError: true,
      partialResults: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Provider.of<ThemeProvider>(context);

    return Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
        elevation: 20,
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 100,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      _PulseCircle(level: _level, color: theme.selectedTheme),
                      Container(
                        decoration: BoxDecoration(
                          color: theme.selectedTheme,
                          shape: BoxShape.circle,
                        ),
                        padding: const EdgeInsets.all(15),
                        child: const Icon(Icons.mic,
                            color: Colors.white, size: 40),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  "اب بولیں (اردو)...",
                  style: TextStyle(
                    color: theme.selectedTheme,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    fontFamily: theme.urduFontFamily,
                  ),
                ),
                const SizedBox(height: 25),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 15, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: Colors.grey[300]!),
                  ),
                  child: TextField(
                    controller: _controller,
                    focusNode: _focusNode,
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    maxLines: 3,
                    style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w500,
                        color: Colors.black87,
                        fontFamily: theme.urduFontFamily),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText: "آپ کی آواز یہاں نظر آئے گی...",
                      hintTextDirection: TextDirection.rtl,
                    ),
                  ),
                ),
                const SizedBox(height: 30),
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text("Cancel",
                            style: TextStyle(color: Colors.grey)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          final searchText = _controller.text.trim();
                          if (searchText.isNotEmpty) {
                            widget.onSearch(searchText);
                            Navigator.pop(context);
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: theme.selectedTheme,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text("Search",
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ));
  }
}

class _PulseCircle extends StatelessWidget {
  final double level;
  final Color color;

  const _PulseCircle({required this.level, required this.color});

  @override
  Widget build(BuildContext context) {
    double scale = 1.0 + (level.abs() / 15.0).clamp(0.0, 1.0);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 1.0, end: scale),
      duration: const Duration(milliseconds: 100),
      builder: (context, value, child) {
        return Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 80 * value,
              height: 80 * value,
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
            ),
            Container(
              width: 110 * value,
              height: 110 * value,
              decoration: BoxDecoration(
                color: color.withOpacity(0.05),
                shape: BoxShape.circle,
              ),
            ),
          ],
        );
      },
    );
  }
}
