import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../models/floor_map_data.dart';
import '../services/ble_positioning_service.dart';
import '../services/geojson_loader.dart';
import '../services/routing_service.dart';
import 'ar_ground_path_screen.dart';

class FsktmMapScreen extends StatefulWidget {
  final String? initialSearchQuery;
  final bool autoOpenSearch;

  const FsktmMapScreen({
    super.key,
    this.initialSearchQuery,
    this.autoOpenSearch = false,
  });

  @override
  State<FsktmMapScreen> createState() => _FsktmMapScreenState();
}

class _FsktmMapScreenState extends State<FsktmMapScreen> {
  static const Color _upmCrimson = Color(0xFF7F1D1D);
  static const Color _upmCrimsonBright = Color(0xFFB91C1C);
  static const Color _slateDark = Color(0xFF1E293B);

  final MapController _mapController = MapController();

  FloorMapData? _mapData;
  BlePositioningService? _bleService;
  LatLngBounds? _floorBounds;

  String? _selectedDestination;
  LatLng _userPosition = const LatLng(2.999613, 101.710353);
  List<LatLng> _activeRoute = [];
  double _remainingMeters = 0.0;

  bool _isSimulationMode = true;
  bool _showSimDrawer = true;
  final Map<String, double> _simRssi = {};

  @override
  void initState() {
    super.initState();
    _initMap();
  }

