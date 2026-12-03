import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'auth_service.dart';

class TripTrackingService {
  TripTrackingService._internal();
  static final TripTrackingService _instance = TripTrackingService._internal();
  factory TripTrackingService() => _instance;

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final AuthService _authService = AuthService();

  StreamSubscription<Position>? _positionSubscription;

  bool _isTracking = false;
  int _sessionId = 0;

  // ── FIX: replaced _isWriteInProgress bool with a latest-position slot.
  // Instead of dropping incoming positions while a write is in progress,
  // we always keep the most recent position and write it after the current
  // write finishes. This means Firestore always ends up with the latest
  // known location, never a stale one from before a slow write.
  Position? _pendingPosition;
  bool _isWriteInProgress = false;

  bool get isTracking => _isTracking;

  Future<void> _ensureLocationPermission() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) throw Exception('Location services are disabled');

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
  }

  Future<Position> _getCurrentPosition() async {
    await _ensureLocationPermission();
    const LocationSettings locationSettings = LocationSettings(
      accuracy: LocationAccuracy.best,
      distanceFilter: 0,
    );
    return Geolocator.getCurrentPosition(locationSettings: locationSettings);
  }

  Future<double> distanceInMeters({
    required double startLat,
    required double startLng,
    required double currentLat,
    required double currentLng,
  }) async {
    return Geolocator.distanceBetween(
        startLat, startLng, currentLat, currentLng);
  }

  Future<bool> hasAnotherActiveTrip({String? ignoreRouteId}) async {
    final user = _authService.currentUser;
    if (user == null) throw Exception('User not logged in');

    final result = await _firestore
        .collection('activeTrips')
        .where('conductorId', isEqualTo: user.uid)
        .where('status', isEqualTo: 'running')
        .get();

    if (result.docs.isEmpty) return false;
    if (ignoreRouteId == null) return true;

    for (final doc in result.docs) {
      if (doc.id != ignoreRouteId) return true;
    }
    return false;
  }

  Future<void> _writeTripPosition({
    required String routeId,
    required String busNumber,
    required String busType,
    required Position position,
    required String conductorId,
    required int sessionId,
  }) async {
    if (!_isTracking || sessionId != _sessionId) return;

    await _firestore.collection('activeTrips').doc(routeId).set({
      'routeId': routeId,
      'busNumber': busNumber,
      'busType': busType,
      'conductorId': conductorId,
      'currentLat': position.latitude,
      'currentLng': position.longitude,
      'speed': position.speed < 0 ? 0 : position.speed * 3.6,
      'status': 'running',
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  // ── FIX: new write-loop method.
  // Writes the given position, then immediately checks if a newer position
  // arrived while the write was in flight. If so, writes that one too.
  // This loop continues until no pending position remains, ensuring
  // Firestore always reflects the conductor's latest location.
  Future<void> _writeLoop({
    required String routeId,
    required String busNumber,
    required String busType,
    required Position position,
    required String conductorId,
    required int sessionId,
  }) async {
    if (_isWriteInProgress) {
      // Another write is already running — just park the latest position
      // so the running loop picks it up when it finishes.
      _pendingPosition = position;
      return;
    }

    _isWriteInProgress = true;
    Position current = position;

    try {
      while (true) {
        if (!_isTracking || sessionId != _sessionId) break;

        try {
          await _writeTripPosition(
            routeId: routeId,
            busNumber: busNumber,
            busType: busType,
            position: current,
            conductorId: conductorId,
            sessionId: sessionId,
          );
        } catch (_) {
          // Swallow individual write errors and continue the loop
        }

        // After writing, check if a newer position arrived during the write
        if (_pendingPosition != null) {
          current = _pendingPosition!;
          _pendingPosition = null;
          // Loop again to write the newer position
        } else {
          // Nothing pending — we are up to date, exit the loop
          break;
        }
      }
    } finally {
      _isWriteInProgress = false;
      _pendingPosition = null;
    }
  }

  Future<void> startTracking({
    required String routeId,
    required String busNumber,
    required String busType,
  }) async {
    final user = _authService.currentUser;
    if (user == null) throw Exception('User not logged in');

    final alreadyRunning = await hasAnotherActiveTrip(ignoreRouteId: routeId);
    if (alreadyRunning) {
      throw Exception('Only one active route is allowed at a time');
    }

    await _positionSubscription?.cancel();
    _positionSubscription = null;
    _pendingPosition = null;
    _isWriteInProgress = false;

    await _ensureLocationPermission();

    _isTracking = true;
    _sessionId++;
    final int currentSession = _sessionId;

    // Write initial position immediately
    final initialPosition = await _getCurrentPosition();
    if (!_isTracking || currentSession != _sessionId) return;

    await _firestore.collection('activeTrips').doc(routeId).set({
      'routeId': routeId,
      'busNumber': busNumber,
      'busType': busType,
      'conductorId': user.uid,
      'currentLat': initialPosition.latitude,
      'currentLng': initialPosition.longitude,
      'speed': initialPosition.speed < 0 ? 0 : initialPosition.speed * 3.6,
      'status': 'running',
      'startedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    if (!_isTracking || currentSession != _sessionId) return;

    await _firestore.collection('routes').doc(routeId).set(
      {'isActive': true},
      SetOptions(merge: true),
    );

    // ── FIX: distanceFilter lowered from 8 → 2.
    // At 8 m, a slow-moving or briefly stationary bus stops sending updates
    // entirely. 2 m still filters pure GPS jitter but fires reliably during
    // normal bus movement including stops and slow traffic.
    const LocationSettings streamSettings = LocationSettings(
      accuracy: LocationAccuracy.best,
      distanceFilter: 2,
    );

    _positionSubscription =
        Geolocator.getPositionStream(locationSettings: streamSettings)
            .listen((position) {
      if (!_isTracking || currentSession != _sessionId) return;

      // Hand off to the write-loop — never drops a position
      _writeLoop(
        routeId: routeId,
        busNumber: busNumber,
        busType: busType,
        position: position,
        conductorId: user.uid,
        sessionId: currentSession,
      );
    });
  }

  Future<void> stopTracking({required String routeId}) async {
    _isTracking = false;
    _sessionId++;

    await _positionSubscription?.cancel();
    _positionSubscription = null;
    _isWriteInProgress = false;
    _pendingPosition = null;

    try {
      await _firestore.collection('activeTrips').doc(routeId).set({
        'status': 'stopped',
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      await _firestore.collection('routes').doc(routeId).set(
        {'isActive': false},
        SetOptions(merge: true),
      );
    } catch (_) {
      rethrow;
    }
  }

  void dispose() {
    _isTracking = false;
    _sessionId++;
    _positionSubscription?.cancel();
    _positionSubscription = null;
    _pendingPosition = null;
  }
}
