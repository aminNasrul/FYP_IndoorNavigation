import 'dart:async';
import 'dart:math';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:sensors_plus/sensors_plus.dart';

class ArGroundPathScreen extends StatefulWidget {
  final LatLng userPosition;
  final List<LatLng> activeRoute;
  final String destinationName;
  final double remainingMeters;

  const ArGroundPathScreen({
    super.key,
    required this.userPosition,
    required this.activeRoute,
    required this.destinationName,
    required this.remainingMeters,
  });

  @override
  State<ArGroundPathScreen> createState() => _ArGroundPathScreenState();
}

class _ArGroundPathScreenState extends State<ArGroundPathScreen>
    with SingleTickerProviderStateMixin {
  CameraController? _cameraController;
  bool _cameraReady = false;

  double _headingDegrees = 0.0; // Compass direction (0 = North)
  double _pitchRadians = 0.45; // Phone tilt down toward floor (~25 deg)
  double _simulatedHeading = 0.0;

  StreamSubscription<CompassEvent>? _compassSub;
  StreamSubscription<AccelerometerEvent>? _accelSub;
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();

    _initCameraAndSensors();
  }

  Future<void> _initCameraAndSensors() async {
    // Initialize Camera on mobile devices
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      try {
        final cameras = await availableCameras();
        if (cameras.isNotEmpty) {
          _cameraController = CameraController(
            cameras.first,
            ResolutionPreset.medium,
            enableAudio: false,
          );
          await _cameraController!.initialize();
          if (mounted) setState(() => _cameraReady = true);
        }
      } catch (_) {}

      // Listen to Compass Heading
      _compassSub = FlutterCompass.events?.listen((event) {
        if (event.heading != null && mounted) {
          setState(() => _headingDegrees = event.heading!);
        }
      });

      // Listen to Accelerometer to estimate downward floor tilt
      _accelSub = accelerometerEventStream().listen((event) {
        final total = sqrt(
          event.x * event.x + event.y * event.y + event.z * event.z,
        );
        if (total > 0 && mounted) {
          // 0 when upright, ~1.57 when flat facing floor
          final tilt = acos((event.y / total).clamp(-1.0, 1.0));
          setState(() => _pitchRadians = tilt.clamp(0.15, 1.25));
        }
      });
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _compassSub?.cancel();
    _accelSub?.cancel();
    _cameraController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isMobile =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final activeHeading = isMobile ? _headingDegrees : _simulatedHeading;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Live Camera Feed (or Stylized Corridor Floor Preview on Windows Desktop)
          if (_cameraReady && _cameraController != null)
            CameraPreview(_cameraController!)
          else
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
                ),
              ),
              child: const Center(
                child: Padding(
                  padding: EdgeInsets.only(bottom: 180),
                  child: Text(
                    'Desktop Camera Preview Mode\n(Run on Android/iOS for Live Camera)',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                ),
              ),
            ),

          // 2. Game-Style Glowing Ground Path Overlay
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, _) {
              return CustomPaint(
                painter: _GroundPathPainter(
                  userPosition: widget.userPosition,
                  route: widget.activeRoute,
                  headingDegrees: activeHeading,
                  pitchRadians: _pitchRadians,
                  flowPhase: _pulseController.value,
                ),
              );
            },
          ),

          // 3. Top Destination HUD
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B).withOpacity(0.9),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.amberAccent.withOpacity(0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.map,
                            color: Colors.amberAccent,
                          ),
                          tooltip: 'Back to 2D Floor Map',
                          onPressed: () => Navigator.pop(context),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.destinationName,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                              Text(
                                widget.remainingMeters < 2.5
                                    ? 'Destination Reached!'
                                    : 'Follow the glowing trail • ${widget.remainingMeters.toStringAsFixed(1)} m',
                                style: const TextStyle(
                                  color: Colors.amberAccent,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 4. Desktop Compass Rotation Tester (Only shown when not on mobile)
          if (!isMobile)
            Positioned(
              left: 16,
              right: 16,
              bottom: 24,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.black87,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Rotate Camera Heading: ${_simulatedHeading.round()}°',
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                    Slider(
                      min: 0,
                      max: 360,
                      activeColor: Colors.amberAccent,
                      value: _simulatedHeading,
                      onChanged: (v) => setState(() => _simulatedHeading = v),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _GroundPathPainter extends CustomPainter {
  final LatLng userPosition;
  final List<LatLng> route;
  final double headingDegrees;
  final double pitchRadians;
  final double flowPhase;

  _GroundPathPainter({
    required this.userPosition,
    required this.route,
    required this.headingDegrees,
    required this.pitchRadians,
    required this.flowPhase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (route.length < 2) return;

    // Convert route LatLng points to local meters relative to userPosition
    // 1 deg lat ≈ 111,320m; 1 deg lng at UPM (3°N) ≈ 111,160m
    final headingRad = headingDegrees * pi / 180.0;
    final List<Offset> screenPoints = [];

    // Start from user's feet (0.8m forward on the floor)
    final allWorldPoints = [userPosition, ...route.skip(1)];

    for (final pt in allWorldPoints) {
      final dyNorth = (pt.latitude - userPosition.latitude) * 111320.0;
      final dxEast = (pt.longitude - userPosition.longitude) * 111160.0;

      // Rotate into camera frame (forward = Z, right = X)
      final forwardZ = dyNorth * cos(headingRad) + dxEast * sin(headingRad);
      final rightX = -dyNorth * sin(headingRad) + dxEast * cos(headingRad);

      // Only project points in front of the user (0.6m to 22m ahead)
      if (forwardZ < 0.6 || forwardZ > 22.0) continue;

      final projected = _projectFloorPoint(rightX, forwardZ, size);
      if (projected != null) screenPoints.add(projected);
    }

    // Fallback: if user is facing away from path, show subtle turn indicator
    if (screenPoints.length < 2) {
      _drawTurnAroundHint(canvas, size, headingRad);
      return;
    }

    // Build smooth path along projected floor points
    final groundPath = Path()
      ..moveTo(screenPoints.first.dx, screenPoints.first.dy);
    for (int i = 1; i < screenPoints.length; i++) {
      groundPath.lineTo(screenPoints[i].dx, screenPoints[i].dy);
    }
    // 1. Outer Neon Crimson Ground Glow
    final outerGlow = Paint()
      ..color = const Color(
        0xFFEF4444,
      ).withOpacity(0.32 + 0.12 * sin(flowPhase * 2 * pi))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 38.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
    canvas.drawPath(groundPath, outerGlow);
    // 2. Inner Golden-Amber Game Trail Ribbon
    final coreRibbon = Paint()
      ..color = const Color(0xFFFBBF24).withOpacity(0.88)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(groundPath, coreRibbon);
    // 3. Animated Flowing Light Pulses Moving Forward Along the Ground
    final metrics = groundPath.computeMetrics();
    for (final metric in metrics) {
      const spacing = 48.0;
      final offset = flowPhase * spacing;
      for (double d = offset; d < metric.length; d += spacing) {
        final tangent = metric.getTangentForOffset(d);
        if (tangent == null) continue;
        canvas.save();
        canvas.translate(tangent.position.dx, tangent.position.dy);
        canvas.rotate(-tangent.angle);
        final pulsePaint = Paint()
          ..color = Colors.white.withOpacity(0.95)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5
          ..strokeCap = StrokeCap.round;
        // Draw sleek forward chevron pulse on the floor
        final chevron = Path()
          ..moveTo(-7, -7)
          ..lineTo(5, 0)
          ..lineTo(-7, 7);
        canvas.drawPath(chevron, pulsePaint);
        canvas.restore();
      }
    }
  }

  Offset? _projectFloorPoint(double rightX, double forwardZ, Size size) {
    const double eyeHeight = 1.45; // Phone held at chest/eye height (meters)
    final double focalLength = size.height * 0.72;
    // Rotate ground point (rightX, -eyeHeight, forwardZ) by camera pitch
    final yCam = -eyeHeight * cos(pitchRadians) + forwardZ * sin(pitchRadians);
    final zCam = eyeHeight * sin(pitchRadians) + forwardZ * cos(pitchRadians);
    if (zCam <= 0.1) return null;
    final screenX = (size.width / 2) + (rightX / zCam) * focalLength;
    final screenY = (size.height * 0.55) - (yCam / zCam) * focalLength;
    return Offset(screenX, screenY);
  }

  void _drawTurnAroundHint(Canvas canvas, Size size, double headingRad) {
    if (route.length < 2) return;
    final nextPt = route[1];
    final dy = (nextPt.latitude - userPosition.latitude) * 111320.0;
    final dx = (nextPt.longitude - userPosition.longitude) * 111160.0;
    final targetBearing = atan2(dx, dy);
    var diff = (targetBearing - headingRad) * 180 / pi;
    while (diff > 180) diff -= 360;
    while (diff < -180) diff += 360;
    final textPainter = TextPainter(
      text: TextSpan(
        text: diff > 0
            ? 'Turn Right ↻ to see floor trail'
            : 'Turn Left ↺ to see floor trail',
        style: const TextStyle(
          color: Colors.amberAccent,
          fontSize: 16,
          fontWeight: FontWeight.bold,
          backgroundColor: Colors.black54,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(
      canvas,
      Offset((size.width - textPainter.width) / 2, size.height * 0.65),
    );
  }

  @override
  bool shouldRepaint(covariant _GroundPathPainter oldDelegate) => true;
}
