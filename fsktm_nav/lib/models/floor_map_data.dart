import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class BleBeaconNode {
  final String id;
  final String macAddress;
  final int txPower;
  final LatLng position;

  const BleBeaconNode({
    required this.id,
    required this.macAddress,
    required this.txPower,
    required this.position,
  });
}

class FloorMapData {
  final List<Polygon> roomPolygons;
  final List<Polygon> walkwayPolygons;
  final List<Polyline> pathPolylines;
  final List<List<LatLng>> rawPathSegments;
  final List<Marker> roomLabels;
  final Map<String, LatLng> destinations;
  final List<BleBeaconNode> beacons;

  const FloorMapData({
    required this.roomPolygons,
    required this.walkwayPolygons,
    required this.pathPolylines,
    required this.rawPathSegments,
    required this.roomLabels,
    required this.destinations,
    required this.beacons,
  });
}