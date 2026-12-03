import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../../services/trip_tracking_service.dart';
import '../../widgets/app_button.dart';
import '../../widgets/info_card.dart';
import '../../widgets/stop_tile.dart';

class SavedRouteDetailsScreen extends StatefulWidget {
  const SavedRouteDetailsScreen({super.key});

  @override
  State<SavedRouteDetailsScreen> createState() =>
      _SavedRouteDetailsScreenState();
}

class _SavedRouteDetailsScreenState extends State<SavedRouteDetailsScreen> {
  final TripTrackingService _trackingService = TripTrackingService();

  bool _busy = false;
  String _status = '';

  Future<Position> _getCurrentPosition() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Location service is turned off');
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw Exception('Location permission denied');
    }
    if (permission == LocationPermission.deniedForever) {
      throw Exception('Location permission permanently denied');
    }

    const LocationSettings locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 1,
    );

    return Geolocator.getCurrentPosition(
      locationSettings: locationSettings,
    );
  }

  Future<void> _startTracking({
    required String routeId,
    required Map<String, dynamic> routeData,
    required bool isCurrentlyRunning,
  }) async {
    if (isCurrentlyRunning) {
      setState(() {
        _status = 'This route is already running';
      });
      return;
    }

    try {
      setState(() {
        _busy = true;
        _status = 'Checking start stop distance...';
      });

      final alreadyRunning =
          await _trackingService.hasAnotherActiveTrip(ignoreRouteId: routeId);

      if (alreadyRunning) {
        setState(() {
          _busy = false;
          _status = 'Only one active route is allowed at a time';
        });
        return;
      }

      final stops = List<Map<String, dynamic>>.from(routeData['stops'] ?? []);
      if (stops.isEmpty) {
        setState(() {
          _busy = false;
          _status = 'No stops found for this route';
        });
        return;
      }

      final startStopIndex = stops.indexWhere((s) => s['type'] == 'start');
      if (startStopIndex == -1) {
        setState(() {
          _busy = false;
          _status = 'Start stop not found in this route';
        });
        return;
      }

      final startStop = stops[startStopIndex];
      final current = await _getCurrentPosition();

      final distance = await _trackingService.distanceInMeters(
        startLat: (startStop['lat'] as num).toDouble(),
        startLng: (startStop['lng'] as num).toDouble(),
        currentLat: current.latitude,
        currentLng: current.longitude,
      );

      if (distance > 150) {
        setState(() {
          _busy = false;
          _status =
              'You must be near the start stop to begin tracking. Distance: ${distance.toStringAsFixed(1)} m';
        });
        return;
      }

      setState(() {
        _status = 'Starting live tracking...';
      });

      await _trackingService.startTracking(
        routeId: routeId,
        busNumber: (routeData['busNumber'] ?? '').toString(),
        busType: (routeData['busType'] ?? '').toString(),
      );

      setState(() {
        _busy = false;
        _status = 'Tracking started successfully';
      });
    } catch (e) {
      setState(() {
        _busy = false;
        _status =
            'Failed to start tracking: ${e.toString().replaceFirst('Exception: ', '')}';
      });
    }
  }

  Future<void> _stopTracking({
    required String routeId,
    required bool isCurrentlyRunning,
  }) async {
    if (!isCurrentlyRunning) {
      setState(() {
        _status = 'This route is not running';
      });
      return;
    }

    try {
      setState(() {
        _busy = true;
        _status = 'Stopping tracking...';
      });

      await _trackingService.stopTracking(routeId: routeId);

      setState(() {
        _busy = false;
        _status = 'Tracking stopped';
      });
    } catch (e) {
      setState(() {
        _busy = false;
        _status =
            'Failed to stop tracking: ${e.toString().replaceFirst('Exception: ', '')}';
      });
    }
  }

  String _stopTypeLabel(Map<String, dynamic> stop) {
    final type = stop['type'];
    if (type == 'start') return 'start';
    if (type == 'end') return 'end';
    return 'mid';
  }

  Color _liveStatusColor(String status) {
    switch (status) {
      case 'running':
        return Colors.green;
      case 'stopped':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  String _liveStatusText(Map<String, dynamic>? tripData) {
    if (tripData == null) return 'Not running';

    final status = (tripData['status'] ?? '').toString();
    if (status == 'running') return 'Running';
    if (status == 'stopped') return 'Stopped';
    return 'Not running';
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final args =
        ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
    final routeId = args['routeId'] as String;

    return Scaffold(
      appBar: AppBar(title: const Text('Saved Route Details')),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('routes')
            .doc(routeId)
            .snapshots(),
        builder: (context, routeSnapshot) {
          if (routeSnapshot.hasError) {
            return Center(child: Text('Error: ${routeSnapshot.error}'));
          }

          if (!routeSnapshot.hasData || !routeSnapshot.data!.exists) {
            return const Center(child: CircularProgressIndicator());
          }

          final routeData = routeSnapshot.data!.data() as Map<String, dynamic>;
          final stops =
              List<Map<String, dynamic>>.from(routeData['stops'] ?? []);

          return StreamBuilder<DocumentSnapshot>(
            stream: FirebaseFirestore.instance
                .collection('activeTrips')
                .doc(routeId)
                .snapshots(),
            builder: (context, tripSnapshot) {
              Map<String, dynamic>? tripData;
              if (tripSnapshot.hasData && tripSnapshot.data!.exists) {
                tripData = tripSnapshot.data!.data() as Map<String, dynamic>;
              }

              final liveStatusRaw = (tripData?['status'] ?? '').toString();
              final isCurrentlyRunning = liveStatusRaw == 'running';
              final liveStatusText = _liveStatusText(tripData);

              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    InfoCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${routeData['startStopName']} → ${routeData['endStopName']}',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${routeData['busNumber']} • ${routeData['busType']}',
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: _liveStatusColor(liveStatusRaw),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Live status: $liveStatusText',
                                style: TextStyle(
                                  color: _liveStatusColor(liveStatusRaw),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          ...stops.asMap().entries.map(
                            (entry) {
                              final index = entry.key;
                              final stop = entry.value;
                              return StopTile(
                                index: index + 1,
                                name: stop['name'],
                                type: _stopTypeLabel(stop),
                              );
                            },
                          ),
                          const SizedBox(height: 16),
                          AppButton(
                            text: _busy
                                ? 'Please wait...'
                                : isCurrentlyRunning
                                    ? 'Tracking Running'
                                    : 'Start Tracking',
                            onTap: (_busy || isCurrentlyRunning)
                                ? () {}
                                : () => _startTracking(
                                      routeId: routeId,
                                      routeData: routeData,
                                      isCurrentlyRunning: isCurrentlyRunning,
                                    ),
                          ),
                          const SizedBox(height: 10),
                          AppButton(
                            text: _busy ? 'Please wait...' : 'Stop Tracking',
                            secondary: true,
                            onTap: (_busy || !isCurrentlyRunning)
                                ? () {}
                                : () => _stopTracking(
                                      routeId: routeId,
                                      isCurrentlyRunning: isCurrentlyRunning,
                                    ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _status,
                            style: const TextStyle(
                              color: Colors.green,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
