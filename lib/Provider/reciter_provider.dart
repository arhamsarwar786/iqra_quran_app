import 'package:flutter/foundation.dart';

import '../Helper/preference/saved_preferences.dart';
import '../Services/recitation_downloads.dart';
import '../Services/recitation_playlist.dart';
import '../Services/reciter_catalog.dart';
import 'audio_provider.dart';

/// Holds the learner's chosen qari and keeps playlist + downloads in sync.
class ReciterProvider extends ChangeNotifier {
  Reciter _reciter = ReciterCatalog.defaultReciter;
  bool _loaded = false;

  Reciter get reciter => _reciter;
  bool get isLoaded => _loaded;
  String get reciterName => _reciter.name;
  String get folder => _reciter.folder;

  ReciterProvider() {
    _load();
  }

  Future<void> _load() async {
    final id = await SavedPrefernces.getSelectedReciterId();
    _reciter = ReciterCatalog.byId(id);
    RecitationPlaylist.setReciter(_reciter);
    await RecitationDownloads.instance.setReciter(_reciter);
    _loaded = true;
    notifyListeners();
  }

  /// Switches qari, stops playback, and reloads that qari's offline files.
  Future<void> select(Reciter reciter, {AudioProvider? audio}) async {
    if (reciter.id == _reciter.id) return;
    if (audio != null && audio.isPlaying) {
      await audio.stopPlayback();
    }
    _reciter = reciter;
    RecitationPlaylist.setReciter(reciter);
    await SavedPrefernces.setSelectedReciterId(reciter.id);
    await RecitationDownloads.instance.setReciter(reciter);
    notifyListeners();
  }
}
