package com.devsinntechnologies.iqraquran.wear.ui

import android.content.ComponentName
import android.content.Context
import android.media.AudioManager
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.MenuBook
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PhoneAndroid
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material.icons.rounded.SkipPrevious
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.rotary.onRotaryScrollEvent
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.intl.LocaleList
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.media3.common.Player
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import androidx.wear.compose.foundation.lazy.AutoCenteringParams
import androidx.wear.compose.foundation.lazy.ScalingLazyColumn
import androidx.wear.compose.foundation.lazy.rememberScalingLazyListState
import androidx.wear.compose.material.Button
import androidx.wear.compose.material.ButtonDefaults
import androidx.wear.compose.material.Chip
import androidx.wear.compose.material.ChipDefaults
import androidx.wear.compose.material.CompactChip
import androidx.wear.compose.material.Icon
import androidx.wear.compose.material.MaterialTheme
import androidx.wear.compose.material.PositionIndicator
import androidx.wear.compose.material.Scaffold
import androidx.wear.compose.material.Text
import androidx.wear.compose.material.TimeText
import androidx.wear.compose.material.Vignette
import androidx.wear.compose.material.VignettePosition
import kotlinx.coroutines.delay
import com.devsinntechnologies.iqraquran.wear.audio.PlaybackService
import com.devsinntechnologies.iqraquran.wear.audio.Recitation
import com.devsinntechnologies.iqraquran.wear.data.LastRead
import com.devsinntechnologies.iqraquran.wear.data.Quran
import com.devsinntechnologies.iqraquran.wear.data.Store
import com.devsinntechnologies.iqraquran.wear.data.Verse
import com.devsinntechnologies.iqraquran.wear.sync.Sync
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.launch

const val BISMILLAH = "بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِیْمِ"
private val urduStyle = TextStyle(textDirection = TextDirection.Rtl, localeList = LocaleList("ur"))

/** What the recitation player is doing, for the UI. */
class PlayerUi {
    var controller by mutableStateOf<MediaController?>(null)
    var mediaId by mutableStateOf<String?>(null)
    var playing by mutableStateOf(false)
    var title by mutableStateOf("")

    fun playing(surah: Int, ayah: Int) = playing && mediaId == "$surah:$ayah"

    fun play(surah: Int, fromAyah: Int) {
        val c = controller ?: return
        val (items, start) = Recitation.queue(surah, fromAyah)
        c.setMediaItems(items, start, 0)
        c.prepare()
        c.play()
    }
}

@Composable
fun rememberPlayer(): PlayerUi {
    val context = LocalContext.current
    val ui = remember { PlayerUi() }
    DisposableEffect(Unit) {
        var controller: MediaController? = null
        val listener = object : Player.Listener {
            override fun onEvents(player: Player, events: Player.Events) {
                ui.mediaId = player.currentMediaItem?.mediaId
                ui.playing = player.isPlaying || (player.playWhenReady && player.playbackState == Player.STATE_BUFFERING)
                ui.title = player.mediaMetadata.title?.toString() ?: ""
            }
        }
        val future = MediaController.Builder(context, SessionToken(context, ComponentName(context, PlaybackService::class.java))).buildAsync()
        future.addListener({
            runCatching { future.get() }.getOrNull()?.let { c ->
                controller = c
                c.addListener(listener)
                ui.controller = c
                listener.onEvents(c, Player.Events(androidx.media3.common.FlagSet.Builder().build()))
            }
        }, context.mainExecutor)
        onDispose {
            controller?.removeListener(listener)
            MediaController.releaseFuture(future)
            ui.controller = null
        }
    }
    return ui
}

