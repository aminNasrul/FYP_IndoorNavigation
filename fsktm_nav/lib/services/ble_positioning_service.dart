import 'dart:async';
import 'dart:math';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:latlong2/latlong.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/floor_map_data.dart';
import 'routing_service.dart';

class BlePositioningService {
  final List<BleBeaconNode> knownBeacons;
  final List<List<LatLng>> pathSegments;
  final void Function(LatLng snappedPosition, Map<String, double> smoothedRssi) onPositionUpdated;

  final Map<String, List<int>> _rssiHistory = {};
  LatLng? _lastSmoothPos;
  StreamSubscription<List<ScanResult>>? _scanSub;

  BlePositioningService({
    required this.knownBeacons,
    required this.pathSegments,
    required this.onPositionUpdated,
  });

  Future<void> startLiveScan() async {
    await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();

    _scanSub?.cancel();
    _scanSub = FlutterBluePlus.scanResults.listen((results) {
      for (final r in results) {
        final mac = r.device.remoteId.str.toUpperCase();
        final matched = knownBeacons.where((b) => b.macAddress.toUpperCase() == mac);
        if (matched.isNotEmpty) {
          _recordRssi(matched.first.id, r.rssi);
        }
      }
      _recomputePosition(isSim: false);
    });

    await FlutterBluePlus.startScan(continuousUpdates: true);
  }

  void updateSimulatedRssi(Map<String, int> simulatedReadings) {
    simulatedReadings.forEach((beaconId, rssi) {
      if (rssi < 0 && rssi >= -100) {
        _rssiHistory[beaconId] = [rssi];
      }
    });
    _recomputePosition(isSim: true);
  }

  void _recordRssi(String beaconId, int rssi) {
    if (rssi >= 0 || rssi < -100) return;
    final list = _rssiHistory.putIfAbsent(beaconId, () => []);
    list.add(rssi);
    if (list.length > 5) list.removeAt(0);
  }

  void _recomputePosition({required bool isSim}) {
    double weightedLat = 0;
    double weightedLng = 0;
    double totalWeight = 0;
    final Map<String, double> smoothedMap = {};

    for (final beacon in knownBeacons) {
      final history = _rssiHistory[beacon.id];
      if (history == null || history.isEmpty) continue;

      final avgRssi = history.reduce((a, b) => a + b) / history.length;
      smoothedMap[beacon.id] = avgRssi;

      // Sharper exponent (3.0) so the strongest slider clearly dominates
      final distanceMeters = pow(10, (beacon.txPower - avgRssi) / (10 * 2.2)).toDouble();
      final clampedDist = distanceMeters.clamp(0.5, 30.0);

      final weight = 1.0 / pow(clampedDist, 3);
      weightedLat += beacon.position.latitude * weight;
      weightedLng += beacon.position.longitude * weight;
      totalWeight += weight;
    }

    if (totalWeight == 0) return;

    final rawEstimate = LatLng(weightedLat / totalWeight, weightedLng / totalWeight);
    final snapped = RoutingService.snapToNearestPath(rawEstimate, pathSegments);

    // Smooth movement in live BLE mode; direct response in SIM slider mode
    final LatLng finalPos;
    if (isSim || _lastSmoothPos == null) {
      finalPos = snapped;
    } else {
      finalPos = LatLng(
        _lastSmoothPos!.latitude + 0.35 * (snapped.latitude - _lastSmoothPos!.latitude),
        _lastSmoothPos!.longitude + 0.35 * (snapped.longitude - _lastSmoothPos!.longitude),
      );
    }
    _lastSmoothPos = finalPos;

    onPositionUpdated(finalPos, smoothedMap);
  }

  Future<void> dispose() async {
    await _scanSub?.cancel();
    await FlutterBluePlus.stopScan();
  }
}