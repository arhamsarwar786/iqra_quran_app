package com.devsinntechnologies.iqraquran.wear.ui

import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.detectTapGestures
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
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.automirrored.rounded.FormatListBulleted
import androidx.compose.material.icons.rounded.RestartAlt
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.rotary.onRotaryScrollEvent
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.wear.compose.material.Button
import androidx.wear.compose.material.ButtonDefaults
import androidx.wear.compose.material.Chip
import androidx.wear.compose.material.ChipDefaults
import androidx.wear.compose.material.CircularProgressIndicator
import androidx.wear.compose.material.Icon
import androidx.wear.compose.material.ListHeader
import androidx.wear.compose.material.MaterialTheme
import androidx.wear.compose.material.Text
import androidx.wear.compose.material.TimeText
import androidx.wear.compose.material.dialog.Alert
import androidx.wear.compose.material.dialog.Dialog
import kotlinx.coroutines.delay
import kotlin.math.abs
import com.devsinntechnologies.iqraquran.wear.data.Quran
import com.devsinntechnologies.iqraquran.wear.data.Store
import com.devsinntechnologies.iqraquran.wear.data.TasbeehState
import com.devsinntechnologies.iqraquran.wear.sync.Sync
import com.devsinntechnologies.iqraquran.wear.tiles.Refresh
import java.time.LocalDate

private const val ROTARY_DETENT_PX = 30f
private const val ROTARY_STEP_PX = 60f
private val TARGETS = listOf(33, 99, 100, 0)

private fun vibrator(context: Context): Vibrator =
    if (Build.VERSION.SDK_INT >= 31) (context.getSystemService(VibratorManager::class.java)).defaultVibrator
    else @Suppress("DEPRECATION") context.getSystemService(Vibrator::class.java)

object Tasbeeh {
    fun add(context: Context, delta: Int) {
        val t = Store.tasbeeh.value.value
        val count = (t.count + delta).coerceAtLeast(0)
        if (count == t.count) return
        Store.changeTasbeeh(t.copy(count = count))
        val v = vibrator(context)
        val roundDone = delta > 0 && t.target > 0 && count % t.target == 0
        v.vibrate(
            if (roundDone) VibrationEffect.createWaveform(longArrayOf(0, 120, 80, 120, 80, 260), -1)
            else VibrationEffect.createPredefined(VibrationEffect.EFFECT_TICK),
        )
        Sync.publishTasbeeh()
        Refresh.all(context)
    }

    fun reset(context: Context) {
        val t = Store.tasbeeh.value.value
        Store.changeTasbeeh(t.copy(count = 0, resetAt = System.currentTimeMillis()))
        Sync.publishTasbeeh()
        Refresh.all(context)
    }
}

