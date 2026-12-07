import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import 'recitation_downloads.dart';
import 'recitation_playlist.dart';

/// When one word of a verse is recited.
class WordTiming {
  /// Index into [VerseRecitation.words].
  final int word;
  final int startMs;
  final int endMs;

  const WordTiming(this.word, this.startMs, this.endMs);
}

/// A verse's words with word-by-word timings and the selected qari's audio.
///
/// Word timings prefer Quran.com segments for the selected qari (when that
/// reciter has a mapped `quranComRecitationId`). Otherwise Alafasy segments
/// are stretched to the selected recording length as a fallback.
class VerseRecitation {
  final List<String> words;
  final List<WordTiming> timings;
  final File audio;
  final int durationMs;

  /// When this verse is only part of [audio] (Al-Fatiha 6/7), the window to
  /// keep. Times in [timings] are relative to this window (start at 0).
  final int audioStartMs;
  final int? audioEndMs;

  const VerseRecitation({
    required this.words,
    required this.timings,
    required this.audio,
    required this.durationMs,
    this.audioStartMs = 0,
    this.audioEndMs,
  });

  static const String _api = 'https://api.quran.com/api/v4';

  // Quran.com's recitation id for Mishary Rashid Alafasy (murattal).
  static const int _alafasy = 7;

  // Quran.com's Indo-Pak text uses its own font's private-use glyphs for some
  // pause marks; no other font has them.
  static final RegExp _unsupported = RegExp('[-‎‏]');

  /// Loads the verse numbered [appAyah] in the app's data for [surahId].
  static Future<VerseRecitation> load(int surahId, int appAyah) async {
    final key = '$surahId:${RecitationPlaylist.hafsAyahFor(surahId, appAyah)}';

    final hafsAyah = RecitationPlaylist.hafsAyahFor(surahId, appAyah);
    final downloads = RecitationDownloads.instance;
    final reciter = RecitationPlaylist.currentReciter;
    final timingId = reciter.quranComRecitationId ?? _alafasy;
    final nativeTimings = reciter.quranComRecitationId != null;

    // Words may come from a downloaded surah. Segments are only reused when
    // they belong to this qari (downloads store Alafasy); otherwise fetch the
    // selected qari's Quran.com timings so highlights match that voice.
    List rawWords;
    List rawSegments;
    final saved = (await downloads.savedWords(surahId))?[key];
    final savedSegments = saved?['segments'] as List? ?? const [];
    final canReuseSavedSegments =
        saved != null &&
        savedSegments.isNotEmpty &&
        (!nativeTimings || timingId == _alafasy);

    if (saved != null && canReuseSavedSegments) {
      rawWords = saved['words'] as List;
      rawSegments = savedSegments;
    } else if (saved != null) {
      rawWords = saved['words'] as List;
      rawSegments = await _segmentsFor(timingId, key);
    } else {
      final responses = await Future.wait([
        _getJson(
          '$_api/verses/by_key/$key?words=true&word_fields=text_indopak',
        ),
        _getJson(
          '$_api/recitations/$timingId/by_ayah/$key?fields=segments',
        ),
      ]);
      rawWords = [
        for (final w in (responses[0]['verse']['words'] as List))
          if (w['char_type_name'] == 'word') [w['position'], w['text_indopak']],
      ];
      rawSegments =
          ((responses[1]['audio_files'] as List).first['segments'] as List?) ??
          const [];
      // Native timing request returned nothing — try Alafasy as last resort.
      if (rawSegments.isEmpty && timingId != _alafasy) {
        rawSegments = await _segmentsFor(_alafasy, key);
      }
    }

    // Positions are 1-based and also count the verse-end marker, which is
    // not a recited word.
    final positionToWord = <int, int>{};
    final words = <String>[];
    for (final w in rawWords) {
      final text = (w[1] as String? ?? '').replaceAll(_unsupported, '').trim();
      if (text.isEmpty) continue;
      positionToWord[(w[0] as num).toInt()] = words.length;
      words.add(text);
    }

    // Each segment is [index, word position, start ms, end ms].
    final timings = <WordTiming>[];
    for (final s in rawSegments) {
      final segment = (s as List).cast<num>();
      if (segment.length < 4) continue;
      final word = positionToWord[segment[1].toInt()];
      if (word == null) continue;
      timings.add(WordTiming(word, segment[2].toInt(), segment[3].toInt()));
    }
    timings.sort((a, b) => a.startMs.compareTo(b.startMs));

    // Selected qari's everyayah file (offline if downloaded).
    final recordingUrl = RecitationPlaylist.fileUrl(surahId, hafsAyah);
    final folder = RecitationPlaylist.folder;
    final audio =
        downloads.savedFile(recordingUrl) ??
        await _download(
          recordingUrl,
          // Include qari folder so switching reciter never reuses a stale MP3.
          'recitation_${folder}_${key.replaceAll(':', '_')}.mp3',
        );

    // Al-Fatiha 6 and 7 share one Hafs recording; keep only this half so
    // share-video highlights match the selected verse (Alafasy clip only).
    final clip = RecitationPlaylist.clipFor(surahId, appAyah);
    var clipped = _clipToWindow(words, timings, clip[0], clip[1]);

    // Fit timings onto the everyayah file length (native segments are usually
    // within ~2s; Alafasy fallback needs a full stretch for other qaris).
    final windowStart = clip[0] ?? 0;
    final windowEnd = clip[1];
    final fileMs = await _fileDurationMs(audio);
    final playableMs = windowEnd != null
        ? (windowEnd - windowStart).clamp(1, fileMs > 0 ? fileMs : windowEnd)
        : (fileMs > windowStart ? fileMs - windowStart : fileMs);
    if (playableMs > 0 && clipped.timings.isNotEmpty) {
      clipped = _scaleToDuration(clipped, playableMs);
    }

    if (clipped.words.isEmpty) {
      throw const HttpException('No words found for this verse');
    }
    return VerseRecitation(
      words: clipped.words,
      timings: clipped.timings,
      audio: audio,
      durationMs: clipped.durationMs,
      audioStartMs: windowStart,
      audioEndMs: windowEnd,
    );
  }

