import 'dart:math' show atan2, cos, sin, tan;

import 'package:vector_math/vector_math.dart' show degrees, radians;

class Utils {
  // The Kaaba.
  static final _kaabaLat = radians(21.422487);
  static final _kaabaLng = radians(39.826206);

  /// Great-circle bearing from the given point to the Kaaba, in degrees
  /// clockwise from true north, always in 0..360.
  static double getOffsetFromNorth(
      double currentLatitude, double currentLongitude) {
    final lat = radians(currentLatitude);
    final dLng = _kaabaLng - radians(currentLongitude);
    final bearing = degrees(atan2(
      sin(dLng),
      cos(lat) * tan(_kaabaLat) - sin(lat) * cos(dLng),
    ));
    return (bearing + 360) % 360;
  }
}
