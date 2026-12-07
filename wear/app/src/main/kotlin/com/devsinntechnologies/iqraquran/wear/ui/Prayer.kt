package com.devsinntechnologies.iqraquran.wear.ui

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.location.Geocoder
import android.os.VibrationEffect
import android.os.Vibrator
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.LocationOn
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.PhoneAndroid
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.wear.compose.material.Chip
import androidx.wear.compose.material.ChipDefaults
import androidx.wear.compose.material.Icon
import androidx.wear.compose.material.ListHeader
import androidx.wear.compose.material.MaterialTheme
import androidx.wear.compose.material.Text
import androidx.wear.compose.material.TimeText
import androidx.wear.compose.material.ToggleChip
import androidx.wear.compose.material.ToggleChipDefaults
import com.devsinntechnologies.iqraquran.wear.data.Place
import com.devsinntechnologies.iqraquran.wear.data.Quran
import com.devsinntechnologies.iqraquran.wear.data.Store
import com.devsinntechnologies.iqraquran.wear.prayer.Prayer
import com.devsinntechnologies.iqraquran.wear.sync.Sync
import com.devsinntechnologies.iqraquran.wear.tiles.Refresh
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import com.google.android.gms.tasks.CancellationTokenSource
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.util.Locale
import kotlin.math.abs

/** Uses the watch's own location when the phone hasn't shared one. */
@Composable
private fun WatchLocationChip() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    val locate: () -> Unit = {
        busy = true; failed = false
        scope.launch {
            // Watches without a GPS fix (or away from the phone) may never answer: give up after 15 s.
            val p = runCatching { withTimeoutOrNull(15_000) { currentPlace(context) } }.getOrNull()
            busy = false
            if (p != null) { Store.setPlace(p, System.currentTimeMillis()); Refresh.all(context) } else failed = true
        }
    }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ok -> if (ok) locate() else failed = true }
    Chip(
        onClick = {
            if (context.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED) locate()
            else permission.launch(Manifest.permission.ACCESS_COARSE_LOCATION)
        },
        modifier = Modifier.fillMaxWidth(),
        colors = ChipDefaults.primaryChipColors(),
        icon = { Icon(Icons.Rounded.LocationOn, null) },
        label = { Text(if (busy) "Finding you…" else "Use watch location") },
        secondaryLabel = if (failed) ({ Text("Couldn't get a location. Try outdoors, or open IQRA on your phone.", maxLines = 2) }) else null,
    )
}

@SuppressLint("MissingPermission")
private suspend fun currentPlace(context: Context): Place? {
    val client = LocationServices.getFusedLocationProviderClient(context)
    val loc = client.lastLocation.await()
        ?: client.getCurrentLocation(Priority.PRIORITY_BALANCED_POWER_ACCURACY, CancellationTokenSource().token).await()
        ?: return null
    val name = withContext(Dispatchers.IO) {
        runCatching {
            @Suppress("DEPRECATION")
            Geocoder(context, Locale.getDefault()).getFromLocation(loc.latitude, loc.longitude, 1)?.firstOrNull()
        }.getOrNull()
    }
    return Place(loc.latitude, loc.longitude, listOfNotNull(name?.locality ?: name?.subAdminArea, name?.countryName).joinToString(", "), name?.countryName ?: "")
}

