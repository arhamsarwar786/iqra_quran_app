import 'dart:async';
import 'dart:math' show pi;

import 'package:flutter/material.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';

import '../../../../Provider/theme_provider.dart';
import 'flutter_qiblah.dart';
import 'utils.dart';

class QiblaMessageView extends StatelessWidget {
  const QiblaMessageView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    required this.color,
    this.primaryLabel,
    this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
  });

  final IconData icon;
  final String title;
  final String message;
  final Color color;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 72, color: color.withValues(alpha: 0.55)),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14.5,
                height: 1.45,
                color: Colors.grey[700],
              ),
            ),
            if (primaryLabel != null && onPrimary != null) ...[
              const SizedBox(height: 22),
              ElevatedButton(
                onPressed: onPrimary,
                style: ElevatedButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
                  shape: const StadiumBorder(),
                ),
                child: Text(primaryLabel!),
              ),
            ],
            if (secondaryLabel != null && onSecondary != null) ...[
              const SizedBox(height: 10),
              TextButton(
                onPressed: onSecondary,
                child: Text(secondaryLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class QiblahCompass extends StatefulWidget {
  const QiblahCompass({super.key});

  @override
  State<QiblahCompass> createState() => _QiblahCompassState();
}

class _QiblahCompassState extends State<QiblahCompass> {
  final _locationStreamController =
      StreamController<LocationStatus>.broadcast();

  Stream<LocationStatus> get stream => _locationStreamController.stream;

  @override
  void initState() {
    super.initState();
    _checkLocationStatus();
  }

  @override
  void dispose() {
    _locationStreamController.close();
    super.dispose();
  }

  Future<void> _checkLocationStatus() async {
    try {
      var locationStatus = await FlutterQiblah.checkLocationStatus();

      if (!locationStatus.enabled) {
        if (!_locationStreamController.isClosed) {
          _locationStreamController.add(locationStatus);
        }
        return;
      }

      if (locationStatus.status == LocationPermission.denied) {
        await FlutterQiblah.requestPermissions();
        locationStatus = await FlutterQiblah.checkLocationStatus();
      }

      if (!_locationStreamController.isClosed) {
        _locationStreamController.add(locationStatus);
      }
    } catch (e) {
      if (!_locationStreamController.isClosed) {
        _locationStreamController.addError(e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();

    return Container(
      alignment: Alignment.center,
      color: themeProvider.selectedSecondary,
      child: StreamBuilder<LocationStatus>(
        stream: stream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: themeProvider.selectedTheme),
                  const SizedBox(height: 14),
                  const Text('Checking location…'),
                ],
              ),
            );
          }

          if (snapshot.hasError) {
            return QiblaMessageView(
              icon: Icons.location_off_rounded,
              title: 'Location error',
              message: snapshot.error.toString(),
              color: themeProvider.selectedTheme,
              primaryLabel: 'Retry',
              onPrimary: _checkLocationStatus,
            );
          }

          final status = snapshot.data;
          if (status == null) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!status.enabled) {
            return QiblaMessageView(
              icon: Icons.gps_off_rounded,
              title: 'Location is turned off',
              message:
                  'Turn on GPS / Location services so we can calculate Qibla from your position.',
              color: themeProvider.selectedTheme,
              primaryLabel: 'Open location settings',
              onPrimary: () async {
                await FlutterQiblah.openLocationSettings();
                await _checkLocationStatus();
              },
              secondaryLabel: 'Retry',
              onSecondary: _checkLocationStatus,
            );
          }

          switch (status.status) {
            case LocationPermission.always:
            case LocationPermission.whileInUse:
              return const QiblahCompassWidget();
            case LocationPermission.denied:
              return QiblaMessageView(
                icon: Icons.location_disabled_rounded,
                title: 'Location permission needed',
                message:
                    'Allow location access to show the correct Qibla direction for your area.',
                color: themeProvider.selectedTheme,
                primaryLabel: 'Allow location',
                onPrimary: _checkLocationStatus,
              );
            case LocationPermission.deniedForever:
              return QiblaMessageView(
                icon: Icons.lock_outline_rounded,
                title: 'Permission permanently denied',
                message:
                    'Location permission is blocked. Open app settings and enable Location for IQRA QURAN.',
                color: themeProvider.selectedTheme,
                primaryLabel: 'Open app settings',
                onPrimary: () async {
                  await FlutterQiblah.openAppSettings();
                  await _checkLocationStatus();
                },
              );
            default:
              return QiblaMessageView(
                icon: Icons.location_searching_rounded,
                title: 'Enable location permission',
                message: 'Location access is required for Qibla.',
                color: themeProvider.selectedTheme,
                primaryLabel: 'Retry',
                onPrimary: _checkLocationStatus,
              );
          }
        },
      ),
    );
  }
}

