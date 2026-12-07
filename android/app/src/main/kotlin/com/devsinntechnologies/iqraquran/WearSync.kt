package com.devsinntechnologies.iqraquran

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import androidx.core.app.NotificationCompat
import com.google.android.gms.tasks.Tasks
import com.google.android.gms.wearable.DataClient
import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.MessageClient
import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

/**
 * Phone side of the phone ⇄ watch sync (see wear/SYNC.md).
 *
 * While the Flutter engine is alive this bridge forwards watch changes to
 * Dart (lib/Services/wear_sync.dart), which applies them through the app's
 * providers. When the engine isn't running, [PhoneWearListenerService]
 * applies them straight to the app's shared preferences via [WearPrefs].
 */
class WearSync private constructor(
    private val context: Context,
    val engine: FlutterEngine,
    private val channel: MethodChannel,
) : MethodChannel.MethodCallHandler,
    DataClient.OnDataChangedListener,
    MessageClient.OnMessageReceivedListener {

    companion object {
        const val CHANNEL = "com.devsinntechnologies.iqraquran/wear"
        const val EXTRA_OPEN_AYAH = "iqra_open_ayah"
        private const val TAG = "WearSync"

        /** The bridge while a Flutter engine is alive; the listener service stays out of the way then. */
        @Volatile
        var active: WearSync? = null
            private set

        /** "36:12" from the intent that launched the app, until Dart takes it. */
        @Volatile
        var pendingAyah: String? = null

        /** Whether the app is on screen (set by MainActivity). */
        @Volatile
        var appVisible = false

        /** Attaches to [engine] once; activity re-creation with the same cached engine reuses it. */
        fun attach(context: Context, engine: FlutterEngine) {
            if (active?.engine === engine) return
            active?.detach()
            val channel = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
            val sync = WearSync(context.applicationContext, engine, channel)
            channel.setMethodCallHandler(sync)
            sync.start()
            engine.addEngineLifecycleListener(object : FlutterEngine.EngineLifecycleListener {
                override fun onPreEngineRestart() {}
                override fun onEngineWillDestroy() {
                    if (active === sync) sync.detach()
                }
            })
        }

        /** Opens a verse sent from the watch: in the app if it's alive, else by launching it. */
        fun openAyah(context: Context, ayah: String) {
            val sync = active
            if (sync != null && appVisible) {
                sync.invoke("openAyah", ayah)
                return
            }
            launchApp(context, ayah)
        }

        /**
         * Starting an activity from the background is only allowed with the
         * "display over other apps" permission; otherwise a notification lets
         * the user open the verse with one tap.
         */
        private fun launchApp(context: Context, ayah: String) {
            val intent = Intent(context, MainActivity::class.java)
                .putExtra(EXTRA_OPEN_AYAH, ayah)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            val canStart = Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
                (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && Settings.canDrawOverlays(context))
            if (canStart) {
                try {
                    context.startActivity(intent)
                    return
                } catch (e: Exception) {
                    Log.w(TAG, "Couldn't open the app: $e")
                }
            }
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                nm.createNotificationChannel(
                    NotificationChannel("from_watch", "From your watch", NotificationManager.IMPORTANCE_HIGH),
                )
            }
            val pi = PendingIntent.getActivity(
                context, ayah.hashCode(), intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val parts = ayah.split(":")
            val note = NotificationCompat.Builder(context, "from_watch")
                .setSmallIcon(R.drawable.ic_stat_recitation)
                .setContentTitle("Open on your phone")
                .setContentText("Surah ${parts.getOrNull(0)}, ayah ${parts.getOrNull(1)} — tap to read")
                .setContentIntent(pi)
                .setAutoCancel(true)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .build()
            try {
                nm.notify(4100, note)
            } catch (e: SecurityException) {
                Log.w(TAG, "No notification permission: $e")
            }
        }
    }

    private val main = Handler(Looper.getMainLooper())
    private val dataClient = Wearable.getDataClient(context)
    private val messageClient = Wearable.getMessageClient(context)
    @Volatile
    private var localNodeId: String? = null

    private fun start() {
        active = this
        try {
            dataClient.addListener(this)
            messageClient.addListener(this)
            Wearable.getNodeClient(context).localNode
                .addOnSuccessListener { localNodeId = it.id }
                .addOnFailureListener { Log.i(TAG, "Wearable API unavailable: $it") }
        } catch (e: Exception) {
            Log.i(TAG, "Wearable API unavailable: $e")
        }
    }

    private fun detach() {
        try {
            dataClient.removeListener(this)
            messageClient.removeListener(this)
        } catch (_: Exception) {
        }
        channel.setMethodCallHandler(null)
        if (active === this) active = null
    }

    private fun invoke(method: String, args: Any?) {
        main.post {
            try {
                channel.invokeMethod(method, args)
            } catch (e: Exception) {
                Log.w(TAG, "Dart call $method failed: $e")
            }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "put" -> {
                val path = call.argument<String>("path")
                val json = call.argument<String>("json")
                val updatedAt = call.argument<Number>("updatedAt")?.toLong() ?: System.currentTimeMillis()
                if (path == null || json == null) {
                    result.success(false)
                    return
                }
                putWearItem(context, path, json, updatedAt)
                    .addOnSuccessListener { result.success(true) }
                    .addOnFailureListener { result.success(false) }
            }
            "snapshot" -> snapshot(result)
            "takeLaunchAyah" -> {
                val ayah = pendingAyah
                pendingAyah = null
                result.success(ayah)
            }
            else -> result.notImplemented()
        }
    }

    /** Latest watch-written tasbeeh and lastRead items, for merging when Dart starts. */
    private fun snapshot(result: MethodChannel.Result) {
        Thread {
            val out = HashMap<String, Map<String, Any>>()
            try {
                val localId = localNodeId ?: Tasks.await(Wearable.getNodeClient(context).localNode).id
                localNodeId = localId
                val buffer = Tasks.await(dataClient.dataItems)
                try {
                    for (item in buffer) {
                        val path = item.uri.path ?: continue
                        if (item.uri.host == localId) continue
                        if (path != WearPrefs.TASBEEH && path != WearPrefs.LAST_READ) continue
                        val map = DataMapItem.fromDataItem(item).dataMap
                        val json = map.getString("json") ?: continue
                        val updatedAt = map.getLong("updatedAt")
                        val previous = out[path]?.get("updatedAt") as? Long
                        if (previous == null || updatedAt > previous) {
                            out[path] = mapOf("json" to json, "updatedAt" to updatedAt)
                        }
                    }
                } finally {
                    buffer.release()
                }
            } catch (e: Exception) {
                Log.i(TAG, "No watch data: $e")
            }
            main.post { result.success(out) }
        }.start()
    }

    override fun onDataChanged(events: DataEventBuffer) {
        // Copy out before the buffer is released.
        val changes = events.filter { it.type == DataEvent.TYPE_CHANGED }.mapNotNull { e ->
            val path = e.dataItem.uri.path ?: return@mapNotNull null
            if (!path.startsWith("/iqra/")) return@mapNotNull null
            val map = DataMapItem.fromDataItem(e.dataItem).dataMap
            Change(e.dataItem.uri.host, path, map.getString("json") ?: return@mapNotNull null, map.getLong("updatedAt"))
        }
        if (changes.isEmpty()) return
        val known = localNodeId
        if (known != null) {
            forward(changes, known)
        } else {
            Wearable.getNodeClient(context).localNode.addOnSuccessListener {
                localNodeId = it.id
                forward(changes, it.id)
            }
        }
    }

    private fun forward(changes: List<Change>, localId: String) {
        for (c in changes) {
            if (c.host == localId) continue // our own write
            invoke("remoteChanged", mapOf("path" to c.path, "json" to c.json, "updatedAt" to c.updatedAt))
        }
    }

    override fun onMessageReceived(event: MessageEvent) {
        when (event.path) {
            WearPrefs.REQUEST_SYNC -> invoke("republish", null)
            WearPrefs.OPEN_AYAH -> openAyah(context, String(event.data, Charsets.UTF_8))
        }
    }

    private data class Change(val host: String?, val path: String, val json: String, val updatedAt: Long)
}

