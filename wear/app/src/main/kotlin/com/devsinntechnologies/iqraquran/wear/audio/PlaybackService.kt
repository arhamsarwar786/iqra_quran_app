package com.devsinntechnologies.iqraquran.wear.audio

import android.app.PendingIntent
import android.content.Intent
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import com.devsinntechnologies.iqraquran.wear.data.LastRead
import com.devsinntechnologies.iqraquran.wear.data.Quran
import com.devsinntechnologies.iqraquran.wear.data.Store
import com.devsinntechnologies.iqraquran.wear.sync.Sync
import com.devsinntechnologies.iqraquran.wear.ui.MainActivity

/** Plays the recitation with the screen off; the system shows the media controls. */
class PlaybackService : MediaSessionService() {
    private var session: MediaSession? = null

    override fun onCreate() {
        super.onCreate()
        val player = ExoPlayer.Builder(this)
            .setAudioAttributes(
                AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_SPEECH).build(),
                true,
            )
            .setHandleAudioBecomingNoisy(true)
            .setWakeMode(C.WAKE_MODE_NETWORK)
            .build()
        // Remember the verse being recited as the last read, and tell the phone.
        player.addListener(object : Player.Listener {
            override fun onMediaItemTransition(item: MediaItem?, reason: Int) {
                val (s, a) = Recitation.parse(item?.mediaId) ?: return
                if (a > 0) {
                    Store.setLastRead(LastRead(s, a, Quran.surah(s).roman))
                    Sync.publishLastRead()
                }
            }
        })
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java).putExtra(MainActivity.EXTRA_ROUTE, "player"),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        session = MediaSession.Builder(this, player).setSessionActivity(open).build()
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo) = session

    override fun onTaskRemoved(rootIntent: Intent?) {
        val p = session?.player
        if (p == null || !p.playWhenReady || p.mediaItemCount == 0) stopSelf()
    }

    override fun onDestroy() {
        session?.run {
            player.release()
            release()
        }
        session = null
        super.onDestroy()
    }
}

/**
 * Recitation files as the app plays them (lib/Services/recitation_playlist.dart):
 * everyayah.com, Mishary Alafasy; Bismillah before verse 1 of every surah but
 * At-Tawbah; Al-Fatiha's verses 6 and 7 share one Hafs recording.
 */
object Recitation {
    const val RECITER = "Mishary Rashid Alafasy"
    private const val BASE = "https://everyayah.com/data/Alafasy_128kbps"
    private const val FATIHA_SPLIT_MS = 3600L

    private fun url(surah: Int, hafs: Int) = "%s/%03d%03d.mp3".format(BASE, surah, hafs)
    private fun hafs(surah: Int, ayah: Int) = if (surah == 1) (if (ayah >= 6) 7 else ayah + 1) else ayah

    /** mediaId is "surah:ayah" (ayah 0 = Bismillah). */
    fun parse(id: String?): Pair<Int, Int>? {
        val p = id?.split(":") ?: return null
        if (p.size != 2) return null
        val s = p[0].toIntOrNull() ?: return null
        val a = p[1].toIntOrNull() ?: return null
        return s to a
    }

    /** The queue for a whole surah; start index for `fromAyah`. */
    fun queue(surah: Int, fromAyah: Int = 1): Pair<List<MediaItem>, Int> {
        val s = Quran.surah(surah)
        val items = ArrayList<MediaItem>()
        var start = 0
        for (a in 1..s.ayahs) {
            if (a == 1 && surah != 9) items += item(surah, 0, url(1, 1), s.roman, "Bismillah")
            if (a == fromAyah) start = if (a == 1 && surah != 9) items.size - 1 else items.size
            val clip = when {
                surah == 1 && a == 6 -> 0L to FATIHA_SPLIT_MS
                surah == 1 && a == 7 -> FATIHA_SPLIT_MS to C.TIME_END_OF_SOURCE
                else -> null
            }
            items += item(surah, a, url(surah, hafs(surah, a)), s.roman, "Ayah $a", clip)
        }
        return items to start
    }

    private fun item(surah: Int, ayah: Int, uri: String, surahName: String, label: String, clip: Pair<Long, Long>? = null): MediaItem {
        val b = MediaItem.Builder()
            .setMediaId("$surah:$ayah")
            .setUri(uri)
            .setMediaMetadata(
                MediaMetadata.Builder().setTitle("$surahName · $label").setArtist(RECITER).setAlbumTitle("IQRA QURAN").build(),
            )
        if (clip != null) {
            b.setClippingConfiguration(
                MediaItem.ClippingConfiguration.Builder().setStartPositionMs(clip.first).setEndPositionMs(clip.second).build(),
            )
        }
        return b.build()
    }
}
