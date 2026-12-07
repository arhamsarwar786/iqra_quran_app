package com.devsinntechnologies.iqraquran.wear.data

import android.content.Context
import android.content.SharedPreferences
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate

/** Settings that come from the phone app (wear/SYNC.md `/iqra/settings`). */
data class Settings(
    val translation: String = "irfan",
    val madhab: String = "hanafi",
    val calcMethod: String = "karachi",
    val hijriOffset: Int = -1,
    val primary: String = "#227C9E",
    val showTranslation: Boolean = true,
) {
    fun toJson(): JSONObject = JSONObject()
        .put("translation", translation).put("madhab", madhab).put("calcMethod", calcMethod)
        .put("hijriOffset", hijriOffset).put("primary", primary).put("showTranslation", showTranslation)

    companion object {
        fun from(o: JSONObject?, base: Settings = Settings()) = if (o == null) base else Settings(
            translation = o.optString("translation", base.translation),
            madhab = o.optString("madhab", base.madhab),
            calcMethod = o.optString("calcMethod", base.calcMethod),
            hijriOffset = o.optInt("hijriOffset", base.hijriOffset),
            primary = o.optString("primary", base.primary),
            showTranslation = o.optBoolean("showTranslation", base.showTranslation),
        )
    }
}

data class Place(val lat: Double, val lng: Double, val name: String, val country: String) {
    fun toJson(): JSONObject = JSONObject().put("lat", lat).put("lng", lng).put("place", name).put("country", country)

    companion object {
        fun from(o: JSONObject?): Place? {
            if (o == null || !o.has("lat") || !o.has("lng")) return null
            val lat = o.optDouble("lat"); val lng = o.optDouble("lng")
            if (lat.isNaN() || lng.isNaN() || (lat == 0.0 && lng == 0.0)) return null
            return Place(lat, lng, o.optString("place", ""), o.optString("country", ""))
        }
    }
}

/** Tasbeeh state, merged with the phone by the rules in wear/SYNC.md. */
data class TasbeehState(
    val no: String = "3",
    val arabic: String = "سُبْحَانَ اللَّهِ",
    val transliteration: String = "Subhan Allah",
    val urdu: String = "",
    val count: Int = 0,
    val day: String = LocalDate.now().toString(),
    val resetAt: Long = 0,
    val target: Int = 33,
) {
    /** Same key as the phone (lib/Services/wear_sync.dart _dhikrKey): the list number, else the Arabic. */
    private val key get() = if (no.isNotBlank() && no != "null") "no:$no" else "ar:$arabic"
    fun sameDhikr(o: TasbeehState) = key == o.key

    fun toJson(): JSONObject = JSONObject()
        .put("no", no).put("arabic", arabic).put("transliteration", transliteration).put("urdu", urdu)
        .put("count", count).put("day", day).put("resetAt", resetAt).put("target", target)

    companion object {
        fun from(o: JSONObject?): TasbeehState? = o?.let {
            TasbeehState(
                no = it.optString("no", ""),
                arabic = it.optString("arabic", ""),
                transliteration = it.optString("transliteration", ""),
                urdu = it.optString("urdu", ""),
                count = it.optInt("count", 0),
                day = it.optString("day", LocalDate.now().toString()),
                resetAt = it.optLong("resetAt", 0),
                target = it.optInt("target", 33),
            )
        }
    }
}

data class LastRead(val surah: Int, val ayah: Int, val name: String) {
    fun toJson(): JSONObject = JSONObject().put("surah", surah).put("ayah", ayah).put("name", name).put("type", "surah")

    companion object {
        fun from(o: JSONObject?): LastRead? {
            if (o == null) return null
            val s = o.optInt("surah", 0)
            if (s !in 1..114) return null
            return LastRead(s, o.optInt("ayah", 1).coerceAtLeast(1), o.optString("name", ""))
        }
    }
}

/** A value with the time the user changed it, for last-writer-wins merges. */
data class Stamped<T>(val value: T, val updatedAt: Long)

/**
 * Everything the watch remembers, persisted in SharedPreferences and exposed
 * as flows for the UI, tiles and complication.
 */
object Store {
    private lateinit var prefs: SharedPreferences

