import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:latlong2/latlong.dart';
import 'package:pokeiring/core/services/location_service.dart';
import 'package:pokeiring/features/map/data/services/directions_service.dart';
import 'package:pokeiring/features/map/domain/entities/user_location.dart';
import 'package:pokeiring/features/map/presentation/pages/live_map_page.dart';
import 'package:pokeiring/features/map/presentation/widgets/cat_marker_avatar.dart';
import 'package:pokeiring/features/scanner/domain/entities/cat_sighting.dart';
import 'package:pokeiring/features/scanner/domain/repositories/cat_scanner_repository.dart';
import 'package:pokeiring/features/scanner/domain/entities/cat_scan_result.dart';
import 'package:pokeiring/features/scanner/presentation/widgets/cat_sighting_detail_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeLocationService implements LocationService {
  final UserLocation? location;
  _FakeLocationService(this.location);

  @override
  Future<LocationAccessStatus> checkStatus() async =>
      LocationAccessStatus.granted;

  @override
  Future<UserLocation?> getCurrentLocation() async => location;

  @override
  Stream<UserLocation> get onLocationChanged => const Stream.empty();

  @override
  Stream<bool> get onServiceStatusChanged => const Stream.empty();

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;

  @override
  Future<LocationAccessStatus> requestPermission() async =>
      LocationAccessStatus.granted;
}

class _FakeMultiLocationRepo implements CatScannerRepository {
  final List<CatSighting> sightings;
  double? lastRequestedRadiusKm;
  _FakeMultiLocationRepo(this.sightings);

  @override
  Future<void> boopSighting({
    required String sightingId,
    required String userId,
  }) async {}

  @override
  Future<Uint8List> generateStickerCutout({
    required Uint8List imageBytes,
    required CatScanResult scanResult,
    bool asSilhouette = false,
  }) async => Uint8List(0);

  @override
  Future<CatSighting?> getLatestSighting({String? userId}) async =>
      sightings.isNotEmpty ? sightings.first : null;

  @override
  Future<CatSighting> saveSighting({
    required CatSighting sighting,
    required Uint8List originalBytes,
    required Uint8List stickerBytes,
  }) async => sighting;

  @override
  Future<CatScanResult> scanImage(Uint8List imageBytes) async =>
      CatScanResult.notACat('unused');

  @override
  Future<void> voteSighting({
    required String sightingId,
    required String userId,
    required bool isCat,
  }) async {}

  @override
  Stream<List<CatSighting>> watchNearbySightings({
    required double latitude,
    required double longitude,
    double radiusKm = 5.0,
  }) {
    lastRequestedRadiusKm = radiusKm;
    return Stream.value(sightings);
  }
}

