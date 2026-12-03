import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../services/route_firestore_service.dart';
import '../../services/routes_api_service.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_input.dart';
import '../../widgets/info_card.dart';
import '../../widgets/stop_tile.dart';

class CreateRouteScreen extends StatefulWidget {
  const CreateRouteScreen({super.key});

  @override
  State<CreateRouteScreen> createState() => _CreateRouteScreenState();
}

class _CreateRouteScreenState extends State<CreateRouteScreen> {
  final _busNumberController = TextEditingController();
  final _busTypeController = TextEditingController();

  final _startStopController = TextEditingController();
  final _middleStopController = TextEditingController();
  final _endStopController = TextEditingController();

  final RouteFirestoreService _routeFirestoreService = RouteFirestoreService();

  final List<Map<String, dynamic>> _stops = [];

  bool _isSaving = false;
  String _status = '';

  @override
  void dispose() {
    _busNumberController.dispose();
    _busTypeController.dispose();
    _startStopController.dispose();
    _middleStopController.dispose();
    _endStopController.dispose();
    super.dispose();
  }

  Future<Position> _getCurrentPosition() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Location service is turned off.');
    }

    LocationPermission permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      throw Exception('Location permission denied.');
    }

    if (permission == LocationPermission.deniedForever) {
      throw Exception('Location permission permanently denied.');
    }

    const LocationSettings locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 1,
    );

    return Geolocator.getCurrentPosition(
      locationSettings: locationSettings,
    );
  }

  Future<void> _addStop({
    required String stopName,
    required String stopType,
  }) async {
    if (stopName.trim().isEmpty) {
      _showSnack('Enter stop name first');
      return;
    }

    if (stopType == 'start' && _stops.any((s) => s['type'] == 'start')) {
      _showSnack('Only one start stop allowed');
      return;
    }

    if (stopType == 'end' && _stops.any((s) => s['type'] == 'end')) {
      _showSnack('Only one end stop allowed');
      return;
    }

    try {
      setState(() {
        _status = 'Capturing GPS for $stopName...';
      });

      final position = await _getCurrentPosition();

      final stop = {
        'name': stopName.trim(),
        'type': stopType,
        'order': _stops.length + 1,
        'lat': position.latitude,
        'lng': position.longitude,
      };

      setState(() {
        _stops.add(stop);
        _status = 'Added ${stop['name']}';
      });

      if (stopType == 'start') {
        _startStopController.clear();
      } else if (stopType == 'middle') {
        _middleStopController.clear();
      } else {
        _endStopController.clear();
      }

      _showSnack('${stop['name']} GPS saved');
    } catch (e) {
      setState(() {
        _status = 'Failed to get location';
      });
      _showSnack(e.toString());
    }
  }

  Future<void> _saveRoute() async {
    if (_busNumberController.text.trim().isEmpty ||
        _busTypeController.text.trim().isEmpty) {
      _showSnack('Enter bus number and bus type');
      return;
    }

    if (_stops.length < 2) {
      _showSnack('Add at least start and end stop');
      return;
    }

    final hasStart = _stops.any((s) => s['type'] == 'start');
    final hasEnd = _stops.any((s) => s['type'] == 'end');

    if (!hasStart || !hasEnd) {
      _showSnack('You must add one start stop and one end stop');
      return;
    }

    final startIndex = _stops.indexWhere((s) => s['type'] == 'start');
    final endIndex = _stops.indexWhere((s) => s['type'] == 'end');

    if (startIndex != 0 || endIndex != _stops.length - 1) {
      _showSnack('Start must be first and end must be last');
      return;
    }

    setState(() {
      _isSaving = true;
      _status = 'Creating real road route...';
    });

    try {
      final origin = LatLng(
        (_stops.first['lat'] as num).toDouble(),
        (_stops.first['lng'] as num).toDouble(),
      );

      final destination = LatLng(
        (_stops.last['lat'] as num).toDouble(),
        (_stops.last['lng'] as num).toDouble(),
      );

      final waypoints = _stops.length > 2
          ? _stops
              .sublist(1, _stops.length - 1)
              .map(
                (s) => LatLng(
                  (s['lat'] as num).toDouble(),
                  (s['lng'] as num).toDouble(),
                ),
              )
              .toList()
          : <LatLng>[];

      final routeResult = await RoutesApiService.getRoute(
        origin: origin,
        destination: destination,
        waypoints: waypoints,
      );

      if (routeResult == null) {
        throw Exception('No route returned from Routes API');
      }

      setState(() {
        _status = 'Saving route in Firebase...';
      });

      await _routeFirestoreService.saveRoute(
        busNumber: _busNumberController.text.trim(),
        busType: _busTypeController.text.trim(),
        stops: List<Map<String, dynamic>>.from(_stops),
        polylinePoints: routeResult.polylinePoints,
        distanceMeters: routeResult.distanceMeters,
        durationText: routeResult.durationText,
      );

      setState(() {
        _isSaving = false;
        _status = 'Route saved successfully';
      });

      _showSnack('Route saved successfully');

      _busNumberController.clear();
      _busTypeController.clear();
      _startStopController.clear();
      _middleStopController.clear();
      _endStopController.clear();

      setState(() {
        _stops.clear();
      });
    } catch (e) {
      setState(() {
        _isSaving = false;
        _status = 'Failed to save route';
      });
      _showSnack(e.toString());
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String _stopLabel(Map<String, dynamic> stop) {
    final type = stop['type'];
    if (type == 'start') return 'start';
    if (type == 'end') return 'end';
    return 'mid';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create Route'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            InfoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Bus Details',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  AppInput(
                    label: 'Bus Number',
                    hint: 'KL 15 AB 1234',
                    controller: _busNumberController,
                  ),
                  const SizedBox(height: 16),
                  AppInput(
                    label: 'Bus Name / Type',
                    hint: 'Super Fast',
                    controller: _busTypeController,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            InfoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Start Stop',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  AppInput(
                    label: 'Start Stop Name',
                    hint: 'Angamaly',
                    controller: _startStopController,
                  ),
                  const SizedBox(height: 10),
                  AppButton(
                    text: 'Add Current GPS Location',
                    secondary: true,
                    onTap: () => _addStop(
                      stopName: _startStopController.text,
                      stopType: 'start',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            InfoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Middle Stops',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  AppInput(
                    label: 'Middle Stop Name',
                    hint: 'Kalady',
                    controller: _middleStopController,
                  ),
                  const SizedBox(height: 10),
                  AppButton(
                    text: 'Add Middle Stop GPS',
                    secondary: true,
                    onTap: () => _addStop(
                      stopName: _middleStopController.text,
                      stopType: 'middle',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            InfoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'End Stop',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  AppInput(
                    label: 'End Stop Name',
                    hint: 'Perumbavoor',
                    controller: _endStopController,
                  ),
                  const SizedBox(height: 10),
                  AppButton(
                    text: 'Add Current GPS Location',
                    secondary: true,
                    onTap: () => _addStop(
                      stopName: _endStopController.text,
                      stopType: 'end',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            InfoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Added Stops',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_stops.isEmpty)
                    const Text('No stops added yet')
                  else
                    ..._stops.asMap().entries.map(
                      (entry) {
                        final index = entry.key;
                        final stop = entry.value;
                        return StopTile(
                          index: index + 1,
                          name: stop['name'],
                          type: _stopLabel(stop),
                        );
                      },
                    ),
                  const SizedBox(height: 16),
                  Text(
                    _status,
                    style: const TextStyle(
                      color: Colors.green,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 16),
                  AppButton(
                    text: _isSaving ? 'Saving Route...' : 'Save Route',
                    onTap: _isSaving ? () {} : _saveRoute,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