@Composable
fun PrayerScreen() {
    val settings by Store.settings.collectAsStateWithLifecycle()
    val place by Store.place.collectAsStateWithLifecycle()
    val now = rememberNow()
    val p = place.value
    val schedule = remember(p, settings.value, now.epochSecond / 3600) { p?.let { Prayer.schedule(it, settings.value) } }
    ListScreen {
        if (schedule == null) {
            item { ListHeader { Text("Prayer times") } }
            item {
                Text(
                    "Open IQRA on your phone to share your location, or use the watch's.",
                    fontSize = 12.sp, textAlign = TextAlign.Center, color = Color(0xFFB8C7CD), modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp),
                )
            }
            item { WatchLocationChip() }
        } else {
            val next = schedule.next(now)
            val current = schedule.current(now)
            item {
                Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.fillMaxWidth()) {
                    Text("Next · ${next.name}", fontSize = 12.sp, color = MaterialTheme.colors.primary, fontWeight = FontWeight.SemiBold)
                    Text(Prayer.countdown(next.time, now), fontSize = 26.sp, fontWeight = FontWeight.Bold, color = Color.White)
                    Text(p!!.name.ifBlank { "Your location" }, fontSize = 10.sp, color = Color(0xFF7F9097), maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
            schedule.fard.forEach { pt ->
                item {
                    val isNext = pt.key == next.key && pt.time == next.time
                    val isCurrent = current?.key == pt.key
                    val passed = pt.time.isBefore(now) && !isCurrent
                    Row(
                        Modifier.fillMaxWidth()
                            .background(if (isCurrent) MaterialTheme.colors.primary.copy(alpha = 0.18f) else Color(0xFF1B2328), RoundedCornerShape(16.dp))
                            .padding(horizontal = 14.dp, vertical = 9.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(pt.name, modifier = Modifier.weight(1f), fontSize = 14.sp, fontWeight = if (isNext || isCurrent) FontWeight.Bold else FontWeight.Normal,
                            color = if (passed) Color(0xFF6B7B82) else Color.White)
                        Text(Prayer.format(pt.time, amPm = true), fontSize = 14.sp, color = if (isNext) MaterialTheme.colors.primary else if (passed) Color(0xFF6B7B82) else Color(0xFFB8C7CD))
                    }
                }
            }
            item {
                Text(
                    "Sunrise ${Prayer.format(schedule.sunrise, amPm = true)} · ${if (settings.value.madhab == "hanafi") "Hanafi" else "Shafi"} · ${settings.value.calcMethod.replaceFirstChar { it.uppercase() }}",
                    fontSize = 10.sp, color = Color(0xFF7F9097), textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth(),
                )
            }
            if (Store.phoneSeen.value == 0L) item { WatchLocationChip() }
        }
    }
}

@Composable
fun QiblaScreen() {
    val context = LocalContext.current
    val place by Store.place.collectAsStateWithLifecycle()
    val p = place.value
    var heading by remember { mutableFloatStateOf(Float.NaN) }
    var buzzed by remember { mutableStateOf(false) }

    DisposableEffect(Unit) {
        val sm = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
        val sensor = sm.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
        val rot = FloatArray(9); val orient = FloatArray(3)
        val listener = object : SensorEventListener {
            override fun onSensorChanged(e: SensorEvent) {
                SensorManager.getRotationMatrixFromVector(rot, e.values)
                SensorManager.getOrientation(rot, orient)
                val deg = ((Math.toDegrees(orient[0].toDouble()) + 360) % 360).toFloat()
                // Smooth the needle.
                heading = if (heading.isNaN()) deg else heading + (((deg - heading + 540) % 360) - 180) * 0.2f
            }
            override fun onAccuracyChanged(s: Sensor?, a: Int) {}
        }
        sensor?.let { sm.registerListener(listener, it, SensorManager.SENSOR_DELAY_UI) }
        onDispose { sm.unregisterListener(listener) }
    }

    if (p == null) {
        ListScreen {
            item { ListHeader { Text("Qibla") } }
            item { Text("Share your location from the phone app, or use the watch's.", fontSize = 12.sp, textAlign = TextAlign.Center, color = Color(0xFFB8C7CD), modifier = Modifier.fillMaxWidth()) }
            item { WatchLocationChip() }
        }
        return
    }
    val bearing = Prayer.qibla(p.lat, p.lng).toFloat()
    val diff = if (heading.isNaN()) Float.NaN else ((bearing - heading + 540) % 360) - 180
    val facing = !diff.isNaN() && abs(diff) < 8f
    if (facing && !buzzed) {
        buzzed = true
        context.getSystemService(Vibrator::class.java)?.vibrate(VibrationEffect.createPredefined(VibrationEffect.EFFECT_HEAVY_CLICK))
    } else if (!facing && buzzed && !diff.isNaN() && abs(diff) > 15f) buzzed = false
    val primary = MaterialTheme.colors.primary

    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize().padding(8.dp)) {
            val r = size.minDimension / 2
            val c = center
            // Compass ring, turned so North points north.
            rotate(if (heading.isNaN()) 0f else -heading, c) {
                drawCircle(Color(0x33FFFFFF), r, c, style = Stroke(2.dp.toPx()))
                for (i in 0 until 72) {
                    val a = Math.toRadians(i * 5.0)
                    val len = if (i % 18 == 0) 12.dp.toPx() else if (i % 2 == 0) 6.dp.toPx() else 3.dp.toPx()
                    val o = Offset(c.x + (r * kotlin.math.sin(a)).toFloat(), c.y - (r * kotlin.math.cos(a)).toFloat())
                    val ii = Offset(c.x + ((r - len) * kotlin.math.sin(a)).toFloat(), c.y - ((r - len) * kotlin.math.cos(a)).toFloat())
                    drawLine(if (i == 0) Color(0xFFE5484D) else Color(0x88FFFFFF), ii, o, strokeWidth = if (i % 18 == 0) 3.dp.toPx() else 1.5.dp.toPx())
                }
                // Qibla marker on the ring.
                rotate(bearing, c) {
                    val tip = Offset(c.x, c.y - r + 2.dp.toPx())
                    val path = Path().apply {
                        moveTo(tip.x, tip.y)
                        lineTo(tip.x - 10.dp.toPx(), tip.y + 18.dp.toPx())
                        lineTo(tip.x + 10.dp.toPx(), tip.y + 18.dp.toPx())
                        close()
                    }
                    drawPath(path, if (facing) Color(0xFF3DD68C) else primary)
                    drawLine(if (facing) Color(0xFF3DD68C) else primary.copy(alpha = 0.6f), c, Offset(c.x, c.y - r + 22.dp.toPx()), strokeWidth = 3.dp.toPx())
                }
            }
            drawCircle(if (facing) Color(0xFF3DD68C) else primary, 6.dp.toPx(), c)
        }
        Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.padding(top = 70.dp)) {
            Text(
                when {
                    heading.isNaN() -> "No compass sensor"
                    facing -> "Facing Qibla"
                    diff > 0 -> "Turn right ${abs(diff).toInt()}°"
                    else -> "Turn left ${abs(diff).toInt()}°"
                },
                fontSize = 14.sp, fontWeight = FontWeight.Bold, color = if (facing) Color(0xFF3DD68C) else Color.White,
            )
            Text("Qibla ${bearing.toInt()}° from North", fontSize = 10.sp, color = Color(0xFFB8C7CD))
        }
        TimeText()
    }
}

