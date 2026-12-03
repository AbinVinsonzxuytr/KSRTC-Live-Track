import 'dart:convert';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;

class RoutesApiService {
  static const String _apiKey = 'AIzaSyASjS3inIvzrimLyBUwJ1IO9BbWEE3BQis';

  static Future<RouteResult?> getRoute({
    required LatLng origin,
    required LatLng destination,
    List<LatLng> waypoints = const [],
  }) async {
    final uri = Uri.parse(
      'https://routes.googleapis.com/directions/v2:computeRoutes',
    );

    final body = {
      "origin": {
        "location": {
          "latLng": {
            "latitude": origin.latitude,
            "longitude": origin.longitude,
          }
        }
      },
      "destination": {
        "location": {
          "latLng": {
            "latitude": destination.latitude,
            "longitude": destination.longitude,
          }
        }
      },
      "intermediates": waypoints
          .map(
            (p) => {
              "location": {
                "latLng": {
                  "latitude": p.latitude,
                  "longitude": p.longitude,
                }
              }
            },
          )
          .toList(),
      "travelMode": "DRIVE",
      "routingPreference": "TRAFFIC_UNAWARE",
      "polylineQuality": "HIGH_QUALITY",
      "polylineEncoding": "ENCODED_POLYLINE",
      "computeAlternativeRoutes": false,
      "languageCode": "en-US",
      "units": "METRIC",
    };

    final response = await http.post(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'X-Goog-Api-Key': _apiKey,
        'X-Goog-FieldMask':
            'routes.distanceMeters,routes.duration,routes.polyline.encodedPolyline',
      },
      body: jsonEncode(body),
    );

    if (response.statusCode != 200) {
      throw Exception(
          'Routes API failed: ${response.statusCode} ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final routes = data['routes'] as List<dynamic>?;

    if (routes == null || routes.isEmpty) {
      return null;
    }

    final route = routes.first as Map<String, dynamic>;
    final distanceMeters = route['distanceMeters'] as int? ?? 0;
    final duration = route['duration'] as String? ?? '0s';
    final encoded = ((route['polyline']
            as Map<String, dynamic>?)?['encodedPolyline'] as String?) ??
        '';

    return RouteResult(
      distanceMeters: distanceMeters,
      durationText: duration,
      polylinePoints: _decodePolyline(encoded),
    );
  }

  static List<LatLng> _decodePolyline(String encoded) {
    final List<LatLng> polylineCoordinates = [];
    int index = 0;
    int lat = 0;
    int lng = 0;

    while (index < encoded.length) {
      int b;
      int shift = 0;
      int result = 0;

      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);

      final dlat = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      lat += dlat;

      shift = 0;
      result = 0;

      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);

      final dlng = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      lng += dlng;

      polylineCoordinates.add(LatLng(lat / 1E5, lng / 1E5));
    }

    return polylineCoordinates;
  }
}

class RouteResult {
  final int distanceMeters;
  final String durationText;
  final List<LatLng> polylinePoints;

  RouteResult({
    required this.distanceMeters,
    required this.durationText,
    required this.polylinePoints,
  });
}
