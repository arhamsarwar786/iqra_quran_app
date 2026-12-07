package com.devsinntechnologies.iqraquran.wear.tiles

import android.content.ComponentName
import android.content.Context
import androidx.wear.protolayout.ActionBuilders
import androidx.wear.protolayout.ColorBuilders.argb
import androidx.wear.protolayout.DeviceParametersBuilders.DeviceParameters
import androidx.wear.protolayout.DimensionBuilders.dp
import androidx.wear.protolayout.DimensionBuilders.expand
import androidx.wear.protolayout.LayoutElementBuilders
import androidx.wear.protolayout.LayoutElementBuilders.Box
import androidx.wear.protolayout.LayoutElementBuilders.Column
import androidx.wear.protolayout.LayoutElementBuilders.Row
import androidx.wear.protolayout.LayoutElementBuilders.Spacer
import androidx.wear.protolayout.ModifiersBuilders
import androidx.wear.protolayout.ResourceBuilders
import androidx.wear.protolayout.TimelineBuilders
import androidx.wear.protolayout.material.Button
import androidx.wear.protolayout.material.ButtonColors
import androidx.wear.protolayout.material.CompactChip
import androidx.wear.protolayout.material.ChipColors
import androidx.wear.protolayout.material.Colors
import androidx.wear.protolayout.material.Text
import androidx.wear.protolayout.material.Typography
import androidx.wear.protolayout.material.layouts.PrimaryLayout
import androidx.wear.tiles.RequestBuilders
import androidx.wear.tiles.TileBuilders
import androidx.wear.tiles.TileService
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceUpdateRequester
import com.devsinntechnologies.iqraquran.wear.complication.NextPrayerComplicationService
import com.devsinntechnologies.iqraquran.wear.data.Store
import com.devsinntechnologies.iqraquran.wear.prayer.Prayer
import com.devsinntechnologies.iqraquran.wear.sync.Sync
import com.devsinntechnologies.iqraquran.wear.ui.MainActivity
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture
import java.time.Instant

private const val RES_VERSION = "1"

/** Asks the system to redraw the tiles and the complication after data changes. */
object Refresh {
    fun all(context: Context) {
        runCatching {
            TileService.getUpdater(context).requestUpdate(PrayerTileService::class.java)
            TileService.getUpdater(context).requestUpdate(TasbeehTileService::class.java)
            ComplicationDataSourceUpdateRequester
                .create(context, ComponentName(context, NextPrayerComplicationService::class.java))
                .requestUpdateAll()
        }
    }
}

private fun primaryColor(): Int = runCatching {
    android.graphics.Color.parseColor(Store.settings.value.value.primary)
}.getOrDefault(0xFF227C9E.toInt())

private fun colors() = Colors(primaryColor(), 0xFFFFFFFF.toInt(), 0xFF1C2A30.toInt(), 0xFFE7EEF1.toInt())

private fun openApp(context: Context, route: String): ModifiersBuilders.Clickable =
    ModifiersBuilders.Clickable.Builder()
        .setId("open_$route")
        .setOnClick(
            ActionBuilders.LaunchAction.Builder()
                .setAndroidActivity(
                    ActionBuilders.AndroidActivity.Builder()
                        .setPackageName(context.packageName)
                        .setClassName(MainActivity::class.java.name)
                        .addKeyToExtraMapping(MainActivity.EXTRA_ROUTE, ActionBuilders.AndroidStringExtra.Builder().setValue(route).build())
                        .build(),
                )
                .build(),
        )
        .build()

private fun text(context: Context, s: String, typo: Int, color: Int = 0xFFFFFFFF.toInt(), maxLines: Int = 1) =
    Text.Builder(context, s).setTypography(typo).setColor(argb(color)).setMaxLines(maxLines).build()

private fun resources(): ListenableFuture<ResourceBuilders.Resources> =
    Futures.immediateFuture(ResourceBuilders.Resources.Builder().setVersion(RES_VERSION).build())

