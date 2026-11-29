import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:provider/provider.dart';
import '../../models/venue.dart';
import '../../utils/marker_cache.dart';
import '../../utils/clustering_helper.dart';
import '../../utils/marker_helper.dart';
import '../../providers/theme_provider.dart';
import '../../providers/location_provider.dart';
import 'unified_map_controller.dart';

class GoogleMapView extends StatefulWidget {
  final List<Venue> venues;
  final String? selectedVenueId;
  final Function(String) onVenueSelected;
  final Function(double lat, double lng, double zoom) onCameraMove;
  final VoidCallback onMapTap;
  final Function(UnifiedMapController) onMapCreated;
  final double initialLat;
  final double initialLng;
  final double initialZoom;
  final bool isDark;

  const GoogleMapView({
    super.key,
    required this.venues,
    required this.selectedVenueId,
    required this.onVenueSelected,
    required this.onCameraMove,
    required this.onMapTap,
    required this.onMapCreated,
    required this.initialLat,
    required this.initialLng,
    required this.initialZoom,
    required this.isDark,
  });

  @override
  State<GoogleMapView> createState() => _GoogleMapViewState();
}

class _GoogleMapViewState extends State<GoogleMapView>
    with SingleTickerProviderStateMixin
    implements UnifiedMapController {
  gmaps.GoogleMapController? _mapController;

  late double _currentZoom;
  late int _clusterZoomLevel;
  List<Cluster> _clusters = const [];

  late final AnimationController _webZoomAnimation;
  double? _webZoomTarget;

  // Caches
  final Map<String, gmaps.BitmapDescriptor> _markerIcons = {};
  final Map<int, gmaps.BitmapDescriptor> _clusterIconsByCount = {};
  final Set<int> _loadingClusterCounts = {};
  final MarkerCache _markerCache = MarkerCache();
  bool _markersReady = false;
  gmaps.BitmapDescriptor? _userLocationIcon;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      _webZoomAnimation = AnimationController.unbounded(
        vsync: this,
        animationBehavior: AnimationBehavior.normal,
      )..addListener(_applyWebZoom);
    }
    _currentZoom = widget.initialZoom;
    _clusterZoomLevel = _getClusterZoomLevel();
    _refreshClusters();
    _loadMarkerIcons();
    _loadUserLocationIcon();
  }

  @override
  void reassemble() {
    super.reassemble();
    MarkerCache().clear();
    _markerIcons.clear();
    _clusterIconsByCount.clear();
    _markersReady = false;
    _userLocationIcon = null;
    _loadMarkerIcons();
    _loadClusterIcons();
    _loadUserLocationIcon();
  }

  @override
  void dispose() {
    if (kIsWeb) _webZoomAnimation.dispose();
    super.dispose();
  }

  Future<void> _loadUserLocationIcon() async {
    try {
      final icon = await createGoogleUserLocationMarker();
      if (mounted) {
        setState(() => _userLocationIcon = icon);
      }
    } catch (e) {
      debugPrint('Error loading user location icon: $e');
    }
  }

  @override
  void didUpdateWidget(GoogleMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(widget.venues, oldWidget.venues)) {
      _refreshClusters();
      _loadMarkerIcons();
    }
  }

  // --- UnifiedMapController Implementation ---

  @override
  Future<void> animateTo(double lat, double lng, {double? zoom}) async {
    final controller = _mapController;
    if (controller == null) return;
    final target = gmaps.LatLng(lat, lng);
    if (kIsWeb) {
      _webZoomAnimation.stop();
      _webZoomTarget = null;
      await controller.animateCamera(gmaps.CameraUpdate.newLatLng(target));
      if (zoom != null && mounted) await _animateWebZoom(zoom);
      return;
    }
    await controller.animateCamera(
      zoom == null
          ? gmaps.CameraUpdate.newLatLng(target)
          : gmaps.CameraUpdate.newLatLngZoom(target, zoom),
    );
  }

  @override
  Future<void> zoomIn() => _zoomBy(1);

  @override
  Future<void> zoomOut() => _zoomBy(-1);

  Future<void> _zoomBy(int step) async {
    final controller = _mapController;
    if (controller == null) return;
    if (kIsWeb) {
      final target = ((_webZoomTarget ?? _currentZoom) + step).clamp(0.0, 22.0);
      await _animateWebZoom(target);
    } else {
      await controller.animateCamera(
        step > 0 ? gmaps.CameraUpdate.zoomIn() : gmaps.CameraUpdate.zoomOut(),
      );
    }
  }

  Future<void> _animateWebZoom(double target) async {
    if (_webZoomTarget == null) _webZoomAnimation.value = _currentZoom;
    _webZoomTarget = target;
    try {
      await _webZoomAnimation
          .animateTo(
            target,
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
          )
          .orCancel;
    } on TickerCanceled {
      // A newer camera move or disposal superseded this request.
      return;
    }
    _webZoomTarget = null;
    _updateClustersAfterCameraMove();
  }

  Future<void> _applyWebZoom() async {
    final controller = _mapController;
    if (controller == null || _webZoomTarget == null) return;
    try {
      await controller.moveCamera(
        gmaps.CameraUpdate.zoomTo(_webZoomAnimation.value),
      );
    } catch (error) {
      debugPrint('Could not update map zoom: $error');
    }
  }

  // --- Internal Helpers ---

  Future<void> _loadMarkerIcons() async {
    if (!mounted) return;

    final categories = <String>{};
    for (final venue in widget.venues) {
      categories.add(venue.category.isNotEmpty ? venue.category : venue.type);
    }

    for (final category in categories) {
      if (_markerIcons.containsKey('${category}_selected') &&
          _markerIcons.containsKey('${category}_unselected')) {
        continue;
      }
      try {
        _markerIcons['${category}_selected'] = await _markerCache
            .getGoogleMarkerIcon(category, true);
        _markerIcons['${category}_unselected'] = await _markerCache
            .getGoogleMarkerIcon(category, false);
      } catch (e) {
        debugPrint('Error loading icon for $category: $e');
      }
    }

    if (mounted) {
      setState(() {
        _markersReady = true;
      });
    }
  }

  int _getClusterZoomLevel() =>
      _currentZoom.clamp(0, ClusteringHelper.clusterZoomThreshold).floor();

  void _refreshClusters() {
    _clusters = ClusteringHelper.createClusters(
      widget.venues,
      _clusterZoomLevel.toDouble(),
    );
    _loadClusterIcons();
  }

  void _updateClustersAfterCameraMove() {
    if (!mounted || _webZoomTarget != null) return;
    final zoomLevel = _getClusterZoomLevel();
    if (zoomLevel == _clusterZoomLevel) return;
    setState(() {
      _clusterZoomLevel = zoomLevel;
      _refreshClusters();
    });
  }

  Future<void> _loadClusterIcons() async {
    final counts = _clusters.map((cluster) => cluster.count).toSet();
    final icons = <int, gmaps.BitmapDescriptor>{};
    for (final count in counts) {
      if (!mounted) return;
      if (count < 2 ||
          _clusterIconsByCount.containsKey(count) ||
          !_loadingClusterCounts.add(count)) {
        continue;
      }
      try {
        icons[count] = await ClusteringHelper.createClusterIcon(count);
      } catch (error) {
        debugPrint('Could not draw a map cluster: $error');
        _loadingClusterCounts.remove(count);
      }
    }
    _loadingClusterCounts.removeAll(icons.keys);
    if (mounted && icons.isNotEmpty) {
      setState(() => _clusterIconsByCount.addAll(icons));
    }
  }

  gmaps.BitmapDescriptor _fallbackMarker({required bool selected}) {
    // defaultMarkerWithHue is not implemented on web.
    if (kIsWeb) {
      return gmaps.BitmapDescriptor.defaultMarker;
    }
    return gmaps.BitmapDescriptor.defaultMarkerWithHue(
      selected
          ? gmaps.BitmapDescriptor.hueYellow
          : gmaps.BitmapDescriptor.hueRed,
    );
  }

  gmaps.BitmapDescriptor _getClusterIcon(int count) {
    return _clusterIconsByCount[count] ?? _fallbackMarker(selected: true);
  }

  Set<gmaps.Marker> _buildMarkers() {
    final markers = <gmaps.Marker>{};

    // Native Google Maps draws its own blue dot. Web ignores myLocationEnabled.
    if (kIsWeb) {
      final locationProvider = Provider.of<LocationProvider>(
        context,
        listen: false,
      );
      if (locationProvider.latitude != null &&
          locationProvider.longitude != null) {
        markers.add(
          gmaps.Marker(
            markerId: const gmaps.MarkerId('user_location'),
            position: gmaps.LatLng(
              locationProvider.latitude!,
              locationProvider.longitude!,
            ),
            icon: _userLocationIcon ?? gmaps.BitmapDescriptor.defaultMarker,
            zIndexInt: 20,
            consumeTapEvents: true,
          ),
        );
      }
    }

    if (!_markersReady) return markers;

    for (final cluster in _clusters) {
      if (cluster.count == 1) {
        final venue = cluster.venues.first;
        final isSelected = widget.selectedVenueId == venue.id;
        final category = venue.category.isNotEmpty
            ? venue.category
            : venue.type;
        final iconKey = '${category}_${isSelected ? 'selected' : 'unselected'}';

        final icon =
            _markerIcons[iconKey] ?? _fallbackMarker(selected: isSelected);

        markers.add(
          gmaps.Marker(
            markerId: gmaps.MarkerId(venue.id),
            position: gmaps.LatLng(venue.lat, venue.lng),
            icon: icon,
            zIndexInt: isSelected ? 10 : 1,
            consumeTapEvents: true,
            onTap: () => widget.onVenueSelected(venue.id),
          ),
        );
      } else {
        // Cluster
        final clusterId =
            'cluster_${cluster.lat}_${cluster.lng}_${cluster.count}';
        markers.add(
          gmaps.Marker(
            markerId: gmaps.MarkerId(clusterId),
            position: gmaps.LatLng(cluster.lat, cluster.lng),
            icon: _getClusterIcon(cluster.count),
            zIndexInt: 5,
            consumeTapEvents: true,
            onTap: () async {
              final targetZoom = (_currentZoom + 2.0).clamp(10.0, 18.0);
              await animateTo(cluster.lat, cluster.lng, zoom: targetZoom);
            },
          ),
        );
      }
    }
    return markers;
  }

  String _getMapStyle(bool isDark) {
    if (isDark) {
      return '''
[
  {
    "elementType": "geometry",
    "stylers": [{"color": "#212121"}]
  },
  {
    "elementType": "labels.icon",
    "stylers": [{"visibility": "off"}]
  },
  {
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#757575"}]
  },
  {
    "elementType": "labels.text.stroke",
    "stylers": [{"color": "#212121"}]
  },
  {
    "featureType": "administrative",
    "elementType": "geometry",
    "stylers": [{"color": "#757575"}]
  },
  {
    "featureType": "poi",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#757575"}]
  },
  {
    "featureType": "road",
    "elementType": "geometry.fill",
    "stylers": [{"color": "#2c2c2c"}]
  },
  {
    "featureType": "road.highway",
    "elementType": "geometry.fill",
    "stylers": [{"color": "#3c3c3c"}]
  },
  {
    "featureType": "water",
    "elementType": "geometry",
    "stylers": [{"color": "#000000"}]
  }
]
''';
    } else {
      return '''
[
  {
    "elementType": "geometry",
    "stylers": [{"color": "#ffffff"}]
  },
  {
    "elementType": "labels.icon",
    "stylers": [{"visibility": "off"}]
  },
  {
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#616161"}]
  },
  {
    "elementType": "labels.text.stroke",
    "stylers": [{"color": "#ffffff"}]
  },
  {
    "featureType": "administrative",
    "elementType": "geometry",
    "stylers": [{"color": "#e0e0e0"}]
  },
  {
    "featureType": "administrative.land_parcel",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#bdbdbd"}]
  },
  {
    "featureType": "landscape",
    "elementType": "geometry",
    "stylers": [{"color": "#f5f5f5"}]
  },
  {
    "featureType": "poi",
    "elementType": "geometry",
    "stylers": [{"color": "#f5f5f5"}]
  },
  {
    "featureType": "poi",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#757575"}]
  },
  {
    "featureType": "poi.park",
    "elementType": "geometry",
    "stylers": [{"color": "#e8e8e8"}]
  },
  {
    "featureType": "poi.park",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#9e9e9e"}]
  },
  {
    "featureType": "road",
    "elementType": "geometry",
    "stylers": [{"color": "#ffffff"}]
  },
  {
    "featureType": "road.arterial",
    "elementType": "geometry",
    "stylers": [{"color": "#ffffff"}]
  },
  {
    "featureType": "road.arterial",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#757575"}]
  },
  {
    "featureType": "road.highway",
    "elementType": "geometry",
    "stylers": [{"color": "#e0e0e0"}]
  },
  {
    "featureType": "road.highway",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#616161"}]
  },
  {
    "featureType": "road.local",
    "elementType": "geometry",
    "stylers": [{"color": "#ffffff"}]
  },
  {
    "featureType": "road.local",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#9e9e9e"}]
  },
  {
    "featureType": "transit.line",
    "elementType": "geometry",
    "stylers": [{"color": "#e5e5e5"}]
  },
  {
    "featureType": "transit.station",
    "elementType": "geometry",
    "stylers": [{"color": "#eeeeee"}]
  },
  {
    "featureType": "water",
    "elementType": "geometry",
    "stylers": [{"color": "#e0e0e0"}]
  },
  {
    "featureType": "water",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#9e9e9e"}]
  }
]
''';
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    // Rebuild when GPS coordinates arrive so the web user-location pin appears.
    context.watch<LocationProvider>();

    return gmaps.GoogleMap(
      key: ValueKey('google_map_view'),
      mapType: gmaps.MapType.normal,
      initialCameraPosition: gmaps.CameraPosition(
        target: gmaps.LatLng(widget.initialLat, widget.initialLng),
        zoom: widget.initialZoom,
      ),
      markers: _buildMarkers(),
      onMapCreated: (controller) {
        if (_mapController == null) {
          _mapController = controller;
          widget.onMapCreated(this);
        }
      },
      onTap: (_) => widget.onMapTap(),
      myLocationEnabled: !kIsWeb,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      compassEnabled: false,
      webCameraControlEnabled: false,
      webGestureHandling: gmaps.WebGestureHandling.greedy,
      onCameraMove: (position) {
        _currentZoom = position.zoom;
        widget.onCameraMove(
          position.target.latitude,
          position.target.longitude,
          _currentZoom,
        );
      },
      onCameraIdle: _updateClustersAfterCameraMove,
      style: themeProvider.useCustomMapStyle
          ? _getMapStyle(widget.isDark)
          : null,
    );
  }
}
