import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../services/voice_assistance_service.dart';

class PassengerLiveTrackingScreen extends StatefulWidget {
  const PassengerLiveTrackingScreen({super.key});

  @override
  State<PassengerLiveTrackingScreen> createState() =>
      _PassengerLiveTrackingScreenState();
}

class _PassengerLiveTrackingScreenState
    extends State<PassengerLiveTrackingScreen> with TickerProviderStateMixin {
  late final VoiceAssistanceService _voiceService;

  GoogleMapController? _mapController;
  bool _cameraMoved = false;

  double _smoothedSpeed = 0;
  LatLng? _lastBusPosition;
  DateTime? _lastBusTime;
  double _lastStableSpeed = 0;
  int _lowSpeedCount = 0;
  bool _isReallyStopped = false;

  BitmapDescriptor? _busMarkerIcon;

  int _currentTargetStopIndex = 1;
  static const double _arrivalThresholdMeters = 30.0;
  static const double _approachingThresholdMeters = 120.0;
  int _approachingAnnouncedForIndex = -1;
  bool _finalDestinationShown = false;
  bool _trackingStopped = false;

  LatLng? _displayBusPosition;
  LatLng? _animFromPosition;
  LatLng? _animToPosition;
  AnimationController? _markerAnimController;
  Animation<double>? _markerAnim;
  LatLng? _lastFirestorePosition;

  final ScrollController _stopBarController = ScrollController();
  bool _userDraggingStopBar = false;
  static const double _chipWidth = 100.0;

  // Schedule data
  Map<String, dynamic>? _scheduleData;

  @override
  void initState() {
    super.initState();
    _voiceService = VoiceAssistanceService.create();
    _voiceService.init();
    _loadBusMarkerIcon();
    _markerAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _voiceService.onDestinationReached = (stopName) {
      if (!mounted) return;
      setState(() => _trackingStopped = true);
      _showFinalDestinationPopup(stopName);
    };
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Load schedule once args are available
    final args =
        ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    if (args != null && _scheduleData == null) {
      _loadSchedule(
          args['routeId'], args['startStop'], args['destinationStop']);
    }
  }

  Future<void> _loadSchedule(
      String routeId, String startStop, String destinationStop) async {
    final snap = await FirebaseFirestore.instance
        .collection('busSchedules')
        .where('routeId', isEqualTo: routeId)
        .limit(1)
        .get();
    if (snap.docs.isNotEmpty) {
      final data = snap.docs.first.data();
      final stops = List<Map<String, dynamic>>.from(data['stops'] ?? []);
      final startLower = startStop.trim().toLowerCase();
      final destLower = destinationStop.trim().toLowerCase();
      final startStop_ = stops.firstWhere(
          (s) =>
              (s['name'] ?? '').toString().trim().toLowerCase() == startLower,
          orElse: () => <String, dynamic>{});
      final destStop_ = stops.firstWhere(
          (s) => (s['name'] ?? '').toString().trim().toLowerCase() == destLower,
          orElse: () => <String, dynamic>{});
      if (mounted) {
        setState(() {
          _scheduleData = {
            'boardingTime': startStop_['scheduledTime'] ?? '',
            'destinationTime': destStop_['scheduledTime'] ?? '',
            'busNumber': data['busNumber'] ?? '',
          };
        });
      }
    }
  }

  @override
  void dispose() {
    _voiceService.onDestinationReached = null;
    _voiceService.dispose();
    _markerAnimController?.dispose();
    _stopBarController.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _loadBusMarkerIcon() async {
    try {
      final icon = await BitmapDescriptor.asset(
        const ImageConfiguration(size: Size(64, 64)),
        'assets/icons/bus_marker.png',
        width: 64,
        height: 64,
      );
      if (mounted) setState(() => _busMarkerIcon = icon);
    } catch (_) {}
  }

  void _animateBusMarkerTo(LatLng from, LatLng to) {
    _animFromPosition = from;
    _animToPosition = to;
    _markerAnimController?.stop();
    _markerAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _markerAnimController!, curve: Curves.easeInOut),
    );
    _markerAnim!.addListener(() {
      final t = _markerAnim!.value;
      final f = _animFromPosition;
      final dest = _animToPosition;
      if (f == null || dest == null) return;
      final interpolated = LatLng(
        f.latitude + (dest.latitude - f.latitude) * t,
        f.longitude + (dest.longitude - f.longitude) * t,
      );
      if (mounted) setState(() => _displayBusPosition = interpolated);
    });
    _markerAnimController!.forward(from: 0.0);
  }

  Set<Marker> _buildStopMarkers(
    List<Map<String, dynamic>> stops,
    String startStop,
    String destinationStop,
  ) {
    final Set<Marker> markers = {};
    final String startLower = startStop.trim().toLowerCase();
    final String destLower = destinationStop.trim().toLowerCase();

    final int startIdx = stops.indexWhere(
        (s) => (s['name'] ?? '').toString().trim().toLowerCase() == startLower);
    final int destIdx = stops.indexWhere(
        (s) => (s['name'] ?? '').toString().trim().toLowerCase() == destLower);

    for (int i = 0; i < stops.length; i++) {
      final stop = stops[i];
      final lat = (stop['lat'] as num).toDouble();
      final lng = (stop['lng'] as num).toDouble();
      final name = (stop['name'] ?? '').toString();
      final nameLower = name.trim().toLowerCase();

      final BitmapDescriptor icon;
      if (nameLower == startLower) {
        icon = BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen);
      } else if (nameLower == destLower) {
        icon = BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed);
      } else if (startIdx != -1 &&
          destIdx != -1 &&
          i > startIdx &&
          i < destIdx) {
        icon = BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure);
      } else {
        icon = BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueAzure * 0 + 180.0);
      }

      markers.add(Marker(
        markerId: MarkerId('stop_$i'),
        position: LatLng(lat, lng),
        icon: icon,
        infoWindow: InfoWindow(title: name),
      ));
    }
    return markers;
  }

  List<Map<String, dynamic>> _passengerStops(
    List<Map<String, dynamic>> stops,
    String startStop,
    String destinationStop,
  ) {
    final startLower = startStop.trim().toLowerCase();
    final destLower = destinationStop.trim().toLowerCase();
    final startIdx = stops.indexWhere(
        (s) => (s['name'] ?? '').toString().trim().toLowerCase() == startLower);
    final destIdx = stops.indexWhere(
        (s) => (s['name'] ?? '').toString().trim().toLowerCase() == destLower);
    if (startIdx == -1 || destIdx == -1 || startIdx >= destIdx) return stops;
    return stops.sublist(startIdx, destIdx + 1);
  }

  void _autoScrollToCurrentStop(int currentIdx) {
    if (_userDraggingStopBar) return;
    if (!_stopBarController.hasClients) return;
    final offset = (currentIdx * _chipWidth)
        .clamp(0.0, _stopBarController.position.maxScrollExtent);
    _stopBarController.animateTo(
      offset,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOut,
    );
  }

  void _snapBackToCurrentStop(int currentIdx) {
    if (!_stopBarController.hasClients) return;
    final offset = (currentIdx * _chipWidth)
        .clamp(0.0, _stopBarController.position.maxScrollExtent);
    _stopBarController.animateTo(
      offset,
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOut,
    );
  }

  List<LatLng> _buildPolylinePoints(List<dynamic> polyline) => polyline
      .map((p) => LatLng(
            (p['lat'] as num).toDouble(),
            (p['lng'] as num).toDouble(),
          ))
      .toList();

  LatLngBounds _boundsFromPoints(List<LatLng> points) {
    double minLat = points.first.latitude,
        maxLat = points.first.latitude,
        minLng = points.first.longitude,
        maxLng = points.first.longitude;
    for (final p in points) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }
    return LatLngBounds(
        southwest: LatLng(minLat, minLng), northeast: LatLng(maxLat, maxLng));
  }

  Future<void> _fitMapToPoints(List<LatLng> points) async {
    if (_mapController == null || points.isEmpty || _cameraMoved) return;
    await Future.delayed(const Duration(milliseconds: 400));
    final bounds = _boundsFromPoints(points);
    await _mapController!
        .animateCamera(CameraUpdate.newLatLngBounds(bounds, 70));
    _cameraMoved = true;
  }

  double _distBetween(LatLng a, LatLng b) => Geolocator.distanceBetween(
      a.latitude, a.longitude, b.latitude, b.longitude);

  String _formatDistance(double meters) {
    if (meters < 1000) return '${meters.toStringAsFixed(0)} m';
    return '${(meters / 1000).toStringAsFixed(2)} km';
  }

  double _smoothSpeed(double newSpeed) {
    _smoothedSpeed = _smoothedSpeed == 0
        ? newSpeed
        : (_smoothedSpeed * 0.70) + (newSpeed * 0.30);
    return _smoothedSpeed;
  }

  double _calculateSpeedFromMovement(
      {required LatLng currentPosition, required DateTime currentTime}) {
    if (_lastBusPosition == null || _lastBusTime == null) {
      _lastBusPosition = currentPosition;
      _lastBusTime = currentTime;
      return 0;
    }
    final seconds =
        currentTime.difference(_lastBusTime!).inMilliseconds / 1000.0;
    if (seconds < 1.5) return _smoothedSpeed;
    final distanceMeters = _distBetween(_lastBusPosition!, currentPosition);
    _lastBusPosition = currentPosition;
    _lastBusTime = currentTime;
    if (distanceMeters < 15) return 0;
    return ((distanceMeters / seconds) * 3.6).clamp(0.0, 90.0);
  }

  double _resolveBestSpeed(
      {required double rawGpsSpeed, required double movementSpeed}) {
    final double gpsSpeed = rawGpsSpeed < 3 ? 0 : rawGpsSpeed;
    final double calcSpeed = movementSpeed < 3 ? 0 : movementSpeed;
    double chosen = 0;
    if (gpsSpeed > 0 && calcSpeed > 0) {
      chosen = (gpsSpeed * 0.45) + (calcSpeed * 0.55);
    } else if (gpsSpeed > 0) {
      chosen = gpsSpeed;
    } else if (calcSpeed > 0) {
      chosen = calcSpeed;
    }
    if (chosen < 3) {
      _lowSpeedCount++;
    } else {
      _lowSpeedCount = 0;
      _isReallyStopped = false;
    }
    if (_lowSpeedCount >= 4) {
      _isReallyStopped = true;
      chosen = 0;
      _lastStableSpeed = 0;
    } else {
      if (chosen >= 3) {
        _lastStableSpeed = chosen;
      } else if (!_isReallyStopped && _lastStableSpeed > 0) {
        chosen = _lastStableSpeed * 0.85;
        if (chosen < 3) chosen = 0;
      }
    }
    return _smoothSpeed(chosen.clamp(0.0, 90.0));
  }

  String _formatEta(
      {required double distanceMeters, required double speedKmh}) {
    final effectiveSpeed = speedKmh < 8 ? 8.0 : speedKmh;
    final etaMinutes = distanceMeters / ((effectiveSpeed * 1000) / 60);
    if (etaMinutes < 1) return '<1 min';
    if (etaMinutes < 60) return '${etaMinutes.ceil()} min';
    final hours = etaMinutes ~/ 60;
    final mins = etaMinutes.ceil() % 60;
    return '${hours}h ${mins}m';
  }

  int _findStopIndex(List<Map<String, dynamic>> stops, String stopName) =>
      stops.indexWhere((s) =>
          (s['name'] ?? '').toString().trim().toLowerCase() ==
          stopName.trim().toLowerCase());

  /// Compare actual bus position vs schedule to determine on-time status
  String _getOnTimeStatus(
      LatLng busPosition, List<Map<String, dynamic>> stops) {
    if (_scheduleData == null) return '';
    final boardingTime = _scheduleData!['boardingTime'] as String;
    if (boardingTime.isEmpty) return '';
    final parts = boardingTime.split(':');
    if (parts.length != 2) return '';
    final now = DateTime.now();
    final scheduled = DateTime(
        now.year, now.month, now.day, int.parse(parts[0]), int.parse(parts[1]));
    final diffMinutes = now.difference(scheduled).inMinutes;
    if (diffMinutes < -2) return 'Early';
    if (diffMinutes <= 5) return 'On Time';
    return 'Delayed ${diffMinutes}m';
  }

  Color _onTimeColor(String status) {
    if (status.startsWith('Delayed')) return const Color(0xFFDC2626);
    if (status == 'Early') return const Color(0xFF2563EB);
    if (status == 'On Time') return const Color(0xFF15803D);
    return const Color(0xFF6B7280);
  }

  bool _updateAndCheckFinalStop({
    required List<Map<String, dynamic>> stops,
    required LatLng busPosition,
    required int destinationIndex,
  }) {
    if (stops.isEmpty) return false;
    if (_currentTargetStopIndex >= stops.length) {
      _currentTargetStopIndex = stops.length - 1;
    }
    final targetStop = stops[_currentTargetStopIndex];
    final targetPos = LatLng(
      (targetStop['lat'] as num).toDouble(),
      (targetStop['lng'] as num).toDouble(),
    );
    final dist = _distBetween(busPosition, targetPos);

    if (dist <= _approachingThresholdMeters &&
        _approachingAnnouncedForIndex != _currentTargetStopIndex) {
      _approachingAnnouncedForIndex = _currentTargetStopIndex;
      final stopName = (targetStop['name'] ?? '').toString();
      _voiceService.speak('Bus is approaching $stopName');
    }

    if (dist <= _arrivalThresholdMeters) {
      if (_currentTargetStopIndex == destinationIndex) return true;
      if (_currentTargetStopIndex < stops.length - 1) {
        _currentTargetStopIndex++;
      }
    }
    return false;
  }

  String _getNextStopName(List<Map<String, dynamic>> stops) {
    if (stops.isEmpty || _trackingStopped) return '---';
    if (_currentTargetStopIndex >= stops.length) return '---';
    return (stops[_currentTargetStopIndex]['name'] ?? '---').toString();
  }

  void _showFinalDestinationPopup(String stopName) {
    if (_finalDestinationShown || !mounted) return;
    _finalDestinationShown = true;
    showGeneralDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black45,
      transitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (_, __, ___) => const SizedBox.shrink(),
      transitionBuilder: (ctx, animation, _, __) {
        final curved =
            CurvedAnimation(parent: animation, curve: Curves.easeOutBack);
        return ScaleTransition(
          scale: Tween<double>(begin: 0.7, end: 1.0).animate(curved),
          child: FadeTransition(
            opacity: Tween<double>(begin: 0, end: 1).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOut),
            ),
            child: _DestinationReachedDialog(stopName: stopName),
          ),
        );
      },
    ).then((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Moving':
        return const Color(0xFF166534);
      case 'Slow':
        return const Color(0xFFB45309);
      case 'Stopped':
        return const Color(0xFFB91C1C);
      default:
        return const Color(0xFF475569);
    }
  }

  int _nearestPolylineIndex(
      {required List<LatLng> polylinePoints, required LatLng busPosition}) {
    if (polylinePoints.isEmpty) return 0;
    int nearestIndex = 0;
    double nearestDist = double.infinity;
    for (int i = 0; i < polylinePoints.length; i++) {
      final d = _distBetween(polylinePoints[i], busPosition);
      if (d < nearestDist) {
        nearestDist = d;
        nearestIndex = i;
      }
    }
    return nearestIndex;
  }

  ({List<LatLng> passedPoints, List<LatLng> remainingPoints})
      _splitPolylineByBusPosition({
    required List<LatLng> polylinePoints,
    required LatLng busPosition,
  }) {
    if (polylinePoints.isEmpty) {
      return (passedPoints: <LatLng>[], remainingPoints: <LatLng>[]);
    }
    if (polylinePoints.length == 1) {
      return (
        passedPoints: [polylinePoints.first],
        remainingPoints: [polylinePoints.first],
      );
    }
    final ni = _nearestPolylineIndex(
        polylinePoints: polylinePoints, busPosition: busPosition);
    return (
      passedPoints: [...polylinePoints.sublist(0, ni + 1), busPosition],
      remainingPoints: [busPosition, ...polylinePoints.sublist(ni)],
    );
  }

  void _showAllStops(BuildContext context, List<Map<String, dynamic>> allStops,
      String routeId) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.5,
        maxChildSize: 0.85,
        minChildSize: 0.3,
        builder: (_, scrollController) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1D5DB),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  const Icon(Icons.route_rounded, color: Color(0xFF059669)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text('All Route Stops',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Divider(),
              Expanded(
                child: ListView.builder(
                  controller: scrollController,
                  itemCount: allStops.length,
                  itemBuilder: (_, i) {
                    final stop = allStops[i];
                    final name = (stop['name'] ?? '').toString();
                    final time = (stop['scheduledTime'] ?? '').toString();
                    return ListTile(
                      dense: true,
                      leading: CircleAvatar(
                        radius: 14,
                        backgroundColor: const Color(0xFFE5E7EB),
                        child: Text('${i + 1}',
                            style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF374151))),
                      ),
                      title: Text(name,
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w500)),
                      trailing: time.isNotEmpty
                          ? Text(time,
                              style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF15803D),
                                  fontWeight: FontWeight.w600))
                          : null,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final args =
        ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
    final String routeId = args['routeId'];
    final String startStop = args['startStop'];
    final String destinationStop = args['destinationStop'];

    return Scaffold(
      body: SafeArea(
        child: StreamBuilder<DocumentSnapshot>(
          stream: FirebaseFirestore.instance
              .collection('routes')
              .doc(routeId)
              .snapshots(),
          builder: (context, routeSnapshot) {
            if (routeSnapshot.hasError) {
              return Center(child: Text('Route error: ${routeSnapshot.error}'));
            }
            if (!routeSnapshot.hasData || !routeSnapshot.data!.exists) {
              return const Center(child: CircularProgressIndicator());
            }

            final routeData =
                routeSnapshot.data!.data() as Map<String, dynamic>;
            final allStops =
                List<Map<String, dynamic>>.from(routeData['stops'] ?? []);
            final polylinePoints =
                _buildPolylinePoints(routeData['polyline'] ?? []);
            final passengerStops =
                _passengerStops(allStops, startStop, destinationStop);
            final stopMarkers =
                _buildStopMarkers(allStops, startStop, destinationStop);

            return StreamBuilder<DocumentSnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('activeTrips')
                  .doc(routeId)
                  .snapshots(),
              builder: (context, tripSnapshot) {
                if (tripSnapshot.hasError) {
                  return Center(
                      child: Text('Trip error: ${tripSnapshot.error}'));
                }

                Map<String, dynamic>? tripData;
                if (tripSnapshot.hasData && tripSnapshot.data!.exists) {
                  tripData = tripSnapshot.data!.data() as Map<String, dynamic>;
                }

                final Set<Marker> allMarkers = {...stopMarkers};
                LatLng initialTarget = polylinePoints.isNotEmpty
                    ? polylinePoints.first
                    : const LatLng(10.1605, 76.4105);

                String speedText = _trackingStopped ? '0 km/h' : '--';
                String statusText = _trackingStopped ? 'Stopped' : 'Waiting';
                String nextStopText = _trackingStopped ? '---' : '--';
                String etaText = _trackingStopped ? '0' : '--';
                String distanceText = _trackingStopped ? '0 m' : '--';
                String onTimeStatus = '';

                List<LatLng> passedRoutePoints = [];
                List<LatLng> remainingRoutePoints = [...polylinePoints];

                final destinationIndex =
                    _findStopIndex(allStops, destinationStop);

                if (!_trackingStopped &&
                    tripData != null &&
                    tripData['status'] == 'running' &&
                    tripData['currentLat'] != null &&
                    tripData['currentLng'] != null) {
                  final busLat = (tripData['currentLat'] as num).toDouble();
                  final busLng = (tripData['currentLng'] as num).toDouble();
                  final busPosition = LatLng(busLat, busLng);

                  if (_lastFirestorePosition == null) {
                    _displayBusPosition = busPosition;
                    _lastFirestorePosition = busPosition;
                  } else if (_lastFirestorePosition != busPosition) {
                    final from = _displayBusPosition ?? _lastFirestorePosition!;
                    _lastFirestorePosition = busPosition;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      _animateBusMarkerTo(from, busPosition);
                    });
                  }

                  final markerPosition = _displayBusPosition ?? busPosition;

                  allMarkers.add(Marker(
                    markerId: const MarkerId('bus'),
                    position: markerPosition,
                    icon: _busMarkerIcon ??
                        BitmapDescriptor.defaultMarkerWithHue(
                            BitmapDescriptor.hueAzure),
                    anchor: const Offset(0.5, 0.5),
                    infoWindow:
                        InfoWindow(title: tripData['busNumber'] ?? 'Bus'),
                  ));

                  initialTarget = markerPosition;

                  final split = _splitPolylineByBusPosition(
                      polylinePoints: polylinePoints, busPosition: busPosition);
                  passedRoutePoints = split.passedPoints;
                  remainingRoutePoints = split.remainingPoints;

                  final rawGpsSpeed =
                      ((tripData['speed'] ?? 0) as num).toDouble();
                  final now = DateTime.now();
                  final movementSpeed = _calculateSpeedFromMovement(
                      currentPosition: busPosition, currentTime: now);
                  final speed = _resolveBestSpeed(
                      rawGpsSpeed: rawGpsSpeed, movementSpeed: movementSpeed);

                  speedText = '${speed.toStringAsFixed(1)} km/h';
                  statusText = _isReallyStopped || speed < 3
                      ? 'Stopped'
                      : speed < 7
                          ? 'Slow'
                          : 'Moving';

                  onTimeStatus = _getOnTimeStatus(busPosition, allStops);

                  if (destinationIndex != -1) {
                    final destPos = LatLng(
                      (allStops[destinationIndex]['lat'] as num).toDouble(),
                      (allStops[destinationIndex]['lng'] as num).toDouble(),
                    );
                    final distMeters = _distBetween(busPosition, destPos);
                    distanceText = _formatDistance(distMeters);
                    etaText =
                        _formatEta(distanceMeters: distMeters, speedKmh: speed);
                  }

                  if (destinationIndex != -1) {
                    final reachedFinal = _updateAndCheckFinalStop(
                      stops: allStops,
                      busPosition: busPosition,
                      destinationIndex: destinationIndex,
                    );
                    nextStopText =
                        reachedFinal ? '---' : _getNextStopName(allStops);
                  } else {
                    nextStopText = _getNextStopName(allStops);
                  }

                  final passengerCurrentIdx = passengerStops.indexWhere((s) =>
                      (s['name'] ?? '').toString().trim().toLowerCase() ==
                      (allStops.isNotEmpty &&
                              _currentTargetStopIndex < allStops.length
                          ? (allStops[_currentTargetStopIndex]['name'] ?? '')
                              .toString()
                              .trim()
                              .toLowerCase()
                          : ''));
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (passengerCurrentIdx >= 0) {
                      _autoScrollToCurrentStop(passengerCurrentIdx);
                    }
                    unawaited(_voiceService.handleAnnouncements(
                      routeId: routeId,
                      stops: allStops,
                      busPosition: busPosition,
                      startStopName: startStop,
                      destinationStopName: destinationStop,
                    ));
                  });
                } else if (!_trackingStopped) {
                  statusText = 'Not running';
                }

                final Set<Polyline> polylines = {};
                if (passedRoutePoints.length >= 2) {
                  polylines.add(Polyline(
                    polylineId: const PolylineId('passed_route'),
                    points: passedRoutePoints,
                    width: 6,
                    color: const Color(0xFF9CA3AF),
                  ));
                }
                if (remainingRoutePoints.length >= 2) {
                  polylines.add(Polyline(
                    polylineId: const PolylineId('remaining_route'),
                    points: remainingRoutePoints,
                    width: 6,
                    color: const Color(0xFF166534),
                  ));
                }
                if (polylines.isEmpty && polylinePoints.length >= 2) {
                  polylines.add(Polyline(
                    polylineId: const PolylineId('full_route'),
                    points: polylinePoints,
                    width: 6,
                    color: const Color(0xFF166634),
                  ));
                }

                final allPointsForBounds = <LatLng>[
                  ...polylinePoints,
                  ...allMarkers.map((m) => m.position),
                ];
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (allPointsForBounds.isNotEmpty) {
                    _fitMapToPoints(allPointsForBounds);
                  }
                });

                return Stack(
                  children: [
                    Positioned.fill(
                      child: GoogleMap(
                        initialCameraPosition:
                            CameraPosition(target: initialTarget, zoom: 13),
                        onMapCreated: (c) => _mapController = c,
                        myLocationButtonEnabled: false,
                        zoomControlsEnabled: false,
                        zoomGesturesEnabled: true,
                        scrollGesturesEnabled: true,
                        rotateGesturesEnabled: true,
                        tiltGesturesEnabled: true,
                        compassEnabled: true,
                        markers: allMarkers,
                        polylines: polylines,
                        padding: const EdgeInsets.only(bottom: 88, top: 100),
                      ),
                    ),

                    // Top bar
                    Positioned(
                      top: 12,
                      left: 12,
                      right: 12,
                      child: Row(
                        children: [
                          Material(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            elevation: 4,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: () => Navigator.pop(context),
                              child: const Padding(
                                padding: EdgeInsets.all(12),
                                child: Icon(Icons.arrow_back, size: 22),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Material(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              elevation: 4,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: () =>
                                    _showAllStops(context, allStops, routeId),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 10),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 10,
                                        height: 10,
                                        decoration: BoxDecoration(
                                          color: _statusColor(statusText),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              '${routeData['busNumber'] ?? 'Bus'} • $statusText',
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 13),
                                            ),
                                            // Schedule info
                                            if (_scheduleData != null &&
                                                (_scheduleData!['boardingTime']
                                                        as String)
                                                    .isNotEmpty)
                                              Text(
                                                'Scheduled: ${_scheduleData!['boardingTime']} → ${_scheduleData!['destinationTime']}',
                                                style: const TextStyle(
                                                    fontSize: 10,
                                                    color: Color(0xFF6B7280)),
                                              ),
                                          ],
                                        ),
                                      ),
                                      // On time badge
                                      if (onTimeStatus.isNotEmpty)
                                        Container(
                                          margin:
                                              const EdgeInsets.only(left: 6),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 7, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: _onTimeColor(onTimeStatus)
                                                .withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            onTimeStatus,
                                            style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                                color:
                                                    _onTimeColor(onTimeStatus)),
                                          ),
                                        ),
                                      const Icon(
                                          Icons.keyboard_arrow_down_rounded,
                                          size: 18,
                                          color: Color(0xFF9CA3AF)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Stop bar
                    Positioned(
                      top: 72,
                      left: 12,
                      right: 12,
                      child: Container(
                        height: 40,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.97),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: const [
                            BoxShadow(
                                color: Color(0x12000000),
                                blurRadius: 8,
                                offset: Offset(0, 3)),
                          ],
                        ),
                        child: GestureDetector(
                          onHorizontalDragEnd: (_) {
                            _userDraggingStopBar = false;
                            final passengerCurrentIdx =
                                passengerStops.indexWhere((s) =>
                                    (s['name'] ?? '')
                                        .toString()
                                        .trim()
                                        .toLowerCase() ==
                                    (allStops.isNotEmpty &&
                                            _currentTargetStopIndex <
                                                allStops.length
                                        ? (allStops[_currentTargetStopIndex]
                                                    ['name'] ??
                                                '')
                                            .toString()
                                            .trim()
                                            .toLowerCase()
                                        : ''));
                            if (passengerCurrentIdx >= 0) {
                              _snapBackToCurrentStop(passengerCurrentIdx);
                            }
                          },
                          onHorizontalDragStart: (_) =>
                              _userDraggingStopBar = true,
                          child: ListView.separated(
                            controller: _stopBarController,
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            itemCount: passengerStops.length,
                            separatorBuilder: (_, __) => const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 2),
                              child: Icon(Icons.arrow_forward_ios,
                                  size: 9, color: Color(0xFF9CA3AF)),
                            ),
                            itemBuilder: (ctx, i) {
                              final stop = passengerStops[i];
                              final sName = (stop['name'] ?? '').toString();
                              final sLower = sName.trim().toLowerCase();
                              final isStart =
                                  sLower == startStop.trim().toLowerCase();
                              final isDest = sLower ==
                                  destinationStop.trim().toLowerCase();
                              final isCurrent = allStops.isNotEmpty &&
                                  _currentTargetStopIndex < allStops.length &&
                                  sLower ==
                                      (allStops[_currentTargetStopIndex]
                                                  ['name'] ??
                                              '')
                                          .toString()
                                          .trim()
                                          .toLowerCase();

                              Color chipColor = const Color(0xFFF1F5F9);
                              Color textColor = const Color(0xFF374151);
                              if (isStart) {
                                chipColor = const Color(0xFFDCFCE7);
                                textColor = const Color(0xFF166534);
                              } else if (isDest) {
                                chipColor = const Color(0xFFFFE4E6);
                                textColor = const Color(0xFFBE123C);
                              } else if (isCurrent) {
                                chipColor = const Color(0xFFDBEAFE);
                                textColor = const Color(0xFF1D4ED8);
                              }

                              return Container(
                                width: _chipWidth - 12,
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: chipColor,
                                  borderRadius: BorderRadius.circular(8),
                                  border: isCurrent
                                      ? Border.all(
                                          color: const Color(0xFF3B82F6),
                                          width: 1.5)
                                      : null,
                                ),
                                child: Text(
                                  sName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: isCurrent
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: textColor,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),

                    // Bottom metrics
                    Positioned(
                      left: 8,
                      right: 8,
                      bottom: 8,
                      child: Container(
                        height: 72,
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.96),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: const [
                            BoxShadow(
                                color: Color(0x16000000),
                                blurRadius: 16,
                                offset: Offset(0, 6)),
                          ],
                        ),
                        child: Row(
                          children: [
                            Expanded(
                                child: _MiniMetricBox(
                                    icon: Icons.schedule_rounded,
                                    title: 'ETA',
                                    value: etaText,
                                    highlighted: true)),
                            const SizedBox(width: 6),
                            Expanded(
                                child: _MiniMetricBox(
                                    icon: Icons.speed_rounded,
                                    title: 'Speed',
                                    value: speedText)),
                            const SizedBox(width: 6),
                            Expanded(
                                child: _MiniMetricBox(
                                    icon: Icons.route_rounded,
                                    title: 'Distance',
                                    value: distanceText)),
                            const SizedBox(width: 6),
                            Expanded(
                                child: _MiniMetricBox(
                                    icon: Icons.location_on_outlined,
                                    title: 'Next',
                                    value: nextStopText)),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _DestinationReachedDialog extends StatefulWidget {
  final String stopName;
  const _DestinationReachedDialog({required this.stopName});

  @override
  State<_DestinationReachedDialog> createState() =>
      _DestinationReachedDialogState();
}

class _DestinationReachedDialogState extends State<_DestinationReachedDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _iconController;
  late final Animation<double> _iconScale;

  @override
  void initState() {
    super.initState();
    _iconController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _iconScale = Tween<double>(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(parent: _iconController, curve: Curves.elasticOut));
    Future.delayed(const Duration(milliseconds: 200), () {
      if (mounted) _iconController.forward();
    });
  }

  @override
  void dispose() {
    _iconController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      elevation: 24,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ScaleTransition(
              scale: _iconScale,
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF16A34A).withValues(alpha: 0.25),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Icon(Icons.flag_rounded,
                    color: Color(0xFF15803D), size: 32),
              ),
            ),
            const SizedBox(height: 16),
            const Text('Destination Reached',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF111827),
                    letterSpacing: -0.3)),
            const SizedBox(height: 8),
            Text('You have arrived at your final destination:',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Colors.grey.shade600)),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFBBF7D0)),
              ),
              child: Text(widget.stopName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF15803D))),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF15803D),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  elevation: 0,
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniMetricBox extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final bool highlighted;

  const _MiniMetricBox({
    required this.icon,
    required this.title,
    required this.value,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: highlighted ? const Color(0xFFECFDF5) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color:
              highlighted ? const Color(0xFFBBF7D0) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 14, color: const Color(0xFF15803D)),
          const SizedBox(height: 3),
          Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 9,
                  color: Color(0xFF6B7280),
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF111827))),
          ),
        ],
      ),
    );
  }
}
