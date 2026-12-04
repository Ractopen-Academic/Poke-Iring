import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../../../core/utils/geohash_utils.dart';

enum TravelMode {
  walking('foot', 'Walk', 1.35),
  driving('driving', 'Drive', 8.33);

  final String osrmProfile;
  final String label;
  final double fallbackSpeedMetersPerSec;

  const TravelMode(
    this.osrmProfile,
    this.label,
    this.fallbackSpeedMetersPerSec,
  );
}

class DirectionStep {
  final String instruction;
  final double distanceMeters;
  final double durationSeconds;
  final String maneuverType;

  const DirectionStep({
    required this.instruction,
    required this.distanceMeters,
    required this.durationSeconds,
    this.maneuverType = 'continue',
  });

  String get formattedDistance {
    if (distanceMeters < 1000) {
      return '${distanceMeters.round()} m';
    }
    return '${(distanceMeters / 1000).toStringAsFixed(1)} km';
  }
}

class TravelRoute {
  final List<LatLng> points;
  final double distanceMeters;
  final double durationSeconds;
  final List<DirectionStep> steps;
  final TravelMode mode;
  final bool isOfflineFallback;

  const TravelRoute({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.steps,
    required this.mode,
    this.isOfflineFallback = false,
  });

  String get formattedDistance {
    if (distanceMeters < 1000) {
      return '${distanceMeters.round()} m';
    }
    return '${(distanceMeters / 1000).toStringAsFixed(1)} km';
  }

  String get formattedDuration {
    final totalMinutes = (durationSeconds / 60).ceil().clamp(1, 9999);
    if (totalMinutes < 60) {
      return '$totalMinutes min';
    }
    final hours = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    return mins == 0 ? '$hours hr' : '$hours hr $mins min';
  }
}

/// Fetches street-level walking/driving routes via OSRM with automatic
/// direct-bearing Haversine fallback when offline or unreachable.
class DirectionsService {
  final http.Client? httpClient;

  DirectionsService({this.httpClient});

  /// Builds a universal Google Maps Directions URL for external navigation apps.
  static Uri googleMapsDirectionsUri({
    required double destinationLat,
    required double destinationLng,
    double? originLat,
    double? originLng,
    TravelMode mode = TravelMode.walking,
  }) {
    final params = <String, String>{
      'api': '1',
      'destination': '$destinationLat,$destinationLng',
      'travelmode': mode == TravelMode.walking ? 'walking' : 'driving',
    };
    if (originLat != null && originLng != null) {
      params['origin'] = '$originLat,$originLng';
    }
    return Uri.https('www.google.com', '/maps/dir/', params);
  }

