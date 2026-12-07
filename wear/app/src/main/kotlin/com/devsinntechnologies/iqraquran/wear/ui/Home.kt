package com.devsinntechnologies.iqraquran.wear.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoStories
import androidx.compose.material.icons.rounded.Explore
import androidx.compose.material.icons.rounded.Headphones
import androidx.compose.material.icons.rounded.Schedule
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.TouchApp
import androidx.compose.material.icons.rounded.WbSunny
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.wear.compose.foundation.lazy.ScalingLazyColumn
import androidx.wear.compose.foundation.lazy.ScalingLazyListScope
import androidx.wear.compose.foundation.lazy.ScalingLazyListState
import androidx.wear.compose.foundation.lazy.rememberScalingLazyListState
import androidx.wear.compose.material.Chip
import androidx.wear.compose.material.ChipDefaults
import androidx.wear.compose.material.Icon
import androidx.wear.compose.material.MaterialTheme
import androidx.wear.compose.material.PositionIndicator
import androidx.wear.compose.material.Scaffold
import androidx.wear.compose.material.Text
import androidx.wear.compose.material.TimeText
import androidx.wear.compose.material.Vignette
import androidx.wear.compose.material.VignettePosition
import com.devsinntechnologies.iqraquran.wear.data.Store
import com.devsinntechnologies.iqraquran.wear.prayer.Prayer
import kotlinx.coroutines.delay
import java.time.Instant

/** The standard watch screen: clock on top, vignette, scroll indicator. */
@Composable
fun ListScreen(
    state: ScalingLazyListState = rememberScalingLazyListState(),
    content: ScalingLazyListScope.() -> Unit,
) {
    Scaffold(
        timeText = { TimeText() },
        vignette = { Vignette(vignettePosition = VignettePosition.TopAndBottom) },
        positionIndicator = { PositionIndicator(scalingLazyListState = state) },
    ) {
        ScalingLazyColumn(
            state = state,
            modifier = Modifier.fillMaxWidth(),
            contentPadding = PaddingValues(horizontal = 12.dp, vertical = 28.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
            content = content,
        )
    }
}

/** Current time, ticking every second while on screen. */
@Composable
fun rememberNow(periodMs: Long = 1000): Instant {
    val now by produceState(Instant.now()) {
        while (true) {
            value = Instant.now()
            delay(periodMs)
        }
    }
    return now
}

@Composable
fun HomeScreen(open: (String) -> Unit) {
    val settings by Store.settings.collectAsStateWithLifecycle()
    val place by Store.place.collectAsStateWithLifecycle()
    val lastRead by Store.lastRead.collectAsStateWithLifecycle()
    val tasbeeh by Store.tasbeeh.collectAsStateWithLifecycle()
    val phoneSeen by Store.phoneSeen.collectAsStateWithLifecycle()
    val now = rememberNow()
    val schedule = remember(place.value, settings.value, now.epochSecond / 3600) {
        place.value?.let { Prayer.schedule(it, settings.value) }
    }
    val next = schedule?.next(now)

    ListScreen {
        item {
            Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.fillMaxWidth().padding(top = 4.dp)) {
                Text("IQRA QURAN", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colors.primary, letterSpacing = 1.sp)
                Text(
                    Prayer.hijri(settings.value.hijriOffset),
                    fontSize = 11.sp, color = Color(0xFFB8C7CD), textAlign = TextAlign.Center,
                )
            }
        }
        item {
            Chip(
                onClick = { open("prayer") },
                modifier = Modifier.fillMaxWidth(),
                colors = ChipDefaults.gradientBackgroundChipColors(),
                icon = { Icon(Icons.Rounded.Schedule, contentDescription = null) },
                label = {
                    Text(if (next != null) "${next.name} · ${Prayer.format(next.time, amPm = true)}" else "Prayer times", maxLines = 1, overflow = TextOverflow.Ellipsis)
                },
                secondaryLabel = { Text(if (next != null) "in ${Prayer.countdown(next.time, now)}" else "Set your location", maxLines = 1) },
            )
        }
        lastRead.value?.let { l ->
            item {
                Chip(
                    onClick = { open("surah/${l.surah}/${l.ayah}") },
                    modifier = Modifier.fillMaxWidth(),
                    colors = ChipDefaults.secondaryChipColors(),
                    icon = { Icon(Icons.Rounded.AutoStories, contentDescription = null) },
                    label = { Text("Continue reading", maxLines = 1) },
                    secondaryLabel = { Text("${l.name.ifBlank { "Surah ${l.surah}" }} · Ayah ${l.ayah}", maxLines = 1, overflow = TextOverflow.Ellipsis) },
                )
            }
        }
        item { HomeChip(Icons.Rounded.Headphones, "Quran", "Listen and read", "quran", open) }
        item {
            HomeChip(Icons.Rounded.TouchApp, "Tasbeeh", "${tasbeeh.value.count} · ${tasbeeh.value.transliteration.ifBlank { "Dhikr" }}", "tasbeeh", open)
        }
        item { HomeChip(Icons.Rounded.WbSunny, "Ayah of the day", "Today's verse", "daily", open) }
        item { HomeChip(Icons.Rounded.Explore, "Qibla", "Direction of the Kaaba", "qibla", open) }
        item { HomeChip(Icons.Rounded.Settings, "Settings", null, "settings", open) }
        item {
            Text(
                if (phoneSeen > 0) "Synced with your phone" else "Install IQRA on your phone to sync",
                fontSize = 10.sp, color = Color(0xFF7F9097), textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth().padding(top = 4.dp),
            )
        }
    }
}

@Composable
private fun HomeChip(icon: ImageVector, label: String, secondary: String?, route: String, open: (String) -> Unit) {
    Chip(
        onClick = { open(route) },
        modifier = Modifier.fillMaxWidth(),
        colors = ChipDefaults.secondaryChipColors(),
        icon = { Icon(icon, contentDescription = null, tint = MaterialTheme.colors.primary) },
        label = { Text(label, maxLines = 1) },
        secondaryLabel = secondary?.let { { Text(it, maxLines = 1, overflow = TextOverflow.Ellipsis) } },
    )
}