/** Writes a data item the way SYNC.md describes. */
fun putWearItem(context: Context, path: String, json: String, updatedAt: Long) =
    PutDataMapRequest.create(path).run {
        dataMap.putString("json", json)
        dataMap.putLong("updatedAt", updatedAt)
        Wearable.getDataClient(context).putDataItem(asPutDataRequest().setUrgent())
    }

/**
 * The Flutter app's shared preferences, read and written natively for when
 * the engine isn't running. Encoding matches shared_preferences_android's
 * legacy store: keys prefixed "flutter.", ints as Long, Strings as is.
 */
object WearPrefs {
    const val TASBEEH = "/iqra/tasbeeh"
    const val LAST_READ = "/iqra/lastRead"
    const val REQUEST_SYNC = "/iqra/request-sync"
    const val OPEN_AYAH = "/iqra/open-ayah"

    private const val FILE = "FlutterSharedPreferences"
    private const val P = "flutter."

    /** Payloads Dart last published, republished on /iqra/request-sync. */
    private val OUTGOING = mapOf(
        "settings" to "/iqra/settings",
        "location" to "/iqra/location",
        "tasbeeh" to TASBEEH,
        "lastRead" to LAST_READ,
        "dailyAyah" to "/iqra/dailyAyah",
    )

    /** Verses per surah, for the lastRead "count" the reader expects. */
    private val AYAHS = intArrayOf(
        7, 286, 200, 176, 120, 165, 206, 75, 129, 109, 123, 111, 43, 52, 99, 128, 111, 110, 98, 135,
        112, 78, 118, 64, 77, 227, 93, 88, 69, 60, 34, 30, 73, 54, 45, 83, 182, 88, 75, 85,
        54, 53, 89, 59, 37, 35, 38, 29, 18, 45, 60, 49, 62, 55, 78, 96, 29, 22, 24, 13,
        14, 11, 11, 18, 12, 12, 30, 52, 52, 44, 28, 28, 20, 56, 40, 31, 50, 40, 46, 42,
        29, 19, 36, 25, 22, 17, 19, 26, 30, 20, 15, 21, 11, 8, 8, 19, 5, 8, 8, 11,
        11, 8, 3, 9, 5, 4, 7, 3, 6, 3, 5, 4, 5, 6,
    )