@Composable
fun DailyAyahScreen(openPlayer: () -> Unit) {
    val scope = rememberCoroutineScope()
    val settings by Store.settings.collectAsStateWithLifecycle()
    val daily by Store.dailyAyah.collectAsStateWithLifecycle()
    val verse = remember(daily) { Quran.dailyVerse() }
    val player = rememberPlayer()
    var sent by remember { mutableStateOf<Boolean?>(null) }
    ListScreen {
        item { ListHeader { Text("Ayah of the day") } }
        if (verse == null) {
            item { Text("Couldn't load today's verse.", fontSize = 12.sp, color = Color(0xFFB8C7CD)) }
        } else {
            val s = Quran.surah(verse.surah)
            item {
                // Long verses: keep clear of the round screen's curved edges.
                Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp)) {
                    Text(verse.text, fontFamily = QuranFont, fontSize = 21.sp, lineHeight = 36.sp, color = Color.White, textAlign = TextAlign.Center,
                        style = TextStyle(textDirection = TextDirection.Rtl))
                    Spacer(Modifier.height(4.dp))
                    Text(verse.translation(settings.value.translation), fontSize = 13.sp, lineHeight = 22.sp, color = Color(0xFFB8C7CD), textAlign = TextAlign.Center,
                        style = TextStyle(textDirection = TextDirection.Rtl))
                    Text("${s.roman} ${verse.surah}:${verse.n}", fontSize = 10.sp, color = MaterialTheme.colors.primary, modifier = Modifier.padding(top = 4.dp))
                }
            }
            item {
                Chip(
                    onClick = { player.play(verse.surah, verse.n); openPlayer() },
                    modifier = Modifier.fillMaxWidth(),
                    colors = ChipDefaults.primaryChipColors(),
                    icon = { Icon(Icons.Rounded.PlayArrow, null) },
                    label = { Text("Listen") },
                )
            }
            item {
                Chip(
                    onClick = { scope.launch { sent = Sync.openOnPhone(verse.surah, verse.n) } },
                    modifier = Modifier.fillMaxWidth(),
                    colors = ChipDefaults.secondaryChipColors(),
                    icon = { Icon(Icons.Rounded.PhoneAndroid, null) },
                    label = { Text("Open on phone") },
                    secondaryLabel = when (sent) {
                        true -> ({ Text("Opened on your phone") })
                        false -> ({ Text("Phone not connected") })
                        null -> ({ Text("Read the tafseer") })
                    },
                )
            }
        }
    }
}

@Composable
fun WatchSettingsScreen() {
    val settings by Store.settings.collectAsStateWithLifecycle()
    val place by Store.place.collectAsStateWithLifecycle()
    val phoneSeen by Store.phoneSeen.collectAsStateWithLifecycle()
    ListScreen {
        item { ListHeader { Text("Settings") } }
        item {
            ToggleChip(
                checked = settings.value.showTranslation,
                onCheckedChange = { Store.setShowTranslation(it) },
                label = { Text("Urdu translation") },
                secondaryLabel = { Text(if (settings.value.translation == "irfan") "Kanz-ul-Irfan" else "Kanz-ul-Iman") },
                toggleControl = { androidx.wear.compose.material.Icon(imageVector = ToggleChipDefaults.switchIcon(settings.value.showTranslation), contentDescription = null) },
                modifier = Modifier.fillMaxWidth(),
            )
        }
        item {
            Text(
                buildString {
                    append(if (phoneSeen > 0) "Synced with your phone. " else "Not synced with a phone yet. ")
                    append("Translation, madhab (${settings.value.madhab}), calculation method (${settings.value.calcMethod}) and theme follow the phone app.")
                    place.value?.let { append(" Location: ${it.name.ifBlank { "set" }}.") }
                },
                fontSize = 11.sp, color = Color(0xFF9AABB2), textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp),
            )
        }
        item { WatchLocationChip() }
    }
}
