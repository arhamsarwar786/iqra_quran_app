/// One everyayah.com Hafs Arabic reciter the app can play and download.
class Reciter {
  final String id;
  final String name;
  final String style;
  final String bitrate;
  final String folder;
  final bool isDefault;

  /// Quran.com `/recitations/{id}` that has word-level `segments` matching
  /// this everyayah recording. Null when no native timings exist (share
  /// video then falls back to scaled Alafasy segments).
  final int? quranComRecitationId;

  const Reciter({
    required this.id,
    required this.name,
    required this.style,
    required this.bitrate,
    required this.folder,
    this.isDefault = false,
    this.quranComRecitationId,
  });

  String get subtitle => '$style · $bitrate';

  String get baseUrl => 'https://everyayah.com/data/$folder';

  /// True when Al-Fatiha ayahs 6/7 can be clipped from one shared MP3.
  bool get supportsFatihaClip => id == ReciterCatalog.alafasyId;
}

/// Curated everyayah.com Hafs Arabic qaris (best bitrate per style).
///
/// Only reciters with reliable audio + share-video sync are listed.
class ReciterCatalog {
  ReciterCatalog._();

  static const String alafasyId = 'alafasy_128';

  static const List<Reciter> all = [
    Reciter(
      id: alafasyId,
      name: 'Mishary Rashid Alafasy',
      style: 'Murattal',
      bitrate: '128 kbps',
      folder: 'Alafasy_128kbps',
      isDefault: true,
      quranComRecitationId: 7,
    ),
    Reciter(
      id: 'yasser_ad_dussary_128',
      name: 'Yasser Ad-Dussary',
      style: 'Murattal',
      bitrate: '128 kbps',
      folder: 'Yasser_Ad-Dussary_128kbps',
    ),
    Reciter(
      id: 'shuraym_128',
      name: 'Saood ash-Shuraym',
      style: 'Murattal',
      bitrate: '128 kbps',
      folder: 'Saood_ash-Shuraym_128kbps',
      quranComRecitationId: 10,
    ),
    Reciter(
      id: 'abdul_basit_murattal_192',
      name: 'Abdul Basit Abdul Samad',
      style: 'Murattal',
      bitrate: '192 kbps',
      folder: 'Abdul_Basit_Murattal_192kbps',
      quranComRecitationId: 2,
    ),
    Reciter(
      id: 'husary_mujawwad_128',
      name: 'Mahmoud Khalil Al-Husary',
      style: 'Mujawwad',
      bitrate: '128 kbps',
      folder: 'Husary_128kbps_Mujawwad',
    ),
    Reciter(
      id: 'minshawy_murattal_128',
      name: 'Mohamed Siddiq al-Minshawi',
      style: 'Murattal',
      bitrate: '128 kbps',
      folder: 'Minshawy_Murattal_128kbps',
      quranComRecitationId: 9,
    ),
    Reciter(
      id: 'minshawy_mujawwad_192',
      name: 'Mohamed Siddiq al-Minshawi',
      style: 'Mujawwad',
      bitrate: '192 kbps',
      folder: 'Minshawy_Mujawwad_192kbps',
      quranComRecitationId: 8,
    ),
    Reciter(
      id: 'shaatree_128',
      name: 'Abu Bakr Ash-Shaatree',
      style: 'Murattal',
      bitrate: '128 kbps',
      folder: 'Abu_Bakr_Ash-Shaatree_128kbps',
      quranComRecitationId: 4,
    ),
    Reciter(
      id: 'hani_rifai_192',
      name: 'Hani Rifai',
      style: 'Murattal',
      bitrate: '192 kbps',
      folder: 'Hani_Rifai_192kbps',
      quranComRecitationId: 5,
    ),
    Reciter(
      id: 'hudhaify_128',
      name: 'Ali Al-Hudhaify',
      style: 'Murattal',
      bitrate: '128 kbps',
      folder: 'Hudhaify_128kbps',
    ),
    Reciter(
      id: 'ayyoub_128',
      name: 'Muhammad Ayyoub',
      style: 'Murattal',
      bitrate: '128 kbps',
      folder: 'Muhammad_Ayyoub_128kbps',
    ),
    Reciter(
      id: 'tablaway_128',
      name: 'Mohammad al-Tablaway',
      style: 'Murattal',
      bitrate: '128 kbps',
      folder: 'Mohammad_al_Tablaway_128kbps',
      quranComRecitationId: 11,
    ),
    Reciter(
      id: 'abdulkareem_128',
      name: 'Muhammad AbdulKareem',
      style: 'Murattal',
      bitrate: '128 kbps',
      folder: 'Muhammad_AbdulKareem_128kbps',
    ),
    Reciter(
      id: 'qahtaanee_192',
      name: 'Khalid Abdullah al-Qahtanee',
      style: 'Murattal',
      bitrate: '192 kbps',
      folder: 'Khaalid_Abdullaah_al-Qahtaanee_192kbps',
    ),
    Reciter(
      id: 'sahl_yassin_128',
      name: 'Sahl Yassin',
      style: 'Murattal',
      bitrate: '128 kbps',
      folder: 'Sahl_Yassin_128kbps',
    ),
    Reciter(
      id: 'ajamy_128',
      name: 'Ahmed Ibn Ali Al-Ajamy',
      style: 'Murattal',
      bitrate: '128 kbps',
      folder: 'ahmed_ibn_ali_al_ajamy_128kbps',
    ),
    Reciter(
      id: 'aziz_alili_128',
      name: 'Aziz Alili',
      style: 'Murattal',
      bitrate: '128 kbps',
      folder: 'aziz_alili_128kbps',
    ),
    Reciter(
      id: 'alaqimy_128',
      name: 'Akram Al-Alaqimy',
      style: 'Murattal',
      bitrate: '128 kbps',
      folder: 'Akram_AlAlaqimy_128kbps',
    ),
    Reciter(
      id: 'fares_abbad_64',
      name: 'Fares Abbad',
      style: 'Murattal',
      bitrate: '64 kbps',
      folder: 'Fares_Abbad_64kbps',
    ),
    Reciter(
      id: 'ayman_sowaid_64',
      name: 'Ayman Sowaid',
      style: 'Murattal',
      bitrate: '64 kbps',
      folder: 'Ayman_Sowaid_64kbps',
    ),
  ];

  static Reciter get defaultReciter =>
      all.firstWhere((r) => r.isDefault, orElse: () => all.first);

  static Reciter byId(String? id) {
    if (id == null || id.isEmpty) return defaultReciter;
    for (final r in all) {
      if (r.id == id) return r;
    }
    return defaultReciter;
  }

  static List<Reciter> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return all;
    return [
      for (final r in all)
        if (r.name.toLowerCase().contains(q) ||
            r.style.toLowerCase().contains(q) ||
            r.bitrate.toLowerCase().contains(q))
          r,
    ];
  }
}
