import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_geojson/flutter_map_geojson.dart';
import 'package:latlong2/latlong.dart';
import '../models/floor_map_data.dart';

class GeoJsonLoaderService {
  static Future<FloorMapData> loadFloor(int floorNumber) async {
    final walkwaysParser = GeoJsonParser(
      defaultPolygonFillColor: const Color(0xFFE2E8F0),
      defaultPolygonBorderColor: const Color(0xFF94A3B8),
      defaultPolygonBorderStroke: 1.2,
    );

    final pathsParser = GeoJsonParser(
      defaultPolylineColor: Colors.blueGrey.withOpacity(0.35),
      defaultPolylineStroke: 2.0,
    );

    final roomsStr = await rootBundle.loadString('assets/maps/rooms_floor$floorNumber.geojson');
    final walkwaysStr = await rootBundle.loadString('assets/maps/walkways_stairs.geojson');
    final pathsStr = await rootBundle.loadString('assets/maps/paths_network.geojson');
    final doorsStr = await rootBundle.loadString('assets/maps/doors_points.geojson');
    final beaconsStr = await rootBundle.loadString('assets/maps/ble_beacons.geojson');

    walkwaysParser.parseGeoJsonAsString(walkwaysStr);
    pathsParser.parseGeoJsonAsString(pathsStr);

    return FloorMapData(
      roomPolygons: _parseColorCodedRooms(roomsStr),
      walkwayPolygons: walkwaysParser.polygons,
      pathPolylines: pathsParser.polylines,
      rawPathSegments: _parsePathSegments(pathsStr),
      roomLabels: _parseRoomLabels(roomsStr),
      destinations: _parseDestinations(doorsStr),
      beacons: _parseBeacons(beaconsStr),
    );
  }

  static List<Polygon> _parseColorCodedRooms(String rawJson) {
    final data = jsonDecode(rawJson);
    final List<Polygon> polygons = [];

    for (final feature in data['features']) {
      final category = (feature['properties']?['category']?.toString() ?? '').toLowerCase();
      Color fill;
      Color border;

      if (category.contains('lab')) {
        fill = const Color(0xFF0D9488).withOpacity(0.28); // Teal for Labs
        border = const Color(0xFF0F766E);
      } else if (category.contains('wash') || category.contains('toilet')) {
        fill = const Color(0xFFF59E0B).withOpacity(0.28); // Amber for Washrooms
        border = const Color(0xFFB45309);
      } else {
        fill = const Color(0xFF6366F1).withOpacity(0.22); // Indigo for Utility/Offices
        border = const Color(0xFF4338CA);
      }

      final coords = feature['geometry']['coordinates'][0] as List;
      final points = coords
          .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
          .toList();

      polygons.add(
        Polygon(
          points: points,
          color: fill,
          borderColor: border,
          borderStrokeWidth: 1.5,
        ),
      );
    }
    return polygons;
  }

  static List<Marker> _parseRoomLabels(String rawJson) {
    final data = jsonDecode(rawJson);
    final List<Marker> labels = [];

    for (final feature in data['features']) {
      final name = feature['properties']?['room_name']?.toString() ?? '';
      if (name.isEmpty) continue;

      final coords = feature['geometry']['coordinates'][0] as List;
      double latSum = 0, lngSum = 0;
      for (final c in coords) {
        lngSum += (c[0] as num).toDouble();
        latSum += (c[1] as num).toDouble();
      }

      labels.add(
        Marker(
          point: LatLng(latSum / coords.length, lngSum / coords.length),
          width: 115,
          height: 36,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.92),
                borderRadius: BorderRadius.circular(6),
                boxShadow: [
                  BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 3),
                ],
              ),
              child: Text(
                name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1E293B),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return labels;
  }

  static Map<String, LatLng> _parseDestinations(String rawJson) {
    final data = jsonDecode(rawJson);
    final Map<String, LatLng> destMap = {};

    for (final feature in data['features']) {
      final label = feature['properties']?['connects_to']?.toString() ?? '';
      if (label.isEmpty) continue;
      final c = feature['geometry']['coordinates'] as List;
      destMap[label] = LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble());
    }
    return destMap;
  }

  static List<BleBeaconNode> _parseBeacons(String rawJson) {
    final data = jsonDecode(rawJson);
    final List<Map<String, dynamic>> rawFeatures =
        List<Map<String, dynamic>>.from(data['features']);

    rawFeatures.sort((a, b) {
      final latA = (a['geometry']['coordinates'][1] as num).toDouble();
      final latB = (b['geometry']['coordinates'][1] as num).toDouble();
      return latB.compareTo(latA);
    });

    const labels = ['B1 (North)', 'B2 (Middle)', 'B3 (South)'];
    final List<BleBeaconNode> list = [];

    for (int i = 0; i < rawFeatures.length; i++) {
      final props = rawFeatures[i]['properties'] ?? {};
      final c = rawFeatures[i]['geometry']['coordinates'] as List;
      final label = i < labels.length ? labels[i] : 'B${i + 1}';

      list.add(
        BleBeaconNode(
          id: label,
          macAddress: props['mac_address']?.toString() ?? '',
          txPower: (props['tx_power'] as num?)?.toInt() ?? -59,
          position: LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()),
        ),
      );
    }
    return list;
  }

  static List<List<LatLng>> _parsePathSegments(String rawJson) {
    final data = jsonDecode(rawJson);
    final List<List<LatLng>> segments = [];

    for (final feature in data['features']) {
      final geom = feature['geometry'];
      if (geom['type'] == 'LineString') {
        segments.add(
          (geom['coordinates'] as List)
              .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
              .toList(),
        );
      } else if (geom['type'] == 'MultiLineString') {
        for (final line in geom['coordinates']) {
          segments.add(
            (line as List)
                .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
                .toList(),
          );
        }
      }
    }
    return segments;
  }
}
