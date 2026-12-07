package com.devsinntechnologies.iqraquran.wear.prayer

import android.icu.util.IslamicCalendar
import android.icu.util.ULocale
import com.batoulapps.adhan.CalculationMethod
import com.batoulapps.adhan.CalculationParameters
import com.batoulapps.adhan.Coordinates
import com.batoulapps.adhan.HighLatitudeRule
import com.batoulapps.adhan.Madhab
import com.batoulapps.adhan.PrayerTimes
import com.batoulapps.adhan.data.DateComponents
import com.devsinntechnologies.iqraquran.wear.data.Place
import com.devsinntechnologies.iqraquran.wear.data.Settings
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Date
import java.util.Locale
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.tan

data class PrayerTime(val key: String, val name: String, val time: Instant)

data class DaySchedule(val fard: List<PrayerTime>, val sunrise: Instant, val nextFajr: Instant) {
    /** The next fard prayer, or tomorrow's Fajr after Isha. */
    fun next(now: Instant = Instant.now()): PrayerTime =
        fard.firstOrNull { it.time.isAfter(now) } ?: PrayerTime("fajr", "Fajr", nextFajr)

    /** The fard prayer whose time is running (Fajr until sunrise; Isha before Fajr). */
    fun current(now: Instant = Instant.now()): PrayerTime? {
        val past = fard.lastOrNull { !it.time.isAfter(now) } ?: return fard.last()
        if (past.key == "fajr" && now.isAfter(sunrise)) return null
        return past
    }
}

/** Prayer times with the app's methods and madhab (lib/Provider/prayer_provider.dart). */
object Prayer {
    private val names = listOf("fajr" to "Fajr", "zuhr" to "Zuhr", "asr" to "Asr", "maghrib" to "Maghrib", "isha" to "Isha")

    fun params(method: String, madhab: String): CalculationParameters {
        val p = when (method) {
            "mwl" -> CalculationMethod.MUSLIM_WORLD_LEAGUE.parameters
            "isna" -> CalculationMethod.NORTH_AMERICA.parameters
            "egypt" -> CalculationMethod.EGYPTIAN.parameters
            "makkah", "umm_al_qura" -> CalculationMethod.UMM_AL_QURA.parameters
            "dubai" -> CalculationMethod.DUBAI.parameters
            "singapore" -> CalculationMethod.SINGAPORE.parameters
            // Not built into this library version: same angles as the app.
            "turkey", "turkiye" -> CalculationParameters(18.0, 17.0).also {
                it.adjustments.sunrise = -7; it.adjustments.dhuhr = 5; it.adjustments.asr = 4; it.adjustments.maghrib = 7
            }
            "tehran" -> CalculationParameters(17.7, 14.0)
            else -> CalculationMethod.KARACHI.parameters
        }
        p.madhab = if (madhab == "hanafi") Madhab.HANAFI else Madhab.SHAFI
        p.highLatitudeRule = HighLatitudeRule.MIDDLE_OF_THE_NIGHT
        return p
    }

    fun schedule(place: Place, settings: Settings, day: LocalDate = LocalDate.now()): DaySchedule {
        val coords = Coordinates(place.lat, place.lng)
        val p = params(settings.calcMethod, settings.madhab)
        val today = PrayerTimes(coords, DateComponents(day.year, day.monthValue, day.dayOfMonth), p)
        val t = day.plusDays(1)
        val tomorrow = PrayerTimes(coords, DateComponents(t.year, t.monthValue, t.dayOfMonth), p)
        val times = listOf(today.fajr, today.dhuhr, today.asr, today.maghrib, today.isha)
        return DaySchedule(
            fard = names.zip(times) { (k, n), d -> PrayerTime(k, n, d.toInstant()) },
            sunrise = today.sunrise.toInstant(),
            nextFajr = tomorrow.fajr.toInstant(),
        )
    }

    private val clock = DateTimeFormatter.ofPattern("h:mm", Locale.US)
    private val clockAmPm = DateTimeFormatter.ofPattern("h:mm a", Locale.US)
    fun format(i: Instant, amPm: Boolean = false): String =
        (if (amPm) clockAmPm else clock).format(i.atZone(ZoneId.systemDefault()))

    fun countdown(to: Instant, now: Instant = Instant.now()): String {
        val d = Duration.between(now, to).coerceAtLeast(Duration.ZERO)
        val h = d.toHours(); val m = d.toMinutesPart()
        return if (h > 0) "${h}h ${m}m" else "${m}m ${d.toSecondsPart()}s"
    }

    // ── Qibla ──
    private const val KAABA_LAT = 21.422487
    private const val KAABA_LNG = 39.826206

    /** Great-circle bearing to the Kaaba, degrees clockwise from North. */
    fun qibla(lat: Double, lng: Double): Double {
        val phi = Math.toRadians(lat)
        val dl = Math.toRadians(KAABA_LNG - lng)
        val b = Math.toDegrees(atan2(sin(dl), cos(phi) * tan(Math.toRadians(KAABA_LAT)) - sin(phi) * cos(dl)))
        return (b + 360) % 360
    }

    // ── Hijri ──
    /** The app's long month names (lib/Services/hijri_service.dart). */
    private val months = listOf(
        "Muharram-ul-Haram", "Safar-ul-Muzaffar", "Rabi-ul-Awwal", "Rabi-us-Sani", "Jumada-ul-Awwal", "Jumada-us-Sani",
        "Rajab-ul-Murajab", "Shaban-ul-Moazzam", "Ramadan-ul-Mubarak", "Shawwal-ul-Mukarram", "Zilqad-tul-Haram", "Zil-Hajj-tul-Haram",
    )

    fun hijri(offsetDays: Int, day: LocalDate = LocalDate.now()): String {
        val cal = IslamicCalendar(ULocale("@calendar=islamic-umalqura"))
        cal.calculationType = IslamicCalendar.CalculationType.ISLAMIC_UMALQURA
        cal.time = Date.from(day.plusDays(offsetDays.toLong()).atStartOfDay(ZoneId.systemDefault()).toInstant())
        val d = cal.get(IslamicCalendar.DAY_OF_MONTH)
        val m = cal.get(IslamicCalendar.MONTH)
        val y = cal.get(IslamicCalendar.YEAR)
        return "$d ${months[m.coerceIn(0, 11)]} $y"
    }
}
