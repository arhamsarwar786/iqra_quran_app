package com.devsinntechnologies.iqraquran.wear.data

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate

data class Surah(val id: Int, val ar: String, val roman: String, val en: String, val ayahs: Int, val place: String)

/** A verse, as in the website's per-surah files (iqra-web/public/quran-data/surah). */
data class Verse(val surah: Int, val n: Int, val para: Int, val arabic: String, val irfan: String, val hind: String) {
    /** The words as the readers show them: no "(n)" and no trailing pause marks (same as the app). */
    val words: List<String> by lazy {
        arabic.trim()
            .replace(Regex("\\s*\\(\\d+\\)\\s*$"), "")
            .replace(Regex("[\\u06D6-\\u06ED\\s]+$"), "")
            .split(Regex("\\s+")).filter { it.isNotBlank() }
    }
    val text: String get() = words.joinToString(" ")
    fun translation(key: String): String {
        val t = if (key == "irfan") irfan else hind
        return t.ifBlank { irfan.ifBlank { hind } }
    }
}

data class Dhikr(val no: String, val arabic: String, val transliteration: String, val english: String, val urdu: String)

/** Quran text and tasbeeh list bundled in assets (read once, cached). */
object Quran {
    private lateinit var app: Context
    val surahs: List<Surah> by lazy { loadSurahs() }
    private val cache = HashMap<Int, List<Verse>>()

    fun init(context: Context) {
        app = context.applicationContext
    }

    fun surah(id: Int): Surah = surahs[(id - 1).coerceIn(0, 113)]

    @Synchronized
    fun verses(id: Int): List<Verse> = cache.getOrPut(id) {
        val arr = JSONArray(asset("quran/$id.json"))
        List(arr.length()) { i ->
            val o = arr.getJSONObject(i)
            Verse(id, o.getInt("n"), o.optInt("p"), o.getString("a"), o.optString("ir"), o.optString("hi"))
        }
    }

    fun verse(surah: Int, ayah: Int): Verse? = verses(surah).firstOrNull { it.n == ayah }

    val dhikrs: List<Dhikr> by lazy {
        val arr = JSONArray(asset("tasbeeh.json"))
        val list = List(arr.length()) { i ->
            val o = arr.getJSONObject(i)
            Dhikr(o.optString("No"), o.optString("Arabic"), o.optString("Transliteration"), o.optString("English Meaning"), o.optString("Urdu Meaning"))
        }
        // Like the app's list: the Talbiyah and Hajj Takbeer (No 1 and 2) go last.
        list.filter { it.no != "1" && it.no != "2" } + list.filter { it.no == "1" || it.no == "2" }
    }

    /** Today's verse: the phone's Daily Ayah when synced, otherwise a stable pick for the date. */
    fun dailyVerse(date: LocalDate = LocalDate.now()): Verse? {
        Store.dailyAyah.value[date.toString()]?.let { (s, a) -> verse(s, a)?.let { return it } }
        val pool = JSONArray(asset("daily.json"))
        if (pool.length() == 0) return null
        val o: JSONObject = pool.getJSONObject(((date.toEpochDay() * 7919) % pool.length()).toInt().let { if (it < 0) it + pool.length() else it })
        return verse(o.getInt("s"), o.getInt("n"))
    }

    private fun loadSurahs(): List<Surah> {
        val arr = JSONObject(asset("quran-meta.json")).getJSONArray("surahs")
        return List(arr.length()) { i ->
            val o = arr.getJSONObject(i)
            Surah(o.getInt("id"), o.getString("ar"), o.getString("roman"), o.getString("en"), o.getInt("ayahs"), o.getString("place"))
        }
    }

    private fun asset(path: String) = app.assets.open(path).bufferedReader().use { it.readText() }
}