@Composable
fun SurahList(open: (Int) -> Unit) {
    ListScreen {
        item {
            Text("The Holy Quran", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colors.primary, modifier = Modifier.padding(bottom = 2.dp))
        }
        Quran.surahs.forEach { s ->
            item {
                Chip(
                    onClick = { open(s.id) },
                    modifier = Modifier.fillMaxWidth(),
                    colors = ChipDefaults.secondaryChipColors(),
                    icon = {
                        Box(Modifier.size(26.dp).background(MaterialTheme.colors.primary.copy(alpha = 0.18f), CircleShape), contentAlignment = Alignment.Center) {
                            Text("${s.id}", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colors.primary)
                        }
                    },
                    label = { Text(s.roman, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                    secondaryLabel = { Text("${s.ayahs} ayahs · ${s.place}", maxLines = 1) },
                )
            }
        }
    }
}

@OptIn(FlowPreview::class)
@Composable
fun SurahReader(surah: Int, startAyah: Int, openPlayer: () -> Unit) {
    val s = remember(surah) { Quran.surah(surah) }
    val verses = remember(surah) { Quran.verses(surah) }
    val settings by Store.settings.collectAsStateWithLifecycle()
    val player = rememberPlayer()
    // Items: 0 = header, then one per verse.
    val firstIndex = if (startAyah > 0) startAyah else 0
    val state = rememberScalingLazyListState(initialCenterItemIndex = firstIndex.coerceAtMost(verses.size))

    // Follow the recitation when it's this surah.
    LaunchedEffect(player.mediaId) {
        val (ps, pa) = Recitation.parse(player.mediaId) ?: return@LaunchedEffect
        if (ps == surah && pa > 0 && player.playing) state.animateScrollToItem(pa)
    }
    // Remember where the reader is, and tell the phone.
    LaunchedEffect(surah) {
        snapshotFlow { state.centerItemIndex }.debounce(1500).collect { i ->
            if (i in 1..verses.size) {
                Store.setLastRead(LastRead(surah, verses[i - 1].n, s.roman))
                Sync.publishLastRead()
            }
        }
    }

    Scaffold(
        timeText = { TimeText() },
        vignette = { Vignette(vignettePosition = VignettePosition.TopAndBottom) },
        positionIndicator = { PositionIndicator(scalingLazyListState = state) },
    ) {
        ScalingLazyColumn(
            state = state,
            modifier = Modifier.fillMaxSize(),
            autoCentering = AutoCenteringParams(itemIndex = 0),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            item {
                Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.fillMaxWidth().padding(top = 18.dp)) {
                    Text(s.ar, fontFamily = QuranFont, fontSize = 24.sp, color = Color.White)
                    Text("${s.roman} · ${s.ayahs} ayahs", fontSize = 11.sp, color = Color(0xFFB8C7CD))
                    if (surah != 9) Text(BISMILLAH, fontFamily = QuranFont, fontSize = 15.sp, color = MaterialTheme.colors.primary, modifier = Modifier.padding(top = 4.dp))
                    Spacer(Modifier.height(4.dp))
                    CompactChip(
                        onClick = {
                            if (player.mediaId?.startsWith("$surah:") == true) {
                                player.controller?.let { if (it.isPlaying) it.pause() else it.play() }
                            } else player.play(surah, 1)
                            openPlayer()
                        },
                        colors = ChipDefaults.primaryChipColors(),
                        icon = { Icon(Icons.Rounded.PlayArrow, contentDescription = null, modifier = Modifier.size(16.dp)) },
                        label = { Text("Listen") },
                    )
                }
            }
            verses.forEach { v ->
                item { VerseCard(v, settings.value.showTranslation, settings.value.translation, player.playing(surah, v.n)) { player.play(surah, v.n) } }
            }
        }
    }
}

@Composable
fun VerseCard(v: Verse, showTranslation: Boolean, translation: String, active: Boolean, onTap: () -> Unit) {
    val primary = MaterialTheme.colors.primary
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 6.dp)
            .background(if (active) primary.copy(alpha = 0.16f) else Color(0xFF1B2328), RoundedCornerShape(18.dp))
            .border(1.dp, if (active) primary else Color.Transparent, RoundedCornerShape(18.dp))
            .padding(horizontal = 12.dp, vertical = 8.dp),
        horizontalAlignment = Alignment.End,
    ) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            Button(onClick = onTap, modifier = Modifier.size(ButtonDefaults.ExtraSmallButtonSize), colors = ButtonDefaults.secondaryButtonColors()) {
                Icon(Icons.Rounded.PlayArrow, contentDescription = "Play ayah ${v.n}", modifier = Modifier.size(14.dp))
            }
            Text("${v.surah}:${v.n}", fontSize = 10.sp, color = if (active) primary else Color(0xFF7F9097))
        }
        Text(
            v.text, fontFamily = QuranFont, fontSize = 20.sp, lineHeight = 34.sp, color = if (active) Color.White else Color(0xFFE7EEF1),
            textAlign = TextAlign.Center, style = TextStyle(textDirection = TextDirection.Rtl), modifier = Modifier.fillMaxWidth(),
        )
        if (showTranslation) {
            Text(
                v.translation(translation), fontSize = 13.sp, lineHeight = 22.sp, color = Color(0xFFB8C7CD),
                textAlign = TextAlign.Center, style = urduStyle, modifier = Modifier.fillMaxWidth().padding(top = 2.dp),
            )
        }
    }
}