/** Next prayer with its time, and all five times; refreshed at each prayer time. */
class PrayerTileService : TileService() {
    override fun onTileRequest(req: RequestBuilders.TileRequest): ListenableFuture<TileBuilders.Tile> {
        Store.init(this)
        val place = Store.place.value.value
        val dp = req.deviceConfiguration
        val now = Instant.now()
        val layout: LayoutElementBuilders.LayoutElement
        var nextRefresh = 30 * 60_000L
        if (place == null) {
            layout = PrimaryLayout.Builder(dp)
                .setPrimaryLabelTextContent(text(this, "Prayer times", Typography.TYPOGRAPHY_CAPTION1, primaryColor()))
                .setContent(text(this, "Open IQRA on your phone or watch to set your location", Typography.TYPOGRAPHY_CAPTION2, maxLines = 3))
                .setPrimaryChipContent(chip(this, dp, "Open", "prayer"))
                .build()
        } else {
            val s = Prayer.schedule(place, Store.settings.value.value)
            val next = s.next(now)
            nextRefresh = (next.time.toEpochMilli() - now.toEpochMilli()).coerceIn(60_000L, 30 * 60_000L)
            val row = Row.Builder()
            s.fard.forEachIndexed { i, p ->
                if (i > 0) row.addContent(Spacer.Builder().setWidth(dp(4f)).build())
                val on = p.key == next.key && p.time == next.time
                row.addContent(
                    Column.Builder()
                        .addContent(text(this, p.name.take(3), Typography.TYPOGRAPHY_CAPTION3, if (on) primaryColor() else 0xFFB8C7CD.toInt()))
                        .addContent(text(this, Prayer.format(p.time), Typography.TYPOGRAPHY_CAPTION3, if (on) 0xFFFFFFFF.toInt() else 0xFFB8C7CD.toInt()))
                        .build(),
                )
            }
            layout = PrimaryLayout.Builder(dp)
                .setPrimaryLabelTextContent(text(this, "Next · ${next.name}", Typography.TYPOGRAPHY_CAPTION1, primaryColor()))
                .setContent(
                    Column.Builder()
                        .addContent(text(this, Prayer.format(next.time, amPm = true), Typography.TYPOGRAPHY_DISPLAY3))
                        .addContent(text(this, Prayer.hijri(Store.settings.value.value.hijriOffset), Typography.TYPOGRAPHY_CAPTION2, 0xFFB8C7CD.toInt()))
                        .addContent(Spacer.Builder().setHeight(dp(6f)).build())
                        .addContent(row.build())
                        .build(),
                )
                .setPrimaryChipContent(chip(this, dp, "All times", "prayer"))
                .build()
        }
        return Futures.immediateFuture(
            TileBuilders.Tile.Builder()
                .setResourcesVersion(RES_VERSION)
                .setFreshnessIntervalMillis(nextRefresh)
                .setTileTimeline(TimelineBuilders.Timeline.fromLayoutElement(Box.Builder().setWidth(expand()).setHeight(expand()).addContent(layout).build()))
                .build(),
        )
    }

    @Suppress("OVERRIDE_DEPRECATION")
    override fun onTileResourcesRequest(req: RequestBuilders.ResourcesRequest) = resources()
}

/** Count straight from the tile: tap +1; the count syncs to the phone. */
class TasbeehTileService : TileService() {
    override fun onTileRequest(req: RequestBuilders.TileRequest): ListenableFuture<TileBuilders.Tile> {
        Store.init(this)
        if (req.currentState.lastClickableId == "inc") {
            val t = Store.tasbeeh.value.value
            Store.changeTasbeeh(t.copy(count = t.count + 1))
            Sync.init(this)
            Sync.publishTasbeeh()
        }
        val t = Store.tasbeeh.value.value
        val dp = req.deviceConfiguration
        val inc = Button.Builder(this, ModifiersBuilders.Clickable.Builder().setId("inc").setOnClick(ActionBuilders.LoadAction.Builder().build()).build())
            .setTextContent("+1")
            .setButtonColors(ButtonColors.primaryButtonColors(colors()))
            .build()
        val layout = PrimaryLayout.Builder(dp)
            .setPrimaryLabelTextContent(text(this, t.transliteration.ifBlank { "Tasbeeh" }, Typography.TYPOGRAPHY_CAPTION1, primaryColor()))
            .setContent(
                Column.Builder()
                    .addContent(text(this, t.count.toString(), Typography.TYPOGRAPHY_DISPLAY1))
                    .addContent(text(this, if (t.target > 0) "${t.count % t.target} of ${t.target} this round" else "Tap +1 to count", Typography.TYPOGRAPHY_CAPTION2, 0xFFB8C7CD.toInt()))
                    .addContent(Spacer.Builder().setHeight(dp(6f)).build())
                    .addContent(inc)
                    .build(),
            )
            .setPrimaryChipContent(chip(this, dp, "Open", "tasbeeh"))
            .build()
        return Futures.immediateFuture(
            TileBuilders.Tile.Builder()
                .setResourcesVersion(RES_VERSION)
                .setTileTimeline(TimelineBuilders.Timeline.fromLayoutElement(layout))
                .build(),
        )
    }

    @Suppress("OVERRIDE_DEPRECATION")
    override fun onTileResourcesRequest(req: RequestBuilders.ResourcesRequest) = resources()
}

private fun chip(context: Context, dp: DeviceParameters, label: String, route: String) =
    CompactChip.Builder(context, label, openApp(context, route), dp)
        .setChipColors(ChipColors.primaryChipColors(colors()))
        .build()