  static Future<List> _segmentsFor(int recitationId, String verseKey) async {
    final json = await _getJson(
      '$_api/recitations/$recitationId/by_ayah/$verseKey?fields=segments',
    );
    return ((json['audio_files'] as List).first['segments'] as List?) ??
        const [];
  }

  /// Scales word windows so the last word ends at [targetMs].
  static _ClippedRecitation _scaleToDuration(
    _ClippedRecitation clipped,
    int targetMs,
  ) {
    final source = clipped.durationMs <= 0
        ? (clipped.timings.isEmpty ? 0 : clipped.timings.last.endMs)
        : clipped.durationMs;
    if (source <= 0 || targetMs <= 0) return clipped;
    final scale = targetMs / source;
    if ((scale - 1).abs() < 0.02) {
      return _ClippedRecitation(clipped.words, clipped.timings, targetMs);
    }
    return _ClippedRecitation(
      clipped.words,
      [
        for (final t in clipped.timings)
          WordTiming(
            t.word,
            (t.startMs * scale).round(),
            (t.endMs * scale).round(),
          ),
      ],
      targetMs,
    );
  }

  static Future<int> _fileDurationMs(File file) async {
    final player = AudioPlayer();
    try {
      final duration = await player.setFilePath(file.path);
      return duration?.inMilliseconds ?? 0;
    } catch (_) {
      return 0;
    } finally {
      await player.dispose();
    }
  }

  /// Keeps only the words recited inside [[startMs], [endMs]), and shifts
  /// their times so the clip starts at 0.
  static _ClippedRecitation _clipToWindow(
    List<String> words,
    List<WordTiming> timings,
    int? startMs,
    int? endMs,
  ) {
    if (startMs == null && endMs == null) {
      return _ClippedRecitation(
        words,
        timings,
        timings.isEmpty ? 0 : timings.last.endMs,
      );
    }
    final from = startMs ?? 0;
    final to = endMs;
    final kept = <WordTiming>[];
    final usedWords = <int>{};
    for (final t in timings) {
      final mid = (t.startMs + t.endMs) / 2;
      if (mid < from) continue;
      if (to != null && mid >= to) continue;
      kept.add(WordTiming(t.word, t.startMs - from, t.endMs - from));
      usedWords.add(t.word);
    }
    if (kept.isEmpty) {
      return _ClippedRecitation(
        words,
        const [],
        (to ?? from) - from,
      );
    }
    // Compact word indices onto the words that appear in this half.
    final order = usedWords.toList()..sort();
    final remap = {for (var i = 0; i < order.length; i++) order[i]: i};
    return _ClippedRecitation(
      [for (final i in order) words[i]],
      [
        for (final t in kept)
          WordTiming(remap[t.word]!, t.startMs, t.endMs),
      ],
      kept.last.endMs,
    );
  }