@Composable
fun PlayerScreen(openSurah: (Int, Int) -> Unit) {
    val context = LocalContext.current
    val player = rememberPlayer()
    val scope = rememberCoroutineScope()
    val focus = remember { FocusRequester() }
    val audio = remember { context.getSystemService(Context.AUDIO_SERVICE) as AudioManager }
    var rotary by remember { mutableStateOf(0f) }
    val parsed = Recitation.parse(player.mediaId)
    val lastRead by Store.lastRead.collectAsStateWithLifecycle()
    LaunchedEffect(Unit) {
        delay(150)
        runCatching { focus.requestFocus() }
    }

    Box(
        Modifier
            .fillMaxSize()
            // Turn the bezel or crown for volume.
            .onRotaryScrollEvent {
                val px = it.verticalScrollPixels
                rotary += px
                if (kotlin.math.abs(px) >= 30f || kotlin.math.abs(rotary) >= 60f) {
                    audio.adjustStreamVolume(AudioManager.STREAM_MUSIC, if (rotary > 0) AudioManager.ADJUST_RAISE else AudioManager.ADJUST_LOWER, AudioManager.FLAG_SHOW_UI)
                    rotary = 0f
                }
                true
            }
            .focusRequester(focus)
            .focusable(),
        contentAlignment = Alignment.Center,
    ) {
        TimeText()
        Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.padding(horizontal = 18.dp)) {
            if (parsed == null) {
                Text("Nothing playing", fontSize = 14.sp, color = Color.White)
                Spacer(Modifier.height(8.dp))
                lastRead.value?.let { l ->
                    Chip(
                        onClick = { player.play(l.surah, l.ayah) },
                        colors = ChipDefaults.primaryChipColors(),
                        label = { Text("Play ${l.name.ifBlank { "Surah ${l.surah}" }}", maxLines = 1) },
                        secondaryLabel = { Text("From ayah ${l.ayah}") },
                        icon = { Icon(Icons.Rounded.PlayArrow, null) },
                    )
                }
            } else {
                val (s, a) = parsed
                Text(Quran.surah(s).ar, fontFamily = QuranFont, fontSize = 22.sp, color = Color.White)
                Text(if (a == 0) "Bismillah" else "${Quran.surah(s).roman} · Ayah $a", fontSize = 12.sp, color = Color(0xFFB8C7CD), maxLines = 1)
                Text(Recitation.RECITER, fontSize = 10.sp, color = Color(0xFF7F9097), maxLines = 1)
                Spacer(Modifier.height(8.dp))
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(onClick = { player.controller?.seekToPreviousMediaItem() }, colors = ButtonDefaults.secondaryButtonColors(), modifier = Modifier.size(ButtonDefaults.SmallButtonSize)) {
                        Icon(Icons.Rounded.SkipPrevious, "Previous ayah")
                    }
                    Button(
                        onClick = { player.controller?.let { if (it.isPlaying) it.pause() else it.play() } },
                        modifier = Modifier.size(ButtonDefaults.LargeButtonSize),
                    ) { Icon(if (player.playing) Icons.Rounded.Pause else Icons.Rounded.PlayArrow, if (player.playing) "Pause" else "Play", modifier = Modifier.size(30.dp)) }
                    Button(onClick = { player.controller?.seekToNextMediaItem() }, colors = ButtonDefaults.secondaryButtonColors(), modifier = Modifier.size(ButtonDefaults.SmallButtonSize)) {
                        Icon(Icons.Rounded.SkipNext, "Next ayah")
                    }
                }
                Spacer(Modifier.height(6.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    CompactChip(
                        onClick = { openSurah(s, a.coerceAtLeast(1)) },
                        colors = ChipDefaults.secondaryChipColors(),
                        icon = { Icon(Icons.AutoMirrored.Rounded.MenuBook, "Read along", modifier = Modifier.size(16.dp)) },
                        label = { Text("Read") },
                    )
                    CompactChip(
                        onClick = { scope.launch { Sync.openOnPhone(s, a.coerceAtLeast(1)) } },
                        colors = ChipDefaults.secondaryChipColors(),
                        icon = { Icon(Icons.Rounded.PhoneAndroid, "Open on phone", modifier = Modifier.size(16.dp)) },
                        label = { Text("Phone") },
                    )
                }
            }
        }
    }
}
