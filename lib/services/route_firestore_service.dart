import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'auth_service.dart';

class RouteFirestoreService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final AuthService _authService = AuthService();

  Future<void> saveRoute({
    required String busNumber,
    required String busType,
    required List<Map<String, dynamic>> stops,
    required List<LatLng> polylinePoints,
    required int distanceMeters,
    required String durationText,
  }) async {
    final user = _authService.currentUser;
    if (user == null) {
      throw Exception('User not logged in');
    }

    final userDoc = await _firestore.collection('users').doc(user.uid).get();
    final userData = userDoc.data();

    if (userData == null) {
      throw Exception('User data not found');
    }

    final routeRef = _firestore.collection('routes').doc();

    await routeRef.set({
      'routeId': routeRef.id,
      'busNumber': busNumber.trim(),
      'busType': busType.trim(),
      'startStopName': stops.first['name'],
      'endStopName': stops.last['name'],
      'stops': stops,
      'polyline': polylinePoints
          .map((p) => {
                'lat': p.latitude,
                'lng': p.longitude,
              })
          .toList(),
      'distanceMeters': distanceMeters,
      'durationText': durationText,
      'isActive': false,
      'createdBy': user.uid,
      'createdByLoginId': userData['loginId'],
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}