/// Live compass — listens to [FlutterCompass.events] directly every frame.
class QiblahCompassWidget extends StatefulWidget {
  const QiblahCompassWidget({super.key});

  @override
  State<QiblahCompassWidget> createState() => _QiblahCompassWidgetState();
}

class _QiblahCompassWidgetState extends State<QiblahCompassWidget> {
  /// How long to wait for a first compass reading before telling the user
  /// the sensor is not responding.
  static const _compassTimeout = Duration(seconds: 8);

  Position? _position;
  String? _positionError;
  bool _loadingPosition = true;
  StreamSubscription<Position>? _positionSub;

  /// Converts the Android magnetic heading to true north for [_position].
  double _declination = 0;

  StreamSubscription<CompassEvent>? _compassSub;
  Timer? _compassTimer;
  double? _heading;
  double? _accuracy;
  Object? _compassError;
  bool _compassTimedOut = false;

  @override
  void initState() {
    super.initState();
    _loadPosition();
    _listenToCompass();
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _compassSub?.cancel();
    _compassTimer?.cancel();
    super.dispose();
  }

  void _listenToCompass() {
    _compassSub?.cancel();
    _compassTimer?.cancel();
    _heading = null;
    _accuracy = null;
    _compassError = null;
    _compassTimedOut = false;

    final events = FlutterCompass.events;
    if (events == null) return;

    _compassTimer = Timer(_compassTimeout, () {
      if (mounted && _heading == null) setState(() => _compassTimedOut = true);
    });
    _compassSub = events.listen(
      (event) {
        final heading = event.heading;
        if (heading == null || !mounted) return;
        _compassTimer?.cancel();
        setState(() {
          _heading = heading;
          _accuracy = event.accuracy;
          _compassTimedOut = false;
        });
      },
      onError: (Object e) {
        _compassTimer?.cancel();
        if (mounted) setState(() => _compassError = e);
      },
    );
  }

  void _retryCompass() => setState(_listenToCompass);

  Future<void> _usePosition(Position p) async {
    final declination = await FlutterQiblah.magneticDeclination(p);
    if (!mounted) return;
    setState(() {
      _position = p;
      _declination = declination;
    });
  }