  /// [timings] moved onto [otherWords], the same verse as the app writes it,
  /// so a video can show exactly the text the app shows.
  ///
  /// The app's text has pause marks and the verse number as separate
  /// tokens, which are never recited, and splits a few words differently
  /// from Quran.com. When the recited words line up one to one they are
  /// paired in order; otherwise each word is matched by where its letters
  /// fall in the verse.
  List<WordTiming> timingsFor(List<String> otherWords) {
    final recited = [
      for (var i = 0; i < otherWords.length; i++)
        if (_letters(otherWords[i]).isNotEmpty) i,
    ];
    if (recited.isEmpty || timings.isEmpty) return const [];
    if (recited.length == words.length) {
      return [
        for (final t in timings)
          WordTiming(recited[t.word], t.startMs, t.endMs),
      ];
    }

    List<int> starts(List<int> lengths) {
      final result = <int>[0];
      for (final length in lengths) {
        result.add(result.last + length);
      }
      return result;
    }

    // Letter counts, at least 1 so no word has zero width.
    final ownLengths = [
      for (final w in words) _letters(w).length.clamp(1, 999),
    ];
    final otherLengths = [
      for (final i in recited) _letters(otherWords[i]).length.clamp(1, 999),
    ];
    final ownStarts = starts(ownLengths);
    final otherStarts = starts(otherLengths);
    // Positions in the other text, scaled to this text's letter count.
    final scale = ownStarts.last / otherStarts.last;
    final timingOf = {for (final t in timings) t.word: t};

    final result = <WordTiming>[];
    for (var k = 0; k < recited.length; k++) {
      final from = otherStarts[k] * scale;
      final to = otherStarts[k + 1] * scale;
      final middle = (from + to) / 2;
      var own = 0;
      while (own < words.length - 1 && ownStarts[own + 1] <= middle) {
        own++;
      }
      final timing = timingOf[own];
      if (timing == null) continue;
      // Share the word's time between the words it was split into.
      double share(double at) =>
          ((at - ownStarts[own]) / ownLengths[own]).clamp(0.0, 1.0);
      final span = timing.endMs - timing.startMs;
      result.add(
        WordTiming(
          recited[k],
          timing.startMs + (span * share(from)).round(),
          timing.startMs + (span * share(to)).round(),
        ),
      );
    }
    result.sort((a, b) => a.startMs.compareTo(b.startMs));
    return result;
  }

  // The base letters of [word], with the different ways Indo-Pak and other
  // scripts write the same letter folded together, and every vowel, pause
  // mark, digit and bracket dropped.
  static String _letters(String word) {
    const folded = {
      0x0622: 0x0627, 0x0623: 0x0627, 0x0625: 0x0627, 0x0671: 0x0627, // alif
      0x0649: 0x064A, 0x06CC: 0x064A, 0x06D2: 0x064A, 0x0626: 0x064A, // ya
      0x06A9: 0x0643, // kaf
      0x0629: 0x0647, 0x06C1: 0x0647, 0x06BE: 0x0647, 0x06C3: 0x0647, // ha
      0x0624: 0x0648, // waw
    };
    final buffer = StringBuffer();
    for (final rune in word.runes) {
      final c = folded[rune] ?? rune;
      final isLetter =
          (c >= 0x0621 && c <= 0x063A) ||
          (c >= 0x0641 && c <= 0x064A) ||
          (c >= 0x0671 && c <= 0x06D3) ||
          (c >= 0x06FA && c <= 0x06FC);
      if (isLetter) buffer.writeCharCode(c);
    }
    return buffer.toString();
  }

  static Future<Map<String, dynamic>> _getJson(String url) async {
    final response = await http
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw HttpException(
        'Request failed (${response.statusCode})',
        uri: Uri.parse(url),
      );
    }
    return json.decode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  static Future<File> _download(String url, String name) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$name');
    if (await file.exists() && await file.length() > 0) return file;
    final response = await http
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 60));
    if (response.statusCode != 200) {
      throw HttpException(
        'Audio download failed (${response.statusCode})',
        uri: Uri.parse(url),
      );
    }
    await file.writeAsBytes(response.bodyBytes, flush: true);
    return file;
  }
}

class _ClippedRecitation {
  final List<String> words;
  final List<WordTiming> timings;
  final int durationMs;

  const _ClippedRecitation(this.words, this.timings, this.durationMs);
}
