import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../Helper/preference/saved_preferences.dart';
import '../Provider/quran_data_provider.dart';
import '../Provider/theme_provider.dart';
import '../Screens/MainPage/Quran/learn_tajweed_screen.dart';
import '../Utils/feature_flags.dart';
import '../widgets.dart';

/// The home screen's search: a full-width bar whose hint types out examples
/// of what can be searched (surahs, verse numbers, Arabic and Urdu words).
class HomeSearchBar extends StatefulWidget {
  final VoidCallback onTap;

  const HomeSearchBar({super.key, required this.onTap});

  @override
  State<HomeSearchBar> createState() => _HomeSearchBarState();
}

class _HomeSearchBarState extends State<HomeSearchBar>
    with SingleTickerProviderStateMixin {
  static const _examples = [
    'Search Surah Yasin…',
    'سورۃ الرحمٰن تلاش کریں…',
    'Try 2:255 — Ayat al-Kursi',
    'آیت الکرسی',
    'Search Surah Al-Kahf…',
    'ترجمہ میں تلاش کریں: رحمت',
    'Arabic words: الصبر',
    'Surah Al-Mulk, verse 1',
  ];

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  // The typed hint lives in a notifier: each tick rebuilds only the hint
  // text, never the bar (no setState).
  final ValueNotifier<_Hint> _hint = ValueNotifier(const _Hint('', true, false));
  Timer? _timer;
  int _example = 0;
  int _chars = 0;
  int _hold = 0;
  int _ticks = 0;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 55), (_) => _tick());
  }

  void _tick() {
    final text = _examples[_example];
    if (!_deleting) {
      if (_chars < text.length) {
        _chars++;
      } else if (++_hold > 28) {
        // Hold the full example for ~1.5 s, then erase it.
        _hold = 0;
        _deleting = true;
      }
    } else if (_chars > 0) {
      _chars = (_chars - 2).clamp(0, text.length);
    } else {
      _deleting = false;
      _example = (_example + 1) % _examples.length;
    }
    _ticks++;
    final current = _examples[_example];
    _hint.value = _Hint(
      current.substring(0, _chars.clamp(0, current.length)),
      (_ticks ~/ 8).isEven,
      RegExp(r'^[\u0600-\u06FF]').hasMatch(current),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulse.dispose();
    _hint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Search the Quran: surahs, verses, Arabic or Urdu words',
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, child) => Container(
            height: 46,
            padding: const EdgeInsets.only(left: 14, right: 6),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.18),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: Colors.white.withOpacity(0.30 + 0.35 * _pulse.value),
                width: 1.2,
              ),
            ),
            child: child,
          ),
          child: Row(
            children: [
              const Icon(Icons.search_rounded, color: Colors.white, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: ExcludeSemantics(
                  child: ValueListenableBuilder<_Hint>(
                    valueListenable: _hint,
                    builder: (context, h, _) => Text.rich(
                      TextSpan(children: [
                        TextSpan(text: h.text),
                        TextSpan(
                          text: '|',
                          style: TextStyle(
                              color: Colors.white
                                  .withOpacity(h.caret ? 0.9 : 0.0)),
                        ),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      textDirection:
                          h.rtl ? TextDirection.rtl : TextDirection.ltr,
                      textAlign: h.rtl ? TextAlign.right : TextAlign.left,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.92),
                        fontSize: h.rtl ? 15 : 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.22),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.mic_none_rounded,
                    color: Colors.white, size: 19),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The search hint at one moment of the typing animation.
class _Hint {
  final String text;
  final bool caret;
  final bool rtl;
  const _Hint(this.text, this.caret, this.rtl);
}

/// IQRA QARI — the AI Quran teacher — as a slim branded strip with the IQRA
/// logo, a gentle bounce every few seconds and a NEW chip.
class LearnQuranBanner extends StatefulWidget {
  final ThemeProvider bloc;

  const LearnQuranBanner({super.key, required this.bloc});

  @override
  State<LearnQuranBanner> createState() => _LearnQuranBannerState();
}

class _LearnQuranBannerState extends State<LearnQuranBanner>
    with TickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  // A light double bounce at the start of each 3.2 s cycle, then rest.
  late final AnimationController _cycle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  )..repeat();
  late final Animation<double> _bounce = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: -5.0).chain(CurveTween(curve: Curves.easeOut)), weight: 6),
    TweenSequenceItem(tween: Tween(begin: -5.0, end: 0.0).chain(CurveTween(curve: Curves.bounceOut)), weight: 9),
    TweenSequenceItem(tween: Tween(begin: 0.0, end: -2.0).chain(CurveTween(curve: Curves.easeOut)), weight: 4),
    TweenSequenceItem(tween: Tween(begin: -2.0, end: 0.0).chain(CurveTween(curve: Curves.easeIn)), weight: 4),
    TweenSequenceItem(tween: ConstantTween(0.0), weight: 77),
  ]).animate(_cycle);

  @override
  void dispose() {
    _pulse.dispose();
    _cycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!FeatureFlags.enableLearnQuran) return const SizedBox.shrink();
    final color = widget.bloc.selectedTheme;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final strip = Stack(
      clipBehavior: Clip.none,
      children: [
        Material(
          color: Colors.white,
          elevation: 5,
          shadowColor: color.withOpacity(0.25),
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              HapticFeedback.lightImpact();
              showLearnSurahPicker(context);
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 7, 10, 7),
              child: Row(
                children: [
                  // The IQRA logo on the theme colour, like the QURAN button.
                  Container(
                    width: 38,
                    height: 38,
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [color, Color.lerp(color, Colors.black, 0.25)!],
                      ),
                    ),
                    child: Image.asset('assets/images/iqra-white.png'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('IQRA QARI',
                            maxLines: 1,
                            style: TextStyle(
                                color: color,
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.4,
                                height: 1.1)),
                        const SizedBox(height: 2),
                        Text('AI QURAN TEACHER · RECITE & GET CORRECTED',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: Colors.grey[600],
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.mic_rounded, color: color, size: 20),
                  Icon(Icons.chevron_right_rounded, color: color, size: 22),
                ],
              ),
            ),
          ),
        ),
        // The floating NEW chip.
        Positioned(
          top: -8,
          right: 16,
          child: ScaleTransition(
            scale: Tween(begin: 0.94, end: 1.06).animate(
                CurvedAnimation(parent: _pulse, curve: Curves.easeInOut)),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                    colors: [Color(0xFFFF4D4F), Color(0xFFE11D48)]),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                      color: const Color(0xFFE11D48).withOpacity(0.45),
                      blurRadius: 8,
                      offset: const Offset(0, 3)),
                ],
              ),
              child: const Text('NEW',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1)),
            ),
          ),
        ),
      ],
    );
    if (reduceMotion) return strip;
    return AnimatedBuilder(
      animation: _bounce,
      builder: (context, child) =>
          Transform.translate(offset: Offset(0, _bounce.value), child: child),
      child: strip,
    );
  }
}