@Composable
fun TasbeehScreen(openPicker: () -> Unit) {
    val context = LocalContext.current
    val state by Store.tasbeeh.collectAsStateWithLifecycle()
    val t = state.value
    val focus = remember { FocusRequester() }
    var rotary by remember { mutableFloatStateOf(0f) }
    var confirmReset by remember { mutableStateOf(false) }
    val round = if (t.target > 0) t.count / t.target else 0
    val inRound = if (t.target > 0) t.count % t.target else t.count
    val progress = if (t.target > 0) inRound / t.target.toFloat() else 0f

    // The bezel needs this screen focused; ask once navigation has settled.
    LaunchedEffect(Unit) {
        delay(150)
        runCatching { focus.requestFocus() }
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .onRotaryScrollEvent {
                // One bezel click (a single large event, e.g. Galaxy Watch) counts once; small
                // continuous crown deltas add up to one count. Turning back undoes.
                val px = it.verticalScrollPixels
                if (abs(px) >= ROTARY_DETENT_PX) {
                    Tasbeeh.add(context, if (px > 0) 1 else -1); rotary = 0f
                } else {
                    rotary += px
                    if (abs(rotary) >= ROTARY_STEP_PX) { Tasbeeh.add(context, if (rotary > 0) 1 else -1); rotary = 0f }
                }
                true
            }
            .focusRequester(focus)
            .focusable()
            .pointerInput(Unit) {
                detectTapGestures(
                    onTap = { runCatching { focus.requestFocus() }; Tasbeeh.add(context, 1) },
                    onLongPress = { openPicker() },
                )
            }
            .semantics { contentDescription = "Tasbeeh counter, ${t.count}. Tap to count." },
        contentAlignment = Alignment.Center,
    ) {
        CircularProgressIndicator(
            progress = if (t.target > 0) progress else 1f,
            modifier = Modifier.fillMaxSize().padding(4.dp),
            startAngle = 300f,
            endAngle = 240f,
            indicatorColor = MaterialTheme.colors.primary,
            trackColor = Color(0x33FFFFFF),
            strokeWidth = 6.dp,
        )
        TimeText()
        Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.padding(horizontal = 26.dp)) {
            Spacer(Modifier.height(14.dp))
            Text(
                t.arabic, fontFamily = QuranFont, fontSize = 18.sp, lineHeight = 30.sp, maxLines = 2,
                overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center, color = Color.White,
            )
            Text(t.count.toString(), fontSize = 46.sp, fontWeight = FontWeight.Bold, color = Color.White)
            Text(
                when {
                    t.target == 0 -> t.transliteration.ifBlank { "Tap or turn to count" }
                    round > 0 -> "Round ${round + 1} · $inRound / ${t.target}"
                    else -> "$inRound / ${t.target}"
                },
                fontSize = 11.sp, color = Color(0xFFB8C7CD), maxLines = 1, overflow = TextOverflow.Ellipsis,
            )
            Spacer(Modifier.height(6.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(onClick = { confirmReset = true }, modifier = Modifier.size(ButtonDefaults.ExtraSmallButtonSize), colors = ButtonDefaults.secondaryButtonColors()) {
                    Icon(Icons.Rounded.RestartAlt, contentDescription = "Reset", modifier = Modifier.size(16.dp))
                }
                Button(onClick = openPicker, modifier = Modifier.size(ButtonDefaults.ExtraSmallButtonSize), colors = ButtonDefaults.secondaryButtonColors()) {
                    Icon(Icons.AutoMirrored.Rounded.FormatListBulleted, contentDescription = "Choose dhikr", modifier = Modifier.size(16.dp))
                }
            }
        }
    }

    Dialog(showDialog = confirmReset, onDismissRequest = { confirmReset = false }) {
        Alert(
            title = { Text("Reset to 0?", textAlign = TextAlign.Center) },
            negativeButton = {
                Button(onClick = { confirmReset = false }, colors = ButtonDefaults.secondaryButtonColors()) { Icon(Icons.Rounded.Close, "Cancel") }
            },
            positiveButton = {
                Button(onClick = { Tasbeeh.reset(context); confirmReset = false }) { Icon(Icons.Rounded.Check, "Reset") }
            },
        )
    }
}

@Composable
fun TasbeehPicker(done: () -> Unit) {
    val context = LocalContext.current
    val state by Store.tasbeeh.collectAsStateWithLifecycle()
    val current = state.value
    ListScreen {
        item { ListHeader { Text("Target") } }
        item {
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                TARGETS.forEach { n ->
                    val on = current.target == n
                    Chip(
                        onClick = { Store.setTasbeeh(current.copy(target = n), Store.tasbeeh.value.updatedAt); Refresh.all(context) },
                        label = { Text(if (n == 0) "∞" else "$n", fontSize = 12.sp, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth()) },
                        colors = if (on) ChipDefaults.primaryChipColors() else ChipDefaults.secondaryChipColors(),
                        modifier = Modifier.weight(1f),
                        contentPadding = androidx.compose.foundation.layout.PaddingValues(0.dp),
                    )
                }
            }
        }
        item { ListHeader { Text("Dhikr") } }
        Quran.dhikrs.forEach { d ->
            item {
                val on = if (current.no.isNotBlank()) current.no == d.no else current.arabic == d.arabic
                Chip(
                    onClick = {
                        if (!on) {
                            // Switching starts the new dhikr at 0, like the app's list.
                            Store.changeTasbeeh(TasbeehState(d.no, d.arabic, d.transliteration, d.urdu, 0, LocalDate.now().toString(), 0, current.target))
                            Sync.publishTasbeeh()
                            Refresh.all(context)
                        }
                        done()
                    },
                    modifier = Modifier.fillMaxWidth(),
                    colors = if (on) ChipDefaults.primaryChipColors() else ChipDefaults.secondaryChipColors(),
                    label = { Text(d.arabic, fontFamily = QuranFont, fontSize = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.End, modifier = Modifier.fillMaxWidth()) },
                    secondaryLabel = { Text(d.transliteration, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                )
            }
        }
    }
}
