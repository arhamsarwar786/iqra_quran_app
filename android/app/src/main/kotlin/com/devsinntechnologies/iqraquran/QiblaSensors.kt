package com.devsinntechnologies.iqraquran

import android.content.Context
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorManager
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Facts about the device the Qibla compass needs and flutter_compass does not
 * expose:
 *
 * - Which sensors exist. Without a magnetometer flutter_compass still emits a
 *   heading, a constant 0, so the screen shows a frozen needle instead of
 *   saying the phone has no compass.
 * - Magnetic declination. Android headings point to magnetic north, but the
 *   Qibla bearing is measured from true north. The gap is a few degrees in
 *   much of the world and over 20 degrees in places such as southern Africa
 *   and South America.
 */
class QiblaSensors(private val context: Context) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL = "iqra/qibla_sensors"
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "capabilities" -> {
                val sm = context.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
                result.success(
                    mapOf(
                        "magnetometer" to (sm?.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD) != null),
                        "accelerometer" to (sm?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) != null),
                        "rotationVector" to (sm?.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR) != null),
                    ),
                )
            }
            "declination" -> {
                val lat = call.argument<Double>("latitude")
                val lng = call.argument<Double>("longitude")
                if (lat == null || lng == null) {
                    result.error("bad_args", "latitude and longitude are required", null)
                    return
                }
                val alt = call.argument<Double>("altitude") ?: 0.0
                val field = GeomagneticField(
                    lat.toFloat(), lng.toFloat(), alt.toFloat(), System.currentTimeMillis(),
                )
                result.success(field.declination.toDouble())
            }
            else -> result.notImplemented()
        }
    }
}