/// Lets the learner pick what to learn: where they left off, a short surah,
/// or any surah.
Future<void> showLearnSurahPicker(BuildContext context) async {
  if (!FeatureFlags.enableLearnQuran) return;
  final quran = context.read<QuranDataProvider>();
  final color = context.read<ThemeProvider>().selectedTheme;
  final lastRead = await SavedPrefernces.getLastRead();
  if (!context.mounted) return;

  void open(int surah, {int ayah = 1}) {
    final ayats = quran.getAyatsBySurah(surah);
    if (ayats.isEmpty) return;
    final i = ayats.indexWhere((a) => a.ayatNumberInt == ayah);
    Navigator.of(context).pop();
    push(context, LearnTajweedScreen(ayats: ayats, initialIndex: i < 0 ? 0 : i));
  }

  final lastSurah = lastRead != null && lastRead['type'] == 'surah'
      ? int.tryParse('${lastRead['id']}')
      : null;
  final lastAyah = int.tryParse('${lastRead?['lastReadAyat'] ?? 1}') ?? 1;
  const starters = [1, 112, 113, 114, 108, 103];

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      maxChildSize: 0.94,
      minChildSize: 0.4,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
        children: [
          Center(
            child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(4))),
          ),
          const SizedBox(height: 16),
          Text('IQRA QARI · AI Quran teacher',
              style: TextStyle(
                  color: color, fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
              'Recite ayah by ayah. Every word turns green or red, and you move on when it\'s all right.',
              style: TextStyle(color: Colors.grey[700], fontSize: 13)),
          if (lastSurah != null) ...[
            const SizedBox(height: 16),
            Material(
              color: color,
              borderRadius: BorderRadius.circular(18),
              child: ListTile(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18)),
                leading: const Icon(Icons.play_circle_fill_rounded,
                    color: Colors.white, size: 30),
                title: const Text('Continue where you left off',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w700)),
                subtitle: Text(
                    '${quran.getSurahMetadata(lastSurah)?.romanName ?? 'Surah $lastSurah'} · Ayah $lastAyah',
                    style: const TextStyle(color: Colors.white70)),
                onTap: () => open(lastSurah, ayah: lastAyah),
              ),
            ),
          ],
          const SizedBox(height: 18),
          Text('Start with a short surah',
              style: TextStyle(
                  color: Colors.grey[800],
                  fontWeight: FontWeight.w700,
                  fontSize: 14)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final id in starters)
                ActionChip(
                  label: Text(quran.getSurahMetadata(id)?.romanName ?? 'Surah $id'),
                  labelStyle:
                      TextStyle(color: color, fontWeight: FontWeight.w600),
                  backgroundColor: color.withOpacity(0.08),
                  side: BorderSide(color: color.withOpacity(0.2)),
                  onPressed: () => open(id),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text('All surahs',
              style: TextStyle(
                  color: Colors.grey[800],
                  fontWeight: FontWeight.w700,
                  fontSize: 14)),
          const SizedBox(height: 6),
          for (final s in quran.surahMetadata)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                radius: 17,
                backgroundColor: color.withOpacity(0.1),
                child: Text('${s.surahId}',
                    style: TextStyle(
                        color: color,
                        fontSize: 12,
                        fontWeight: FontWeight.w700)),
              ),
              title: Text(s.romanName,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('${s.surahTotalAyaat} ayahs'),
              trailing: Text(s.surahName,
                  style: TextStyle(color: color, fontSize: 18)),
              onTap: () => open(s.surahId),
            ),
        ],
      ),
    ),
  );
}