  Future<TravelRoute> getRoute({
    required LatLng origin,
    required LatLng destination,
    TravelMode mode = TravelMode.walking,
  }) async {
    final ownsClient = httpClient == null;
    final client = httpClient ?? http.Client();
    try {
      final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/${mode.osrmProfile}/'
        '${origin.longitude},${origin.latitude};'
        '${destination.longitude},${destination.latitude}'
        '?overview=full&geometries=geojson&steps=true',
      );

      final response = await client
          .get(url, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final jsonMap = jsonDecode(response.body) as Map<String, dynamic>;
        final routes = jsonMap['routes'] as List<dynamic>?;
        if (routes != null && routes.isNotEmpty) {
          final primary = Map<String, dynamic>.from(routes.first as Map);
          final geometry = primary['geometry'] as Map<String, dynamic>?;
          final coords = geometry?['coordinates'] as List<dynamic>? ?? const [];
          final points = coords
              .whereType<List>()
              .where((c) => c.length >= 2)
              .map(
                (c) =>
                    LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()),
              )
              .toList();

          final distanceMeters =
              (primary['distance'] as num?)?.toDouble() ??
              GeohashUtils.distanceKm(
                    origin.latitude,
                    origin.longitude,
                    destination.latitude,
                    destination.longitude,
                  ) *
                  1000.0;
          final durationSeconds =
              (primary['duration'] as num?)?.toDouble() ??
              (distanceMeters / mode.fallbackSpeedMetersPerSec);

          final steps = _parseOsrmSteps(primary);

          if (points.length >= 2) {
            return TravelRoute(
              points: points,
              distanceMeters: distanceMeters,
              durationSeconds: durationSeconds,
              steps: steps.isNotEmpty
                  ? steps
                  : _fallbackSteps(
                      origin,
                      destination,
                      distanceMeters,
                      durationSeconds,
                    ),
              mode: mode,
              isOfflineFallback: false,
            );
          }
        }
      }
    } catch (_) {
      // Fall back cleanly to direct bearing route
    } finally {
      if (ownsClient) {
        client.close();
      }
    }

    return buildDirectFallbackRoute(
      origin: origin,
      destination: destination,
      mode: mode,
    );
  }

  static TravelRoute buildDirectFallbackRoute({
    required LatLng origin,
    required LatLng destination,
    TravelMode mode = TravelMode.walking,
  }) {
    final distMeters =
        GeohashUtils.distanceKm(
          origin.latitude,
          origin.longitude,
          destination.latitude,
          destination.longitude,
        ) *
        1000.0;
    final durationSec = distMeters / mode.fallbackSpeedMetersPerSec;
    return TravelRoute(
      points: [origin, destination],
      distanceMeters: distMeters,
      durationSeconds: durationSec,
      steps: _fallbackSteps(origin, destination, distMeters, durationSec),
      mode: mode,
      isOfflineFallback: true,
    );
  }

  static List<DirectionStep> _parseOsrmSteps(Map<String, dynamic> route) {
    final legs = route['legs'] as List<dynamic>? ?? const [];
    final parsed = <DirectionStep>[];
    for (final leg in legs) {
      if (leg is! Map) continue;
      final steps = leg['steps'] as List<dynamic>? ?? const [];
      for (final rawStep in steps) {
        if (rawStep is! Map) continue;
        final maneuver =
            rawStep['maneuver'] as Map<String, dynamic>? ?? const {};
        final type = (maneuver['type'] as String? ?? 'continue').toLowerCase();
        final modifier = (maneuver['modifier'] as String? ?? '').toLowerCase();
        final roadName = (rawStep['name'] as String? ?? '').trim();
        final dist = (rawStep['distance'] as num?)?.toDouble() ?? 0.0;
        final dur = (rawStep['duration'] as num?)?.toDouble() ?? 0.0;

        final instruction = _formatInstruction(type, modifier, roadName);
        parsed.add(
          DirectionStep(
            instruction: instruction,
            distanceMeters: dist,
            durationSeconds: dur,
            maneuverType: type,
          ),
        );
      }
    }
    return parsed;
  }

  static String _formatInstruction(
    String type,
    String modifier,
    String roadName,
  ) {
    final ontoRoad = roadName.isNotEmpty ? ' onto $roadName' : '';
    switch (type) {
      case 'depart':
        return roadName.isNotEmpty
            ? 'Head ${_readableModifier(modifier)} on $roadName'
            : 'Start heading toward the cat sighting';
      case 'arrive':
        return 'Arrive at the cat sighting';
      case 'turn':
      case 'end of road':
      case 'fork':
        return 'Turn ${_readableModifier(modifier)}$ontoRoad'.trim();
      case 'roundabout':
      case 'rotary':
        return 'Enter roundabout$ontoRoad';
      default:
        return roadName.isNotEmpty
            ? 'Continue on $roadName'
            : 'Continue straight';
    }
  }

  static String _readableModifier(String modifier) {
    switch (modifier) {
      case 'left':
        return 'left';
      case 'right':
        return 'right';
      case 'slight left':
        return 'slight left';
      case 'slight right':
        return 'slight right';
      case 'sharp left':
        return 'sharp left';
      case 'sharp right':
        return 'sharp right';
      case 'uturn':
        return 'around';
      default:
        return 'straight';
    }
  }

  static List<DirectionStep> _fallbackSteps(
    LatLng origin,
    LatLng destination,
    double distanceMeters,
    double durationSeconds,
  ) {
    final cardinal = _bearingToCardinal(origin, destination);
    return [
      DirectionStep(
        instruction: 'Head $cardinal directly toward the cat sighting',
        distanceMeters: distanceMeters,
        durationSeconds: durationSeconds,
        maneuverType: 'depart',
      ),
      const DirectionStep(
        instruction: 'Arrive at the cat sighting location',
        distanceMeters: 0,
        durationSeconds: 0,
        maneuverType: 'arrive',
      ),
    ];
  }

  static String _bearingToCardinal(LatLng from, LatLng to) {
    final lat1 = from.latitude * math.pi / 180.0;
    final lat2 = to.latitude * math.pi / 180.0;
    final dLon = (to.longitude - from.longitude) * math.pi / 180.0;

    final y = math.sin(dLon) * math.cos(lat2);
    final x =
        math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
    final brng = (math.atan2(y, x) * 180.0 / math.pi + 360.0) % 360.0;

    const dirs = [
      'north',
      'northeast',
      'east',
      'southeast',
      'south',
      'southwest',
      'west',
      'northwest',
    ];
    final idx = ((brng + 22.5) / 45.0).floor() % 8;
    return dirs[idx];
  }
}
