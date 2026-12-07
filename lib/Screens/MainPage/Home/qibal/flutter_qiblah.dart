import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart';

import 'utils.dart';
import '../../../../Helper/preference/saved_preferences.dart';

enum CompassSupportStatus {
  checking,
  supported,
  unsupported,
  needsCalibration,
  unknownError,
}

class LocationStatus {
  final bool enabled;
  final LocationPermission status;

  const LocationStatus(this.enabled, this.status);
}

class QiblahDirection {
  final double qiblah;
  final double direction;
  final double offset;
  final double? accuracy;
  final double? latitude;
  final double? longitude;

  const QiblahDirection({
    required this.qiblah,
    required this.direction,
    required this.offset,
    this.accuracy,
    this.latitude,
    this.longitude,
  });

  /// Degrees to turn (shortest path). 0 = facing Qibla.
  double get degreesToQibla {
    var diff = offset - direction;
    while (diff > 180) {
      diff -= 360;
    }
    while (diff < -180) {
      diff += 360;
    }
    return diff;
  }

  bool get isFacingQibla => degreesToQibla.abs() < 8;

  /// flutter_compass reports accuracy in degrees. On iOS it comes from the
  /// system; on Android it is 15 / 30 / 45 for high / medium / low sensor
  /// status, and null while the status is unknown or unreliable.
  bool get needsCalibration {
    final a = accuracy;
    if (a == null) return false;
    return a >= (Platform.isAndroid ? 45 : 25);
  }
}

enum QiblahErrorType {
  compassUnsupported,
  compassError,
  locationError,
}

class QiblahError implements Exception {
  final QiblahErrorType type;
  final String message;

  const QiblahError(this.type, this.message);

  @override
  String toString() => message;
}

/// Helpers for Qibla (no long-lived singleton stream — UI listens to sensors directly).
class FlutterQiblah {
  FlutterQiblah._();

  static const _sensors = MethodChannel('iqra/qibla_sensors');

  /// Asks the OS which sensors exist instead of timing the first compass
  /// event: slow sensors used to miss a 3 s deadline and be called
  /// unsupported, while phones with no magnetometer passed because
  /// flutter_compass still emits a constant heading of 0 for them.
  /// A compass that exists but never reports is caught by the compass
  /// screen's own timeout.
  static Future<CompassSupportStatus> checkCompassSupport() async {
    if (FlutterCompass.events == null) return CompassSupportStatus.unsupported;
    if (!Platform.isAndroid) return CompassSupportStatus.supported;
    try {
      final caps = await _sensors.invokeMapMethod<String, bool>('capabilities');
      if (caps == null) return CompassSupportStatus.supported;
      final hasMagnetometer = caps['magnetometer'] ?? false;
      final hasRotationVector = caps['rotationVector'] ?? false;
      final hasAccelerometer = caps['accelerometer'] ?? false;
      if (!hasMagnetometer) return CompassSupportStatus.unsupported;
      if (!hasRotationVector && !hasAccelerometer) {
        return CompassSupportStatus.unsupported;
      }
      return CompassSupportStatus.supported;
    } on MissingPluginException {
      return CompassSupportStatus.supported;
    } catch (_) {
      return CompassSupportStatus.unknownError;
    }
  }

  /// Degrees to add to an Android compass heading (magnetic north) to get a
  /// heading from true north, which is what the Qibla bearing uses.
  /// iOS headings are already true headings, so this is 0 there.
  static Future<double> magneticDeclination(Position position) async {
    if (!Platform.isAndroid) return 0;
    try {
      final value = await _sensors.invokeMethod<double>('declination', {
        'latitude': position.latitude,
        'longitude': position.longitude,
        'altitude': position.altitude,
      });
      return value ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<LocationPermission> requestPermissions() =>
      Geolocator.requestPermission();

  static Future<LocationStatus> checkLocationStatus() async {
    final status = await Geolocator.checkPermission();
    final enabled = await Geolocator.isLocationServiceEnabled();
    return LocationStatus(enabled, status);
  }

  static Future<bool> openLocationSettings() =>
      Geolocator.openLocationSettings();

  static Future<bool> openAppSettings() => Geolocator.openAppSettings();

  static Future<Position?> resolvePosition() async {
    final savedLat = await SavedPrefernces.getLat();
    final savedLng = await SavedPrefernces.getLng();
    Position? best;

    if (savedLat != 0.0 && savedLng != 0.0) {
      best = _createPosition(savedLat, savedLng);
    }

    try {
      final lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null) best = lastKnown;
    } catch (_) {}

    try {
      final current = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 10),
        ),
      );
      best = current;
      await SavedPrefernces.setLat(current.latitude);
      await SavedPrefernces.setLng(current.longitude);
    } catch (_) {}

    return best;
  }

  /// [heading] is the raw compass heading; [declination] converts it to
  /// true north (see [magneticDeclination]).
  static QiblahDirection buildDirection({
    required double heading,
    required Position position,
    double declination = 0,
    double? accuracy,
  }) {
    final h = _normalize(heading + declination);
    final offset =
        Utils.getOffsetFromNorth(position.latitude, position.longitude);
    // Same formula as classic flutter_qiblah: needle rotation uses -qiblah.
    final qiblah = _normalize(h + (360 - offset));
    return QiblahDirection(
      qiblah: qiblah,
      direction: h,
      offset: offset,
      accuracy: accuracy,
      latitude: position.latitude,
      longitude: position.longitude,
    );
  }

  static double _normalize(double value) {
    var v = value % 360;
    if (v < 0) v += 360;
    return v;
  }

  static Position _createPosition(double lat, double lng) {
    return Position(
      latitude: lat,
      longitude: lng,
      timestamp: DateTime.now(),
      accuracy: 0.0,
      altitude: 0.0,
      heading: 0.0,
      speed: 0.0,
      speedAccuracy: 0.0,
      altitudeAccuracy: 0.0,
      headingAccuracy: 0.0,
    );
  }

  /// No-op kept for old call sites.
  Future<void> dispose() async {}
}

double shortestAngleDelta(double fromDeg, double toDeg) {
  var delta = (toDeg - fromDeg) % 360;
  if (delta > 180) delta -= 360;
  if (delta < -180) delta += 360;
  return delta;
}

double degToRad(double deg) => deg * math.pi / 180;
