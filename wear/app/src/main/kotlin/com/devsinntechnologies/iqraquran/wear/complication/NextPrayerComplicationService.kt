package com.devsinntechnologies.iqraquran.wear.complication

import android.app.PendingIntent
import android.content.Intent
import android.graphics.drawable.Icon
import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.LongTextComplicationData
import androidx.wear.watchface.complications.data.MonochromaticImage
import androidx.wear.watchface.complications.data.PlainComplicationText
import androidx.wear.watchface.complications.data.RangedValueComplicationData
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import androidx.wear.watchface.complications.datasource.ComplicationRequest
import androidx.wear.watchface.complications.datasource.SuspendingComplicationDataSourceService
import com.devsinntechnologies.iqraquran.wear.R
import com.devsinntechnologies.iqraquran.wear.data.Store
import com.devsinntechnologies.iqraquran.wear.prayer.Prayer
import com.devsinntechnologies.iqraquran.wear.prayer.PrayerTime
import com.devsinntechnologies.iqraquran.wear.ui.MainActivity
import java.time.Instant

/** "Asr 3:30" on any watch face; the ranged version fills up until the next prayer. */
class NextPrayerComplicationService : SuspendingComplicationDataSourceService() {

    override fun getPreviewData(type: ComplicationType): ComplicationData? =
        build(type, PrayerTime("asr", "Asr", Instant.now().plusSeconds(3600)), Instant.now().minusSeconds(7200))

    override suspend fun onComplicationRequest(request: ComplicationRequest): ComplicationData? {
        Store.init(this)
        val place = Store.place.value.value ?: return build(request.complicationType, null, null)
        val now = Instant.now()
        val s = Prayer.schedule(place, Store.settings.value.value)
        val next = s.next(now)
        val prev = s.fard.lastOrNull { !it.time.isAfter(now) }?.time ?: s.fard.first().time.minusSeconds(6 * 3600)
        return build(request.complicationType, next, prev)
    }

    private fun build(type: ComplicationType, next: PrayerTime?, prev: Instant?): ComplicationData? {
        val icon = MonochromaticImage.Builder(Icon.createWithResource(this, R.drawable.ic_prayer)).build()
        val tap = PendingIntent.getActivity(
            this, 1, Intent(this, MainActivity::class.java).putExtra(MainActivity.EXTRA_ROUTE, "prayer"),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val name = next?.name ?: "Prayer"
        val time = next?.let { Prayer.format(it.time) } ?: "--:--"
        val desc = PlainComplicationText.Builder("Next prayer $name at $time").build()
        return when (type) {
            ComplicationType.SHORT_TEXT -> ShortTextComplicationData.Builder(PlainComplicationText.Builder(time).build(), desc)
                .setTitle(PlainComplicationText.Builder(name).build())
                .setMonochromaticImage(icon).setTapAction(tap).build()
            ComplicationType.LONG_TEXT -> LongTextComplicationData.Builder(PlainComplicationText.Builder("$name $time").build(), desc)
                .setTitle(PlainComplicationText.Builder("Next prayer").build())
                .setMonochromaticImage(icon).setTapAction(tap).build()
            ComplicationType.RANGED_VALUE -> {
                val total = if (next != null && prev != null) (next.time.epochSecond - prev.epochSecond).toFloat().coerceAtLeast(1f) else 1f
                val done = if (prev != null) (Instant.now().epochSecond - prev.epochSecond).toFloat().coerceIn(0f, total) else 0f
                RangedValueComplicationData.Builder(done, 0f, total, desc)
                    .setText(PlainComplicationText.Builder(time).build())
                    .setTitle(PlainComplicationText.Builder(name).build())
                    .setMonochromaticImage(icon).setTapAction(tap).build()
            }
            else -> null
        }
    }
}