  Future<void> _initMap() async {
    final data = await GeoJsonLoaderService.loadFloor(1);
    final ble = BlePositioningService(
      knownBeacons: data.beacons,
      pathSegments: data.rawPathSegments,
      onPositionUpdated: (snappedPos, _) {
        if (!mounted) return;
        setState(() => _userPosition = snappedPos);
        _updateRoute();
      },
    );

    // Compute exact bounding box of Floor 1 rooms & walkways
    final List<LatLng> allPoints = [];
    for (final poly in data.roomPolygons) {
      allPoints.addAll(poly.points);
    }
    for (final poly in data.walkwayPolygons) {
      allPoints.addAll(poly.points);
    }

    LatLngBounds? bounds;
    if (allPoints.isNotEmpty) {
      bounds = LatLngBounds.fromPoints(allPoints);
    }

    setState(() {
      _mapData = data;
      _bleService = ble;
      _floorBounds = bounds;
      _simRssi.clear();
      for (final b in data.beacons) {
        _simRssi[b.id] = -80;
      }
    });

    _applySimulation();

    if (mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _fitFloor1Fullscreen();
        if (widget.autoOpenSearch) {
          _openRoomSearchSheet(initialQuery: widget.initialSearchQuery ?? '');
        }
      });
    }
  }

  void _fitFloor1Fullscreen() {
    if (_floorBounds == null) return;
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: _floorBounds!,
        padding: const EdgeInsets.fromLTRB(28, 120, 28, 170),
      ),
    );
  }

  void _applySimulation() {
    _bleService?.updateSimulatedRssi(
      _simRssi.map((k, v) => MapEntry(k, v.round())),
    );
  }

  void _updateRoute() {
    if (_mapData == null || _selectedDestination == null) return;
    final target = _mapData!.destinations[_selectedDestination];
    if (target == null) return;

    final route = RoutingService.calculateShortestPath(
      pathSegments: _mapData!.rawPathSegments,
      start: _userPosition,
      goal: target,
    );

    setState(() {
      _activeRoute = route;
      _remainingMeters = RoutingService.calculateRouteDistance(route);
    });
  }

  void _clearRoute() {
    setState(() {
      _selectedDestination = null;
      _activeRoute = [];
      _remainingMeters = 0.0;
    });
    _fitFloor1Fullscreen();
  }

  void _openRoomSearchSheet({String initialQuery = ''}) {
    if (_mapData == null) return;
    final allRooms = _mapData!.destinations.keys.toList()..sort();
    String query = initialQuery;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final filtered = allRooms
                .where((r) => r.toLowerCase().contains(query.toLowerCase()))
                .toList();

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.62,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Select Destination • Level 1',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _slateDark,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: query,
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: 'Search lab, washroom, staircase...',
                        prefixIcon: const Icon(
                          Icons.search,
                          color: _upmCrimson,
                        ),
                        filled: true,
                        fillColor: Colors.grey.shade100,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onChanged: (val) => setModalState(() => query = val),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: filtered.isEmpty
                          ? const Center(child: Text('No matching rooms found'))
                          : ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) =>
                                  const Divider(height: 1),
                              itemBuilder: (_, index) {
                                final room = filtered[index];
                                final lower = room.toLowerCase();
                                final IconData icon = lower.contains('toilet')
                                    ? Icons.wc
                                    : lower.contains('stair')
                                    ? Icons.stairs
                                    : Icons.meeting_room;

                                return ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: _upmCrimson.withOpacity(
                                      0.12,
                                    ),
                                    child: Icon(
                                      icon,
                                      color: _upmCrimson,
                                      size: 20,
                                    ),
                                  ),
                                  title: Text(
                                    room,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: const Text(
                                    'FSKTM • Level 1',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                  trailing: const Icon(
                                    Icons.directions,
                                    color: _upmCrimsonBright,
                                  ),
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    setState(() => _selectedDestination = room);
                                    _updateRoute();
                                    _fitFloor1Fullscreen();
                                  },
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _bleService?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = _mapData;
    final destPoint = _selectedDestination != null
        ? data?.destinations[_selectedDestination]
        : null;

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      body: data == null
          ? const Center(child: CircularProgressIndicator(color: _upmCrimson))
          : Stack(
              children: [
                // 1. Full-Screen Floor 1 Map
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter:
                        _floorBounds?.center ??
                        const LatLng(2.999613, 101.710353),
                    initialZoom: 20.2,
                    minZoom: 18.0,
                    maxZoom: 23.0,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.upm.fsktm_nav',
                    ),
                    PolygonLayer(polygons: data.walkwayPolygons),
                    PolygonLayer(polygons: data.roomPolygons),
                    PolylineLayer(polylines: data.pathPolylines),
                    if (_activeRoute.isNotEmpty)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: _activeRoute,
                            color: _upmCrimsonBright,
                            strokeWidth: 6.0,
                          ),
                        ],
                      ),
                    MarkerLayer(markers: data.roomLabels),
                    MarkerLayer(
                      markers: data.beacons
                          .map(
                            (b) => Marker(
                              point: b.position,
                              width: 56,
                              height: 44,
                              child: Column(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(3),
                                    decoration: const BoxDecoration(
                                      color: _slateDark,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.bluetooth,
                                      color: Colors.amberAccent,
                                      size: 12,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    b.id.split(' ').first,
                                    style: const TextStyle(
                                      fontSize: 8,
                                      fontWeight: FontWeight.bold,
                                      color: _slateDark,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                    ),
                    if (destPoint != null)
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: destPoint,
                            width: 42,
                            height: 42,
                            alignment: Alignment.topCenter,
                            child: const Icon(
                              Icons.location_on,
                              color: _upmCrimsonBright,
                              size: 38,
                            ),
                          ),
                        ],
                      ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: _userPosition,
                          width: 34,
                          height: 34,
                          child: Container(
                            decoration: BoxDecoration(
                              color: _upmCrimsonBright.withOpacity(0.22),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Container(
                                width: 18,
                                height: 18,
                                decoration: BoxDecoration(
                                  color: _upmCrimsonBright,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 3,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                // 2. Floating Top Search & Navigation Banner (Matching Landing Page Theme)
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.16),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              IconButton(
                                icon: const Icon(
                                  Icons.arrow_back,
                                  color: _slateDark,
                                ),
                                onPressed: () => Navigator.pop(context),
                              ),
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => _openRoomSearchSheet(),
                                  child: Text(
                                    _selectedDestination ??
                                        'Search FSKTM Level 1 room...',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: _selectedDestination != null
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                      color: _selectedDestination != null
                                          ? _slateDark
                                          : Colors.grey.shade600,
                                    ),
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.search,
                                  color: _upmCrimson,
                                ),
                                onPressed: () => _openRoomSearchSheet(),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: _isSimulationMode
                                      ? _upmCrimson.withOpacity(0.1)
                                      : Colors.green.shade50,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: InkWell(
                                  onTap: () async {
                                    final goLive = _isSimulationMode;
                                    setState(() {
                                      _isSimulationMode = !goLive;
                                      _showSimDrawer = !goLive;
                                    });
                                    if (goLive) {
                                      await _bleService?.startLiveScan();
                                    } else {
                                      _applySimulation();
                                    }
                                  },
                                  child: Text(
                                    _isSimulationMode ? 'SIM' : 'LIVE',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: _isSimulationMode
                                          ? _upmCrimson
                                          : Colors.green.shade800,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Active Navigation Card (UPM Crimson & Slate Gradient)
                        if (_selectedDestination != null)
                          Container(
                            margin: const EdgeInsets.only(top: 10),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [_upmCrimson, _slateDark],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.22),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    _remainingMeters < 2.5
                                        ? Icons.check_circle
                                        : Icons.directions_walk,
                                    color: _remainingMeters < 2.5
                                        ? Colors.greenAccent
                                        : Colors.amberAccent,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _selectedDestination!,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _remainingMeters < 2.5
                                            ? 'You have arrived at your destination!'
                                            : '${_remainingMeters.toStringAsFixed(1)} meters remaining • Level 1',
                                        style: TextStyle(
                                          color: _remainingMeters < 2.5
                                              ? Colors.greenAccent
                                              : Colors.white70,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.view_in_ar,
                                    color: Colors.amberAccent,
                                  ),
                                  tooltip: 'AR Ground Path',
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => ArGroundPathScreen(
                                          userPosition: _userPosition,
                                          activeRoute: _activeRoute,
                                          destinationName:
                                              _selectedDestination!,
                                          remainingMeters: _remainingMeters,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.close,
                                    color: Colors.white70,
                                  ),
                                  onPressed: _clearRoute,
                                ),

                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                // 3. Bottom Controls & Collapsible BLE Simulator Drawer
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 16,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (_isSimulationMode)
                            FloatingActionButton.small(
                              heroTag: 'sim_toggle',
                              backgroundColor: _slateDark,
                              foregroundColor: Colors.amberAccent,
                              tooltip: 'Toggle BLE Simulator',
                              onPressed: () => setState(
                                () => _showSimDrawer = !_showSimDrawer,
                              ),
                              child: Icon(
                                _showSimDrawer ? Icons.expand_more : Icons.tune,
                              ),
                            ),
                          const SizedBox(width: 8),
                          FloatingActionButton.small(
                            heroTag: 'fit_floor',
                            backgroundColor: Colors.white,
                            foregroundColor: _slateDark,
                            tooltip: 'Fit Level 1 Fullscreen',
                            onPressed: _fitFloor1Fullscreen,
                            child: const Icon(Icons.fullscreen),
                          ),
                          const SizedBox(width: 8),
                          FloatingActionButton.small(
                            heroTag: 'recenter',
                            backgroundColor: _upmCrimsonBright,
                            foregroundColor: Colors.white,
                            tooltip: 'Center on My Location',
                            onPressed: () =>
                                _mapController.move(_userPosition, 20.5),
                            child: const Icon(Icons.my_location),
                          ),
                        ],
                      ),
                      if (_isSimulationMode && _showSimDrawer) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: _slateDark.withOpacity(0.96),
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.22),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(
                                    Icons.bluetooth_searching,
                                    color: Colors.amberAccent,
                                    size: 15,
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'BLE Signal Simulator (dBm)',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                              ...data.beacons.map((b) {
                                final val = _simRssi[b.id] ?? -80;
                                return SizedBox(
                                  height: 34,
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 78,
                                        child: Text(
                                          b.id,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.white70,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: SliderTheme(
                                          data: SliderTheme.of(context)
                                              .copyWith(
                                                activeTrackColor:
                                                    Colors.amberAccent,
                                                thumbColor: Colors.amberAccent,
                                                inactiveTrackColor:
                                                    Colors.white24,
                                              ),
                                          child: Slider(
                                            min: -95,
                                            max: -50,
                                            value: val,
                                            onChanged: (newVal) {
                                              setState(
                                                () => _simRssi[b.id] = newVal,
                                              );
                                              _applySimulation();
                                            },
                                          ),
                                        ),
                                      ),
                                      SizedBox(
                                        width: 48,
                                        child: Text(
                                          '${val.round()}',
                                          textAlign: TextAlign.right,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Colors.amberAccent,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
