package com.devsinntechnologies.iqraquran

import android.util.Log
import com.google.android.gms.tasks.Tasks
import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.Wearable
import com.google.android.gms.wearable.WearableListenerService

/**
 * Receives watch changes when the app isn't running (see wear/SYNC.md).
 * While a Flutter engine is alive, [WearSync] handles everything and this
 * service does nothing, so changes are never applied twice.
 */
class PhoneWearListenerService : WearableListenerService() {

    override fun onDataChanged(events: DataEventBuffer) {
        if (WearSync.active != null) return
        // Service callbacks run on a background thread, so blocking is fine.
        val localId = try {
            Tasks.await(Wearable.getNodeClient(this).localNode).id
        } catch (e: Exception) {
            Log.w("PhoneWearListener", "No local node: $e")
            return
        }
        for (e in events) {
            if (e.type != DataEvent.TYPE_CHANGED) continue
            val item = e.dataItem
            if (item.uri.host == localId) continue
            val map = DataMapItem.fromDataItem(item).dataMap
            val json = map.getString("json") ?: continue
            val updatedAt = map.getLong("updatedAt")
            when (item.uri.path) {
                WearPrefs.TASBEEH -> WearPrefs.applyTasbeeh(this, json, updatedAt)
                WearPrefs.LAST_READ -> WearPrefs.applyLastRead(this, json, updatedAt)
            }
        }
    }

    override fun onMessageReceived(event: MessageEvent) {
        when (event.path) {
            WearPrefs.REQUEST_SYNC -> if (WearSync.active == null) WearPrefs.republishCached(this)
            // The in-app listener handles it while the engine is alive.
            WearPrefs.OPEN_AYAH -> if (WearSync.active == null) {
                WearSync.openAyah(this, String(event.data, Charsets.UTF_8))
            }
        }
    }
}