    private val _settings = MutableStateFlow(Stamped(Settings(), 0L))
    private val _place = MutableStateFlow<Stamped<Place?>>(Stamped(null, 0L))
    private val _tasbeeh = MutableStateFlow(Stamped(TasbeehState(), 0L))
    private val _lastRead = MutableStateFlow<Stamped<LastRead?>>(Stamped(null, 0L))
    private val _dailyAyah = MutableStateFlow<Map<String, Pair<Int, Int>>>(emptyMap())
    private val _phoneSeen = MutableStateFlow(0L)

    val settings: StateFlow<Stamped<Settings>> = _settings.asStateFlow()
    val place: StateFlow<Stamped<Place?>> = _place.asStateFlow()
    val tasbeeh: StateFlow<Stamped<TasbeehState>> = _tasbeeh.asStateFlow()
    val lastRead: StateFlow<Stamped<LastRead?>> = _lastRead.asStateFlow()
    val dailyAyah: StateFlow<Map<String, Pair<Int, Int>>> = _dailyAyah.asStateFlow()
    /** When data last arrived from the phone (0 = never). */
    val phoneSeen: StateFlow<Long> = _phoneSeen.asStateFlow()

    fun init(context: Context) {
        if (::prefs.isInitialized) return
        prefs = context.applicationContext.getSharedPreferences("iqra", Context.MODE_PRIVATE)
        _settings.value = Stamped(Settings.from(read("settings")), prefs.getLong("settings_at", 0))
        _place.value = Stamped(Place.from(read("place")), prefs.getLong("place_at", 0))
        _tasbeeh.value = Stamped(TasbeehState.from(read("tasbeeh")) ?: TasbeehState(), prefs.getLong("tasbeeh_at", 0))
        _lastRead.value = Stamped(LastRead.from(read("lastRead")), prefs.getLong("lastRead_at", 0))
        _dailyAyah.value = parseDaily(read("dailyAyah"))
        _phoneSeen.value = prefs.getLong("phone_seen", 0)
    }

    private fun read(key: String): JSONObject? = prefs.getString(key, null)?.let { runCatching { JSONObject(it) }.getOrNull() }
    private fun write(key: String, json: JSONObject, at: Long) {
        prefs.edit().putString(key, json.toString()).putLong("${key}_at", at).apply()
    }

    fun markPhoneSeen() {
        val now = System.currentTimeMillis()
        _phoneSeen.value = now
        prefs.edit().putLong("phone_seen", now).apply()
    }

    fun setSettings(s: Settings, at: Long) {
        // Keep the watch-only preference when the phone sends its settings.
        val merged = s.copy(showTranslation = _settings.value.value.showTranslation)
        _settings.value = Stamped(merged, at); write("settings", merged.toJson(), at)
    }

    fun setShowTranslation(show: Boolean) {
        val s = _settings.value.value.copy(showTranslation = show)
        _settings.value = Stamped(s, _settings.value.updatedAt); write("settings", s.toJson(), _settings.value.updatedAt)
    }

    fun setPlace(p: Place, at: Long) {
        _place.value = Stamped(p, at); write("place", p.toJson(), at)
    }

    fun setTasbeeh(t: TasbeehState, at: Long = System.currentTimeMillis()) {
        _tasbeeh.value = Stamped(t, at); write("tasbeeh", t.toJson(), at)
    }

    fun setLastRead(l: LastRead, at: Long = System.currentTimeMillis()) {
        _lastRead.value = Stamped(l, at); write("lastRead", l.toJson(), at)
    }

    fun setDailyAyah(json: JSONObject) {
        _dailyAyah.value = parseDaily(json); prefs.edit().putString("dailyAyah", json.toString()).apply()
    }

    /**
     * Records a change made on the watch. Like the phone, the count carries on
     * until it's reset; `day` is the date of the last change (wear/SYNC.md).
     */
    fun changeTasbeeh(t: TasbeehState) = setTasbeeh(t.copy(day = LocalDate.now().toString()))

    private fun parseDaily(o: JSONObject?): Map<String, Pair<Int, Int>> {
        val days: JSONArray = o?.optJSONArray("days") ?: return emptyMap()
        val out = HashMap<String, Pair<Int, Int>>()
        for (i in 0 until days.length()) {
            val d = days.optJSONObject(i) ?: continue
            out[d.optString("date")] = d.optInt("surah") to d.optInt("ayah")
        }
        return out
    }
}
