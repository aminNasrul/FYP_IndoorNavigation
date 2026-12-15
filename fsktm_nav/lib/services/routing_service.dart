import 'package:latlong2/latlong.dart';

class RoutingService {
  static const Distance _distance = Distance();

  static List<LatLng> calculateShortestPath({
    required List<List<LatLng>> pathSegments,
    required LatLng start,
    required LatLng goal,
  }) {
    final Map<String, LatLng> nodes = {};
    final Map<String, List<MapEntry<String, double>>> adj = {};

    String keyOf(LatLng p) => '${p.latitude.toStringAsFixed(6)},${p.longitude.toStringAsFixed(6)}';

    void addEdge(LatLng a, LatLng b) {
      final ka = keyOf(a), kb = keyOf(b);
      nodes[ka] = a;
      nodes[kb] = b;
      final d = _distance.as(LengthUnit.Meter, a, b);
      adj.putIfAbsent(ka, () => []).add(MapEntry(kb, d));
      adj.putIfAbsent(kb, () => []).add(MapEntry(ka, d));
    }

    for (final seg in pathSegments) {
      for (int i = 0; i < seg.length - 1; i++) {
        addEdge(seg[i], seg[i + 1]);
      }
    }

    if (nodes.isEmpty) return [];

    String nearestNode(LatLng target) {
      String bestKey = nodes.keys.first;
      double bestDist = double.infinity;
      nodes.forEach((k, pt) {
        final d = _distance.as(LengthUnit.Meter, target, pt);
        if (d < bestDist) {
          bestDist = d;
          bestKey = k;
        }
      });
      return bestKey;
    }

    final startKey = nearestNode(start);
    final goalKey = nearestNode(goal);

    final dist = <String, double>{for (final k in nodes.keys) k: double.infinity};
    final prev = <String, String?>{};
    final unvisited = nodes.keys.toSet();
    dist[startKey] = 0;

    while (unvisited.isNotEmpty) {
      final current = unvisited.reduce((a, b) => dist[a]! < dist[b]! ? a : b);
      unvisited.remove(current);
      if (current == goalKey || dist[current] == double.infinity) break;

      for (final edge in adj[current] ?? []) {
        if (!unvisited.contains(edge.key)) continue;
        final alt = dist[current]! + edge.value;
        if (alt < dist[edge.key]!) {
          dist[edge.key] = alt;
          prev[edge.key] = current;
        }
      }
    }

    final List<LatLng> route = [];
    String? curr = goalKey;
    while (curr != null) {
      route.insert(0, nodes[curr]!);
      curr = prev[curr];
    }
    return route;
  }
 static LatLng snapToNearestPath(LatLng rawPoint, List<List<LatLng>> pathSegments) {
    LatLng bestPoint = rawPoint;
    double minDist = double.infinity;

    for (final seg in pathSegments) {
      for (int i = 0; i < seg.length - 1; i++) {
        final projected = _projectOntoSegment(rawPoint, seg[i], seg[i + 1]);
        final d = _distance.as(LengthUnit.Meter, rawPoint, projected);
        if (d < minDist) {
          minDist = d;
          bestPoint = projected;
        }
      }
    }
    return bestPoint;
  }
  static double calculateRouteDistance(List<LatLng> route) {
    if (route.length < 2) return 0.0;
    double total = 0.0;
    for (int i = 0; i < route.length - 1; i++) {
      total += _distance.as(LengthUnit.Meter, route[i], route[i + 1]);
    }
    return total;
  }
  static LatLng _projectOntoSegment(LatLng p, LatLng a, LatLng b) {
    final dx = b.longitude - a.longitude;
    final dy = b.latitude - a.latitude;
    if (dx == 0 && dy == 0) return a;

    final t = (((p.longitude - a.longitude) * dx + (p.latitude - a.latitude) * dy) /
            (dx * dx + dy * dy))
        .clamp(0.0, 1.0);

    return LatLng(a.latitude + t * dy, a.longitude + t * dx);
  }

}