String _samplePngDataUri() {
  final testImg = img.Image(width: 16, height: 16);
  img.fill(testImg, color: img.ColorRgb8(245, 140, 40));
  final bytes = img.encodePng(testImg);
  return 'data:image/png;base64,${base64Encode(bytes)}';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('DirectionsService', () {
    test('parses OSRM GeoJSON route and turn-by-turn steps', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.host, equals('router.project-osrm.org'));
        expect(request.url.path, contains('/foot/'));
        return http.Response(
          jsonEncode({
            'routes': [
              {
                'distance': 480.0,
                'duration': 360.0,
                'geometry': {
                  'type': 'LineString',
                  'coordinates': [
                    [123.9720, 10.3140],
                    [123.9730, 10.3150],
                    [123.9740, 10.3160],
                  ],
                },
                'legs': [
                  {
                    'steps': [
                      {
                        'distance': 280.0,
                        'duration': 210.0,
                        'name': 'M.L. Quezon National Highway',
                        'maneuver': {'type': 'depart', 'modifier': 'right'},
                      },
                      {
                        'distance': 200.0,
                        'duration': 150.0,
                        'name': 'Bankal Road',
                        'maneuver': {'type': 'turn', 'modifier': 'left'},
                      },
                      {
                        'distance': 0.0,
                        'duration': 0.0,
                        'name': '',
                        'maneuver': {'type': 'arrive'},
                      },
                    ],
                  },
                ],
              },
            ],
          }),
          200,
        );
      });

      final service = DirectionsService(httpClient: mockClient);
      final route = await service.getRoute(
        origin: const LatLng(10.3140, 123.9720),
        destination: const LatLng(10.3160, 123.9740),
        mode: TravelMode.walking,
      );

      expect(route.isOfflineFallback, isFalse);
      expect(route.points.length, equals(3));
      expect(route.formattedDistance, equals('480 m'));
      expect(route.formattedDuration, equals('6 min'));
      expect(route.steps.length, equals(3));
      expect(route.steps[1].instruction, equals('Turn left onto Bankal Road'));
      expect(route.steps[2].instruction, equals('Arrive at the cat sighting'));
    });

    test(
      'falls back to direct bearing route when offline or OSRM fails',
      () async {
        final mockClient = MockClient((_) async => http.Response('error', 503));
        final service = DirectionsService(httpClient: mockClient);

        final route = await service.getRoute(
          origin: const LatLng(10.3140, 123.9720),
          destination: const LatLng(10.3200, 123.9780),
          mode: TravelMode.driving,
        );

        expect(route.isOfflineFallback, isTrue);
        expect(route.points.length, equals(2));
        expect(route.distanceMeters, greaterThan(500));
        expect(route.steps.first.instruction, contains('Head northeast'));
      },
    );

    test('builds valid Google Maps external directions URI', () {
      final uri = DirectionsService.googleMapsDirectionsUri(
        originLat: 10.3140,
        originLng: 123.9720,
        destinationLat: 10.3185,
        destinationLng: 123.9780,
        mode: TravelMode.walking,
      );

      expect(uri.host, equals('www.google.com'));
      expect(uri.path, equals('/maps/dir/'));
      expect(uri.queryParameters['destination'], equals('10.3185,123.978'));
      expect(uri.queryParameters['travelmode'], equals('walking'));
    });
  });

  group('Travel to Cat Sighting UI', () {
    testWidgets(
      'CatSightingDetailSheet shows Directions button and fires callback',
      (tester) async {
        var directionsTapped = false;
        final sighting = CatSighting(
          id: 'detail-sighting-1',
          userId: 'u1',
          authorName: 'WhiskersAce',
          photoUrl: '',
          stickerUrl: '',
          latitude: 10.3155,
          longitude: 123.9730,
          geohash: 'w721x',
          barangay: 'Bankal',
          city: 'Lapu-Lapu City',
          region: 'Central Visayas',
          country: 'Philippines',
          breed: 'Calico (Puspin)',
          coatPattern: 'Calico',
          dominantColor: 'Orange, Black & White',
          rarityMultiplier: 1.4,
          pawPoints: 120,
          quirk: 'Sunbathing near the gate.',
          createdAt: DateTime.now(),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: CatSightingDetailSheet(
                sighting: sighting,
                currentUserId: 'u2',
                onBoop: () {},
                onDirections: () => directionsTapped = true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Directions'), findsOneWidget);
        await tester.tap(find.text('Directions'));
        await tester.pumpAndSettle();
        expect(directionsTapped, isTrue);
      },
    );

    testWidgets(
      'Tapping a cat marker on LiveMapPage opens sheet and starts directions on tap',
      (tester) async {
        final mockClient = MockClient((_) async {
          return http.Response(
            jsonEncode({
              'routes': [
                {
                  'distance': 620.0,
                  'duration': 420.0,
                  'geometry': {
                    'type': 'LineString',
                    'coordinates': [
                      [123.9720, 10.3140],
                      [123.9730, 10.3155],
                    ],
                  },
                  'legs': [
                    {
                      'steps': [
                        {
                          'distance': 620.0,
                          'duration': 420.0,
                          'name': 'Bankal Main Street',
                          'maneuver': {
                            'type': 'depart',
                            'modifier': 'straight',
                          },
                        },
                      ],
                    },
                  ],
                },
              ],
            }),
            200,
          );
        });

        final dataUri = _samplePngDataUri();
        final tappedTarget = CatSighting(
          id: 'tap-cat-1',
          userId: 'u1',
          authorName: 'WhiskersAce',
          photoUrl: dataUri,
          stickerUrl: dataUri,
          latitude: 10.3145,
          longitude: 123.9725,
          geohash: 'w721x',
          barangay: 'Bankal',
          city: 'Lapu-Lapu City',
          region: 'Central Visayas',
          country: 'Philippines',
          breed: 'Calico (Puspin)',
          coatPattern: 'Calico',
          dominantColor: 'Orange & White',
          rarityMultiplier: 1.4,
          pawPoints: 120,
          quirk: 'Waiting on the porch.',
          createdAt: DateTime.now(),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: LiveMapPage(
              locationService: _FakeLocationService(
                UserLocation(
                  latitude: 10.3140,
                  longitude: 123.9720,
                  accuracy: 5.0,
                  timestamp: DateTime(2026, 12, 4),
                ),
              ),
              scannerRepository: _FakeMultiLocationRepo([tappedTarget]),
              directionsService: DirectionsService(httpClient: mockClient),
              isMapActive: true,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));

        // No "Travel to Last Cat" button; user taps a cat marker on the map instead
        expect(find.text('Travel to Last Cat'), findsNothing);
        expect(find.byType(CatMarkerAvatar), findsOneWidget);

        await tester.tap(find.byType(CatMarkerAvatar));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.byType(CatSightingDetailSheet), findsOneWidget);
        expect(find.text('Directions'), findsOneWidget);

        await tester.ensureVisible(find.text('Directions'));
        await tester.tap(find.text('Directions'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.byType(PolylineLayer), findsOneWidget);
        expect(find.textContaining('Directions to Calico'), findsOneWidget);
        expect(find.textContaining('7 min (620 m)'), findsOneWidget);
        expect(find.text('Walk'), findsOneWidget);
        expect(find.text('Drive'), findsOneWidget);
        expect(find.text('Maps Link'), findsOneWidget);

        // End route
        await tester.tap(find.byTooltip('End Route'));
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byType(PolylineLayer), findsNothing);
      },
    );

    testWidgets(
      'CatSightingDetailSheet renders full photoUrl and LiveMapPage shows distant location markers with sticker images',
      (tester) async {
        final dataUri = _samplePngDataUri();
        final cebuSighting = CatSighting(
          id: 'loc-cebu-1',
          userId: 'u1',
          authorName: 'ExplorerA',
          photoUrl: dataUri,
          stickerUrl: dataUri,
          latitude: 10.3140,
          longitude: 123.9720,
          geohash: 'w721x',
          barangay: 'Bankal',
          city: 'Lapu-Lapu City',
          region: 'Central Visayas',
          country: 'Philippines',
          breed: 'Calico',
          coatPattern: 'Calico',
          dominantColor: 'Orange & White',
          rarityMultiplier: 1.4,
          pawPoints: 110,
          quirk: 'Sunny porch cat.',
          createdAt: DateTime.now(),
        );
        final nearbyDifferentSpot = cebuSighting.copyWith(
          id: 'loc-pajo-2',
          latitude: 10.3155,
          longitude: 123.9735,
          barangay: 'Pajo',
          city: 'Lapu-Lapu City',
          breed: 'Siamese',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: CatSightingDetailSheet(
                sighting: cebuSighting,
                currentUserId: 'u2',
                onBoop: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Both the circular sticker avatar and the full photo preview render
        expect(find.byType(Image), findsNWidgets(2));

        final multiRepo = _FakeMultiLocationRepo([
          cebuSighting,
          nearbyDifferentSpot,
        ]);

        await tester.pumpWidget(
          MaterialApp(
            home: LiveMapPage(
              locationService: _FakeLocationService(
                UserLocation(
                  latitude: 10.3140,
                  longitude: 123.9720,
                  accuracy: 5.0,
                  timestamp: DateTime(2026, 12, 4),
                ),
              ),
              scannerRepository: multiRepo,
              isMapActive: true,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));

        // Unfiltered radius so sightings across locations are kept
        expect(multiRepo.lastRequestedRadiusKm, equals(0));
        expect(find.byType(CatMarkerAvatar), findsNWidgets(2));
        expect(find.byType(Image), findsNWidgets(2));
      },
    );
  });
}
