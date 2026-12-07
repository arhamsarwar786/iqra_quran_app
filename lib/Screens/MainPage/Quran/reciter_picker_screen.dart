import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';

import '../../../Provider/audio_provider.dart';
import '../../../Provider/reciter_provider.dart';
import '../../../Provider/theme_provider.dart';
import '../../../Services/reciter_catalog.dart';
import '../../../widgets.dart';

/// Searchable list of qaris; selecting one becomes the default for listen
/// and offline download.
class ReciterPickerScreen extends StatefulWidget {
  const ReciterPickerScreen({super.key});

  @override
  State<ReciterPickerScreen> createState() => _ReciterPickerScreenState();
}

class _ReciterPickerScreenState extends State<ReciterPickerScreen> {
  final TextEditingController _search = TextEditingController();
  final AudioPlayer _preview = AudioPlayer();
  String? _previewingId;
  List<Reciter> _filtered = ReciterCatalog.all;

  @override
  void initState() {
    super.initState();
    _search.addListener(_onSearch);
  }

  void _onSearch() {
    setState(() => _filtered = ReciterCatalog.search(_search.text));
  }

  @override
  void dispose() {
    _search.dispose();
    _preview.dispose();
    super.dispose();
  }

  Future<void> _select(Reciter reciter) async {
    HapticFeedback.selectionClick();
    final audio = context.read<AudioProvider>();
    await context.read<ReciterProvider>().select(reciter, audio: audio);
    if (!mounted) return;
    snackBar(context, 'Reciter set to ${reciter.name}');
    Navigator.pop(context);
  }

  Future<void> _previewReciter(Reciter reciter) async {
    try {
      if (_previewingId == reciter.id && _preview.playing) {
        await _preview.stop();
        if (mounted) setState(() => _previewingId = null);
        return;
      }
      setState(() => _previewingId = reciter.id);
      await _preview.setUrl('${reciter.baseUrl}/001001.mp3');
      await _preview.play();
      await _preview.playerStateStream.firstWhere(
        (s) => s.processingState == ProcessingState.completed,
      );
      if (mounted && _previewingId == reciter.id) {
        setState(() => _previewingId = null);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _previewingId = null);
        snackBar(context, 'Preview unavailable. Try again online.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final color = theme.selectedTheme;
    final selectedId = context.watch<ReciterProvider>().reciter.id;

    return Scaffold(
      backgroundColor: theme.selectedSecondary,
      appBar: AppBar(
        title: const Text('Choose Qari'),
        backgroundColor: color,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search qari, style…',
                prefixIcon: Icon(Icons.search_rounded, color: color),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () => _search.clear(),
                      ),
                filled: true,
                fillColor: Colors.white,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: color.withOpacity(0.25)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: color.withOpacity(0.25)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: color, width: 1.5),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${_filtered.length} qaris · downloads are saved per qari',
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
            ),
          ),
          Expanded(
            child: _filtered.isEmpty
                ? Center(
                    child: Text('No qari matches your search',
                        style: TextStyle(color: Colors.grey[600])),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: _filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final reciter = _filtered[index];
                      final selected = reciter.id == selectedId;
                      final previewing = _previewingId == reciter.id;
                      return Material(
                        color: Colors.white,
                        elevation: selected ? 2 : 0,
                        shadowColor: color.withOpacity(0.3),
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => _select(reciter),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: selected
                                    ? color
                                    : color.withOpacity(0.12),
                                width: selected ? 1.6 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 22,
                                  backgroundColor: color.withOpacity(0.12),
                                  child: Icon(
                                    Icons.record_voice_over_rounded,
                                    color: color,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        reciter.name,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 15,
                                          color: selected
                                              ? color
                                              : Colors.black87,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        reciter.subtitle +
                                            (reciter.isDefault
                                                ? ' · Default'
                                                : ''),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey[600],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Preview',
                                  onPressed: () => _previewReciter(reciter),
                                  icon: Icon(
                                    previewing
                                        ? Icons.stop_circle_outlined
                                        : Icons.play_circle_outline_rounded,
                                    color: color,
                                  ),
                                ),
                                if (selected)
                                  Icon(Icons.check_circle_rounded,
                                      color: color)
                                else
                                  const SizedBox(width: 24),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
