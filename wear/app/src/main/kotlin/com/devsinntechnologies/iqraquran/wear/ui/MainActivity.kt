package com.devsinntechnologies.iqraquran.wear.ui

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation.NavType
import androidx.navigation.navArgument
import androidx.wear.compose.material.Colors
import androidx.wear.compose.material.MaterialTheme
import androidx.wear.compose.navigation.SwipeDismissableNavHost
import androidx.wear.compose.navigation.composable
import androidx.wear.compose.navigation.rememberSwipeDismissableNavController
import com.devsinntechnologies.iqraquran.wear.R
import com.devsinntechnologies.iqraquran.wear.data.Store
import com.devsinntechnologies.iqraquran.wear.sync.Sync

val QuranFont = FontFamily(Font(R.font.quran))

class MainActivity : ComponentActivity() {
    companion object {
        /** Opens a screen directly (from a tile, complication or the media notification). */
        const val EXTRA_ROUTE = "route"
    }

    private var pendingRoute by mutableStateOf<String?>(null)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pendingRoute = intent?.getStringExtra(EXTRA_ROUTE)
        Sync.start()
        setContent { IqraWatch(pendingRoute) { pendingRoute = null } }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        pendingRoute = intent.getStringExtra(EXTRA_ROUTE)
    }
}

@Composable
fun IqraWatch(route: String?, onRouteHandled: () -> Unit) {
    val settings by Store.settings.collectAsStateWithLifecycle()
    val primary = remember(settings.value.primary) {
        runCatching { Color(android.graphics.Color.parseColor(settings.value.primary)) }.getOrDefault(Color(0xFF227C9E))
    }
    // The theme colours are dark on a watch: lighten the phone's primary for contrast on black.
    val accent = remember(primary) { lerp(primary, Color.White, 0.25f) }
    MaterialTheme(colors = Colors(primary = accent, primaryVariant = primary, secondary = accent, onPrimary = Color.Black)) {
        val nav = rememberSwipeDismissableNavController()
        LaunchedEffect(route) {
            if (route != null) {
                nav.navigate(route) { launchSingleTop = true }
                onRouteHandled()
            }
        }
        SwipeDismissableNavHost(navController = nav, startDestination = "home") {
            composable("home") { HomeScreen(open = { nav.navigate(it) }) }
            composable("tasbeeh") { TasbeehScreen(openPicker = { nav.navigate("tasbeeh/pick") }) }
            composable("tasbeeh/pick") { TasbeehPicker(done = { nav.popBackStack() }) }
            composable("quran") { SurahList(open = { s -> nav.navigate("surah/$s/0") }) }
            composable(
                "surah/{surah}/{ayah}",
                arguments = listOf(navArgument("surah") { type = NavType.IntType }, navArgument("ayah") { type = NavType.IntType }),
            ) { back ->
                SurahReader(
                    surah = back.arguments?.getInt("surah") ?: 1,
                    startAyah = back.arguments?.getInt("ayah") ?: 0,
                    openPlayer = { nav.navigate("player") { launchSingleTop = true } },
                )
            }
            composable("player") { PlayerScreen(openSurah = { s, a -> nav.navigate("surah/$s/$a") { launchSingleTop = true } }) }
            composable("prayer") { PrayerScreen() }
            composable("qibla") { QiblaScreen() }
            composable("daily") { DailyAyahScreen(openPlayer = { nav.navigate("player") { launchSingleTop = true } }) }
            composable("settings") { WatchSettingsScreen() }
        }
    }
}

private fun lerp(a: Color, b: Color, t: Float) = Color(
    red = a.red + (b.red - a.red) * t,
    green = a.green + (b.green - a.green) * t,
    blue = a.blue + (b.blue - a.blue) * t,
)
