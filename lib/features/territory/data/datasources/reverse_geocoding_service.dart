import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../domain/entities/explorer_territory.dart';
import 'ph_territory_catalog.dart';

typedef ReverseGeocodeResolver = Future<ExplorerTerritory?> Function(
  double latitude,
  double longitude,
);

class ReverseGeocodingService {
  static final ReverseGeocodingService _instance =
      ReverseGeocodingService._internal();

  static ReverseGeocodingService get instance => _instance;

  final ReverseGeocodeResolver? _customResolver;
  final http.Client? _httpClient;

  factory ReverseGeocodingService({
    ReverseGeocodeResolver? customResolver,
    http.Client? httpClient,
  }) {
    if (customResolver != null || httpClient != null) {
      return ReverseGeocodingService._internal(customResolver, httpClient);
    }
    return _instance;
  }

  ReverseGeocodingService._internal([this._customResolver, this._httpClient]);

  Future<ExplorerTerritory> resolveCoordinates({
    required double latitude,
    required double longitude,
  }) async {
    // 1. Try custom resolver (for unit testing / mocked environments)
    if (_customResolver != null) {
      try {
        final resolved = await _customResolver(latitude, longitude);
        if (resolved != null) return resolved;
      } catch (_) {}
    }

    // 2. Try Nominatim reverse geocode via cross-platform package:http (works on Mobile, Desktop, and Web)
    try {
      final onlineResolved = await _queryNominatim(latitude, longitude);
      if (onlineResolved != null) {
        return onlineResolved;
      }
    } catch (e) {
      debugPrint(
        'Reverse geocoding network error ($e). Using local fallback.',
      );
    }

    // 3. Fall back to local catalog bounding boxes
    return PhTerritoryCatalog.resolveCoordinates(
      latitude: latitude,
      longitude: longitude,
    );
  }

  Future<ExplorerTerritory?> _queryNominatim(
    double latitude,
    double longitude,
  ) async {
    final ownsClient = _httpClient == null;
    final client = _httpClient ?? http.Client();
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse?lat=$latitude&lon=$longitude&format=json&zoom=18&addressdetails=1',
      );

      final headers = <String, String>{
        'Accept': 'application/json',
        // Browsers forbid setting User-Agent on XHR/fetch; send on native platforms only.
        if (!kIsWeb) 'User-Agent': 'PokeIring/1.0 (com.ryme.pokeiring)',
      };

      final response = await client
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final address = data['address'] as Map<String, dynamic>?;

        if (address != null) {
          final barangay =
              address['neighbourhood'] ??
              address['suburb'] ??
              address['village'] ??
              address['quarter'] ??
              address['residential'] ??
              address['hamlet'] ??
              'Poblacion';

          final city =
              address['city'] ??
              address['municipality'] ??
              address['town'] ??
              address['county'] ??
              'Lapu-Lapu City';

          final province =
              address['state'] ??
              address['province'] ??
              address['region'] ??
              'Cebu';

          final country = address['country'] ?? 'Philippines';

          return ExplorerTerritory(
            barangay: _cleanName(barangay.toString()),
            city: _cleanName(city.toString()),
            province: _cleanName(province.toString()),
            country: country.toString(),
            isHomeConfirmed: true,
            latitude: latitude,
            longitude: longitude,
          );
        }
      }
    } catch (_) {
      return null;
    } finally {
      if (ownsClient) {
        client.close();
      }
    }
    return null;
  }

  String _cleanName(String raw) {
    if (raw.toLowerCase().startsWith('barangay ')) {
      return raw.substring(9).trim();
    }
    if (raw.toLowerCase().startsWith('brgy. ')) {
      return raw.substring(6).trim();
    }
    if (raw.toLowerCase().startsWith('brgy ')) {
      return raw.substring(5).trim();
    }
    return raw.trim();
  }
}
