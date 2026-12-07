import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../Provider/theme_provider.dart';

/// Soft rotating tips about useful features (offline audio, qari, favourites).
class FeatureTipsStrip extends StatefulWidget {
  const FeatureTipsStrip({super.key});

  @override
  State<FeatureTipsStrip> createState() => _FeatureTipsStripState();
}

class _FeatureTipsStripState extends State<FeatureTipsStrip> {
  static const _tips = [
    'Download a qari in Settings to listen offline — no internet needed.',
    'Change your default qari anytime in Settings → Reciter.',
    'Tap ♥ on a Surah or Para to save it in Favourites.',
    'Share a verse as an image — or a video with word highlights.',
    'Use Last Read in the Quran tab to jump back instantly.',
    'Float the player over other apps while you multitask (Android).',
    'Search by Surah name, Arabic word, Urdu word, or verse like 2:255.',
    'Turn on prayer notifications so you never miss Salah.',
  ];

  late int _index;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _index = DateTime.now().day % _tips.length;
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted) return;
      setState(() => _index = (_index + 1) % _tips.length);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = context.watch<ThemeProvider>().selectedTheme;
    final tip = _tips[_index];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color.lerp(color, Colors.white, 0.88)!,
              Color.lerp(color, Colors.white, 0.96)!,
            ],
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(0.28), width: 1.2),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.lightbulb_rounded, color: color, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'TIP',
                    style: TextStyle(
                      color: color,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 3),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    child: Text(
                      tip,
                      key: ValueKey<int>(_index),
                      style: TextStyle(
                        color: const Color(0xFF212121),
                        fontSize: 13,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
