package com.devsinntechnologies.iqraquran.wear.sync

import android.content.Context
import android.net.Uri
import android.util.Log
import com.devsinntechnologies.iqraquran.wear.data.LastRead
import com.devsinntechnologies.iqraquran.wear.data.Place
import com.devsinntechnologies.iqraquran.wear.data.Settings
import com.devsinntechnologies.iqraquran.wear.data.Store
import com.devsinntechnologies.iqraquran.wear.data.TasbeehState
import com.devsinntechnologies.iqraquran.wear.tiles.Refresh
import com.google.android.gms.wearable.DataItem
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await
import org.json.JSONObject

/**
 * Phone ⇄ watch sync over the Wearable Data Layer. The contract (paths,
 * payloads, merge rules) is in wear/SYNC.md; the phone side lives in the
 * Flutter app (android/app/.../WearSync.kt, lib/Services/wear_sync.dart).
 */
object Sync {
    const val SETTINGS = "/iqra/settings"
    const val LOCATION = "/iqra/location"
    const val TASBEEH = "/iqra/tasbeeh"
    const val LAST_READ = "/iqra/lastRead"
    const val DAILY_AYAH = "/iqra/dailyAyah"
    const val REQUEST_SYNC = "/iqra/request-sync"
    const val OPEN_AYAH = "/iqra/open-ayah"

    private const val TAG = "IqraSync"
    private lateinit var app: Context
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var tasbeehJob: Job? = null
    private var localNode: String? = null

    fun init(context: Context) {
        app = context.applicationContext
    }

    /** Pulls what the phone already published, and asks it for a fresh copy. */
    fun start() = scope.launch {
        runCatching {
            localNode = Wearable.getNodeClient(app).localNode.await().id
            val items = Wearable.getDataClient(app).getDataItems(Uri.parse("wear://*/iqra"), 1 /* prefix */).await()
            try {
                items.forEach { apply(it) }
            } finally {
                items.release()
            }
            message(REQUEST_SYNC, ByteArray(0))
        }.onFailure { Log.i(TAG, "Phone sync unavailable: ${it.message}") }
    }

    /** Count changes are sent at most every 400 ms; the latest value always goes. */
    fun publishTasbeeh() {
        tasbeehJob?.cancel()
        tasbeehJob = scope.launch {
            delay(400)
            val (t, at) = Store.tasbeeh.value
            put(TASBEEH, t.toJson(), at)
        }
    }

    fun publishLastRead() = scope.launch {
        val (l, at) = Store.lastRead.value
        if (l != null) put(LAST_READ, l.toJson(), at)
    }

    /** Opens a verse in the phone app. Returns false when no phone is connected. */
    suspend fun openOnPhone(surah: Int, ayah: Int): Boolean = runCatching {
        message(OPEN_AYAH, "$surah:$ayah".toByteArray()) > 0
    }.getOrDefault(false)

    private suspend fun put(path: String, json: JSONObject, at: Long) {
        runCatching {
            val req = PutDataMapRequest.create(path).apply {
                dataMap.putString("json", json.toString())
                dataMap.putLong("updatedAt", at)
            }.asPutDataRequest().setUrgent()
            Wearable.getDataClient(app).putDataItem(req).await()
        }.onFailure { Log.i(TAG, "put $path failed: ${it.message}") }
    }

    private suspend fun message(path: String, data: ByteArray): Int {
        val nodes = Wearable.getNodeClient(app).connectedNodes.await()
        nodes.forEach { Wearable.getMessageClient(app).sendMessage(it.id, path, data).await() }
        return nodes.size
    }

    /** Applies an item written by the phone. Items this watch wrote are ignored. */
    suspend fun apply(item: DataItem) {
        val me = localNode ?: runCatching { Wearable.getNodeClient(app).localNode.await().id }.getOrNull()?.also { localNode = it }
        if (item.uri.host == me) return
        val map = DataMapItem.fromDataItem(item).dataMap
        val json = runCatching { JSONObject(map.getString("json") ?: return) }.getOrNull() ?: return
        val at = map.getLong("updatedAt", 0L)
        Store.markPhoneSeen()
        when (item.uri.path) {
            SETTINGS -> if (at >= Store.settings.value.updatedAt) Store.setSettings(Settings.from(json), at)
            LOCATION -> Place.from(json)?.let { if (at >= Store.place.value.updatedAt) Store.setPlace(it, at) }
            DAILY_AYAH -> Store.setDailyAyah(json)
            LAST_READ -> LastRead.from(json)?.let { if (at > Store.lastRead.value.updatedAt) Store.setLastRead(it, at) }
            TASBEEH -> TasbeehState.from(json)?.let { mergeTasbeeh(it, at) }
        }
        Refresh.all(app)
    }

    /**
     * wear/SYNC.md, the same rule as the phone (lib/Services/wear_sync.dart):
     * same dhikr and same day → the newer reset wins, else the larger count;
     * otherwise the newer change wins. `day` is the date of the last change.
     */
    private fun mergeTasbeeh(remote: TasbeehState, at: Long) {
        val (local, localAt) = Store.tasbeeh.value
        val merged: TasbeehState? = if (local.sameDhikr(remote) && local.day == remote.day) {
            when {
                remote.resetAt > local.resetAt -> remote.copy(target = local.target)
                local.resetAt > remote.resetAt -> null
                remote.count > local.count -> local.copy(count = remote.count)
                else -> null
            }
        } else if (at > localAt) {
            remote.copy(target = local.target)
        } else null
        if (merged != null) Store.setTasbeeh(merged, maxOf(at, localAt))
    }
}