    private fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    private fun json(p: SharedPreferences, key: String): JSONObject? =
        p.getString(P + key, null)?.let { runCatching { JSONObject(it) }.getOrNull() }

    private fun dhikrKey(o: JSONObject): String {
        val no = o.optString("no")
        return if (no.isNotEmpty() && no != "null") "no:$no" else "ar:${o.optString("arabic")}"
    }

    /**
     * SYNC.md tasbeeh merge. Returns true when [remote] should replace [local].
     * Mirrors WearSync._remoteWins in Dart.
     */
    fun remoteTasbeehWins(local: JSONObject?, remote: JSONObject, remoteAt: Long): Boolean {
        if (local == null) return true
        if (dhikrKey(local) == dhikrKey(remote) && local.optString("day") == remote.optString("day")) {
            val lr = local.optLong("resetAt")
            val rr = remote.optLong("resetAt")
            if (rr != lr) return rr > lr
            return remote.optInt("count") > local.optInt("count")
        }
        return remoteAt > local.optLong("updatedAt")
    }

    /** The phone's current tasbeeh state in SYNC.md form (what Dart keeps in wear_tasbeeh_state). */
    private fun localTasbeeh(p: SharedPreferences): JSONObject? {
        json(p, "wear_tasbeeh_state")?.let { return it }
        val selected = json(p, "selected_tasbeeh") ?: return null
        return JSONObject()
            .put("no", selected.optString("No"))
            .put("arabic", selected.optString("Arabic"))
            .put("count", p.getLong(P + "tasbeeh_count", 0L).toInt())
            .put("day", "")
            .put("resetAt", p.getLong(P + "tasbeeh_reset_at", 0L))
            .put("updatedAt", 0L)
    }

    fun applyTasbeeh(context: Context, payload: String, updatedAt: Long) {
        val remote = runCatching { JSONObject(payload) }.getOrNull() ?: return
        val p = prefs(context)
        val local = localTasbeeh(p)
        if (!remoteTasbeehWins(local, remote, updatedAt)) return

        val edit = p.edit()
        val sameDhikr = local != null && dhikrKey(local) == dhikrKey(remote)
        if (!sameDhikr) {
            val no = remote.optString("no")
            edit.putString(
                P + "selected_tasbeeh",
                JSONObject()
                    .put("No", if (no.isEmpty()) JSONObject.NULL else no)
                    .put("Arabic", remote.optString("arabic"))
                    .put("Transliteration", remote.optString("transliteration"))
                    // Dart fills the English meaning from the asset on next start.
                    .put("English Meaning", "")
                    .put("Urdu Meaning", remote.optString("urdu"))
                    .toString(),
            )
        }
        edit.putLong(P + "tasbeeh_count", remote.optInt("count").toLong())
        edit.putLong(P + "tasbeeh_reset_at", remote.optLong("resetAt"))
        edit.putString(P + "wear_tasbeeh_state", JSONObject(payload).put("updatedAt", updatedAt).toString())
        // Dart records today's history (ObjectBox) when it next starts.
        edit.putBoolean(P + "wear_tasbeeh_bg_applied", true)
        edit.apply()
    }

    fun applyLastRead(context: Context, payload: String, updatedAt: Long) {
        val remote = runCatching { JSONObject(payload) }.getOrNull() ?: return
        val p = prefs(context)
        val localAt = json(p, "wear_lastread_state")?.optLong("updatedAt") ?: 0L
        if (updatedAt <= localAt) return
        val surah = remote.optInt("surah")
        if (surah !in 1..114) return
        val ayah = remote.optInt("ayah", 1).coerceAtLeast(1)
        p.edit()
            .putString(
                P + "lastRead",
                JSONObject()
                    .put("type", "surah")
                    .put("id", surah)
                    .put("name", remote.optString("name"))
                    .put("count", AYAHS[surah - 1].toString())
                    .put("lastReadAyat", ayah)
                    .toString(),
            )
            .putString(P + "wear_lastread_state", JSONObject(payload).put("updatedAt", updatedAt).toString())
            .apply()
    }

    /** Re-sends everything Dart last published (the watch asked for a sync while the app was closed). */
    fun republishCached(context: Context) {
        val p = prefs(context)
        for ((name, path) in OUTGOING) {
            val out = json(p, "wear_out_$name") ?: continue
            val payload = out.optString("json")
            if (payload.isEmpty()) continue
            runCatching { Tasks.await(putWearItem(context, path, payload, out.optLong("updatedAt"))) }
        }
    }
}
