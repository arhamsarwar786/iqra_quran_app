import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../Provider/prayer_provider.dart';
import '../Provider/theme_provider.dart';
import '../Screens/MainPage/Calendar/CalendarScreen.dart';
import '../Services/hijri_service.dart';

/// Home banner: days until Ramadan (theme colours, Maghrib day rollover,
/// a short rotating phrase).
class RamadanCountdownCard extends StatelessWidget {
  const RamadanCountdownCard({super.key});

  DateTime? _maghribToday(PrayerProvider prayers) {
    final list = prayers.prayerData?['fardList'] as List?;
    if (list == null) return null;
    for (final entry in list) {
      if (entry is Map && entry['name'] == 'Maghrib') {
        final t = entry['dateTime'];
        if (t is DateTime) return t;
      }
    }
    return null;
  }

  static String _phraseSoon(int days) {
    if (days <= 7) {
      return 'Almost here — prepare with Qur’an and dua';
    }
    if (days <= 30) {
      return 'The blessed month is near — increase in good deeds';
    }
    if (days <= 60) {
      return 'A season of mercy is approaching — prepare your heart';
    }
    final phrases = [
      'Fasting, Qur’an and dua — begin preparing gently',
      'Ramadan is a gift — start with small daily habits',
      'May this countdown fill your heart with hope',
    ];
    return phrases[days % phrases.length];
  }

  static String _phraseToday(int day) {
    if (day == 1) return 'Ramadan Mubarak — may this month be accepted';
    if (day >= 21) return 'The last nights — seek Laylatul Qadr';
    final phrases = [
      'May your fasts and prayers be accepted',
      'A day of mercy — keep the Qur’an close',
      'Patience, gratitude and remembrance today',
    ];
    return phrases[day % phrases.length];
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final color = theme.selectedTheme;
    final soft = Color.lerp(color, Colors.white, 0.92)!;
    final deep = Color.lerp(color, Colors.black, 0.18)!;
    final offset = theme.hijriOffset;
    final maghrib = _maghribToday(context.watch<PrayerProvider>());
    final days = HijriService.daysUntilRamadan(offset, maghrib);
    final dayOf = HijriService.ramadanDay(offset, maghrib);
    final inRamadan = dayOf != null;
    final count = inRamadan ? dayOf : (days ?? 0);
    final phrase =
        inRamadan ? _phraseToday(dayOf) : _phraseSoon(days ?? 0);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Material(
        color: Colors.white,
        elevation: 4,
        shadowColor: color.withOpacity(0.22),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            HapticFeedback.selectionClick();
            final target = HijriService.nextRamadanGregorian(offset, maghrib);
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => CalendarScreen(
                  initialDate: target,
                  jumpToRamadan: true,
                ),
              ),
            );
          },
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: soft, width: 1.5),
              gradient: LinearGradient(
                colors: [
                  Colors.white,
                  Color.lerp(color, Colors.white, 0.88)!,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [color, deep],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: color.withOpacity(0.28),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.nightlight_round,
                      color: Colors.white,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          inRamadan ? 'RAMADAN MUBARAK' : 'RAMADAN COUNTDOWN',
                          style: TextStyle(
                            color: color,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 4),
                        RichText(
                          text: TextSpan(
                            style: TextStyle(
                              color: Colors.grey[850],
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              height: 1.25,
                            ),
                            children: inRamadan
                                ? [
                                    const TextSpan(text: 'Day '),
                                    TextSpan(
                                      text: '$count',
                                      style: TextStyle(
                                        color: color,
                                        fontSize: 26,
                                        fontWeight: FontWeight.w800,
                                        height: 1,
                                      ),
                                    ),
                                    const TextSpan(text: ' of the blessed month'),
                                  ]
                                : [
                                    const TextSpan(text: 'About '),
                                    TextSpan(
                                      text: '$count',
                                      style: TextStyle(
                                        color: color,
                                        fontSize: 26,
                                        fontWeight: FontWeight.w800,
                                        height: 1,
                                      ),
                                    ),
                                    const TextSpan(text: ' days to go'),
                                  ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          phrase,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 12.5,
                            height: 1.35,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: color, size: 22),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