  Future<void> _loadPosition() async {
    setState(() {
      _loadingPosition = true;
      _positionError = null;
    });

    final pos = await FlutterQiblah.resolvePosition();
    if (!mounted) return;

    if (pos == null) {
      setState(() {
        _loadingPosition = false;
        _positionError =
            'Could not get your location. Enable GPS and try again.';
      });
      return;
    }

    await _usePosition(pos);
    if (!mounted) return;
    setState(() => _loadingPosition = false);

    // Keep refining location if user moves; compass heading updates separately.
    // Errors (e.g. GPS switched off) keep the last good position.
    _positionSub?.cancel();
    _positionSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        distanceFilter: 50,
      ),
    ).listen(_usePosition, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final size = MediaQuery.of(context).size;
    final compassSize = size.width * 0.85;

    if (_loadingPosition) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: themeProvider.selectedTheme),
            const SizedBox(height: 16),
            const Text('Getting your location…',
                style: TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      );
    }

    if (_positionError != null || _position == null) {
      return QiblaMessageView(
        icon: Icons.location_off_rounded,
        title: 'Location needed',
        message: _positionError ?? 'Unknown location error',
        color: themeProvider.selectedTheme,
        primaryLabel: 'Retry',
        onPrimary: _loadPosition,
      );
    }

    if (FlutterCompass.events == null) {
      return QiblaMessageView(
        icon: Icons.compass_calibration_outlined,
        title: 'Compass not available',
        message:
            'This device does not expose a compass sensor. Live Qibla cannot run here.',
        color: themeProvider.selectedTheme,
        primaryLabel: 'Go back',
        onPrimary: () => Navigator.pop(context),
      );
    }

    final position = _position!;

    return Container(
      height: size.height,
      width: size.width,
      decoration: BoxDecoration(
        image: const DecorationImage(
          image: AssetImage('assets/images/BgImage.png'),
          fit: BoxFit.cover,
        ),
        color: Colors.grey[100],
      ),
      child: Builder(
        builder: (context) {
          if (_compassError != null) {
            return QiblaMessageView(
              icon: Icons.error_outline_rounded,
              title: 'Compass error',
              message: _compassError.toString(),
              color: themeProvider.selectedTheme,
              primaryLabel: 'Try again',
              onPrimary: _retryCompass,
            );
          }

          final heading = _heading;
          if (heading == null && _compassTimedOut) {
            final qibla =
                Utils.getOffsetFromNorth(position.latitude, position.longitude)
                    .toStringAsFixed(0);
            return QiblaMessageView(
              icon: Icons.sensors_off_rounded,
              title: 'Compass not responding',
              message:
                  'The compass sensor has not sent a reading. Move away from metal and magnets, move the phone in a figure‑8, then try again.\n\nFrom your location the Qibla is $qibla° clockwise from north.',
              color: themeProvider.selectedTheme,
              primaryLabel: 'Try again',
              onPrimary: _retryCompass,
              secondaryLabel: 'Go back',
              onSecondary: () => Navigator.pop(context),
            );
          }

          if (heading == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: themeProvider.selectedTheme),
                  const SizedBox(height: 16),
                  const Text(
                    'Waiting for compass…',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Hold phone flat and move it in a figure‑8',
                    style: TextStyle(color: Colors.grey[600], fontSize: 13),
                  ),
                ],
              ),
            );
          }

          final direction = FlutterQiblah.buildDirection(
            heading: heading,
            position: position,
            declination: _declination,
            accuracy: _accuracy,
          );

          final turn = direction.degreesToQibla;
          final turnAbs = turn.abs().toStringAsFixed(0);
          final turnLabel = direction.isFacingQibla
              ? 'Facing Qibla'
              : (turn > 0 ? 'Turn right $turnAbs°' : 'Turn left $turnAbs°');

          return Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Align your phone flat',
                style: TextStyle(
                  color: themeProvider.selectedTheme.withValues(alpha: 0.75),
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (direction.needsCalibration) ...[
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: Colors.orange.withValues(alpha: 0.35)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.sync_problem_rounded,
                            color: Colors.orange, size: 22),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Compass needs calibration. Move your phone in a figure‑8 away from metal.',
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.35,
                              color: Color(0xFF8A5A00),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 28),
              SizedBox(
                width: compassSize,
                height: compassSize,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Rotate so the Kaaba needle points toward Qibla relative to phone.
                    Transform.rotate(
                      angle: direction.qiblah * (pi / 180) * -1,
                      alignment: Alignment.center,
                      child: Image.asset(
                        'assets/images/qiblaFinal.png',
                        fit: BoxFit.cover,
                        width: compassSize * 0.85,
                        height: compassSize * 0.85,
                      ),
                    ),
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: direction.isFacingQibla
                            ? Colors.green
                            : themeProvider.selectedTheme,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.5),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 4,
                          )
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 40),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
                decoration: BoxDecoration(
                  color: themeProvider.selectedSecondary,
                  borderRadius: BorderRadius.circular(40),
                  border: direction.isFacingQibla
                      ? Border.all(color: Colors.green, width: 2)
                      : null,
                ),
                child: Column(
                  children: [
                    Text(
                      turnLabel,
                      style: TextStyle(
                        color: direction.isFacingQibla
                            ? Colors.green.shade700
                            : themeProvider.selectedTheme,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Heading ${direction.direction.toStringAsFixed(0)}°  •  Qibla ${direction.offset.toStringAsFixed(0)}°',
                      style: TextStyle(
                        color: Colors.grey[600],
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
