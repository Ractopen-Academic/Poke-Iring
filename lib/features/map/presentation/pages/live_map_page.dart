import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_config.dart';
import '../../../../core/services/audio_haptic_service.dart';
import '../../../../core/services/location_service.dart';
import '../../../../core/services/location_service_impl.dart';
import '../../../../core/utils/geohash_utils.dart';
import '../../../../core/widgets/feline_status_banner.dart';
import '../../../scanner/data/repositories/cat_scanner_repository_impl.dart';
import '../../../scanner/domain/entities/cat_sighting.dart';
import '../../../scanner/domain/repositories/cat_scanner_repository.dart';
import '../../../scanner/presentation/widgets/cat_sighting_detail_sheet.dart';
import '../../data/datasources/cached_tile_provider.dart';
import '../../domain/entities/user_location.dart';
import '../widgets/cat_marker_avatar.dart';
import '../widgets/cute_paw_compass_pointer.dart';
import '../widgets/peeking_cat_recenter_button.dart';

class LiveMapPage extends StatefulWidget {
  final LatLng initialCenter;
  final VoidCallback? onPointerDown;
  final VoidCallback? onPointerUp;
  final VoidCallback? onClose;
  final VoidCallback? onTileError;
  final LocationService? locationService;
  final CatScannerRepository? scannerRepository;
  final String currentUserId;
  final bool isMapActive;
  final GlobalKey? locationBadgeKey;
  final GlobalKey? compassKey;
  final GlobalKey? recenterButtonKey;

  const LiveMapPage({
    super.key,
    this.initialCenter = const LatLng(10.3140, 123.9720),
    this.onPointerDown,
    this.onPointerUp,
    this.onClose,
    this.onTileError,
    this.locationService,
    this.scannerRepository,
    this.currentUserId = 'default-explorer',
    this.isMapActive = true,
    this.locationBadgeKey,
    this.compassKey,
    this.recenterButtonKey,
  });

  @override
  State<LiveMapPage> createState() => _LiveMapPageState();
}

class _LiveMapPageState extends State<LiveMapPage>
    with TickerProviderStateMixin {
  final MapController _mapController = MapController();
  late final AnimationController _rotationController;
  late final AnimationController _moveController;
  late final TileProvider _tileProvider;
  late final LocationService _locationService;
  late final CatScannerRepository _scannerRepository;
  StreamSubscription<UserLocation>? _locationSubscription;
  StreamSubscription<List<CatSighting>>? _sightingsSubscription;
  List<CatSighting> _nearbySightings = const [];
  UserLocation? _currentUserLocation;
  LatLng? _sightingsCenter;
  bool _hasCenteredOnUser = false;

  final ValueNotifier<double> _rotationNotifier = ValueNotifier<double>(0.0);
  final ValueNotifier<bool> _offCenterNotifier = ValueNotifier<bool>(false);
  bool _hasTileError = false;
  DateTime? _lastRecenterTapTime;

  @override
  void initState() {
    super.initState();
    _tileProvider = CachedTileProvider();
    _locationService = widget.locationService ?? LocationServiceImpl();
    _scannerRepository = widget.scannerRepository ?? CatScannerRepositoryImpl();
    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _moveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );

    if (widget.isMapActive) {
      _initLocation();
      _initSightings();
    }
  }

  void _initSightings([LatLng? center]) {
    final target = center ?? _sightingsCenter ?? widget.initialCenter;
    _sightingsCenter = target;
    _sightingsSubscription?.cancel();
    _sightingsSubscription = _scannerRepository
        .watchNearbySightings(
          latitude: target.latitude,
          longitude: target.longitude,
          radiusKm: 25.0,
        )
        .listen((sightings) {
          if (mounted) {
            setState(() {
              _nearbySightings = sightings;
            });
          }
        });
  }

  @override
  void didUpdateWidget(covariant LiveMapPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isMapActive != oldWidget.isMapActive) {
      if (widget.isMapActive) {
        _initLocation();
        _initSightings();
      } else {
        _pauseLocation();
        _sightingsSubscription?.cancel();
      }
    }
  }

  Future<void> _initLocation() async {
    final location = await _locationService.getCurrentLocation();
    if (!mounted) return;

    if (location != null) {
      setState(() {
        _currentUserLocation = location;
      });
      final newLatLng = LatLng(location.latitude, location.longitude);
      if (!_hasCenteredOnUser) {
        _hasCenteredOnUser = true;
        _mapController.move(newLatLng, _mapController.camera.zoom);
      }
      final watchedCenter = _sightingsCenter ?? widget.initialCenter;
      if (GeohashUtils.distanceKm(
            watchedCenter.latitude,
            watchedCenter.longitude,
            newLatLng.latitude,
            newLatLng.longitude,
          ) >
          2.0) {
        _initSightings(newLatLng);
      }
    }

    _subscribeToLocation();
  }

  void _subscribeToLocation() {
    _locationSubscription?.cancel();
    _locationSubscription = _locationService.onLocationChanged.listen((loc) {
      if (!mounted) return;
      final wasNull = _currentUserLocation == null;
      setState(() {
        _currentUserLocation = loc;
      });
      if (wasNull && !_hasCenteredOnUser) {
        _hasCenteredOnUser = true;
        _mapController.move(
          LatLng(loc.latitude, loc.longitude),
          _mapController.camera.zoom,
        );
      }
    });
  }

  void _pauseLocation() {
    _locationSubscription?.cancel();
    _locationSubscription = null;
  }

  @override
  void dispose() {
    _pauseLocation();
    _sightingsSubscription?.cancel();
    _rotationNotifier.dispose();
    _offCenterNotifier.dispose();
    _rotationController.dispose();
    _moveController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _onPointerDown() {
    widget.onPointerDown?.call();
  }

  void _onPointerUp() {
    widget.onPointerUp?.call();
  }

  void _recenter() {
    if (_rotationController.isAnimating) return;

    if (_currentUserLocation == null) {
      _initLocation();
    }

    final startCenter = _mapController.camera.center;
    final startZoom = _mapController.camera.zoom;
    final targetCenter = _currentUserLocation != null
        ? LatLng(
            _currentUserLocation!.latitude,
            _currentUserLocation!.longitude,
          )
        : widget.initialCenter;

    final now = DateTime.now();
    final isConsecutiveTap =
        _lastRecenterTapTime != null &&
        now.difference(_lastRecenterTapTime!).inMilliseconds <= 3000;

    final distanceMeters = const Distance().distance(startCenter, targetCenter);
    final isAlreadyCentered = distanceMeters < 20.0;

    // When already centered, tapping again (or within 3s consecutive tap) fixes orientation to North
    if (isAlreadyCentered || isConsecutiveTap) {
      _lastRecenterTapTime = null;
      _resetToNorth();
      return;
    }

    _lastRecenterTapTime = now;

    if (_moveController.isAnimating) {
      _moveController.stop();
    }

    const targetZoom = 16.0;

    final latTween = Tween<double>(
      begin: startCenter.latitude,
      end: targetCenter.latitude,
    );
    final lngTween = Tween<double>(
      begin: startCenter.longitude,
      end: targetCenter.longitude,
    );
    final zoomTween = Tween<double>(begin: startZoom, end: targetZoom);

    final anim = CurvedAnimation(
      parent: _moveController,
      curve: Curves.easeOutCubic,
    );

    void listener() {
      _mapController.move(
        LatLng(latTween.evaluate(anim), lngTween.evaluate(anim)),
        zoomTween.evaluate(anim),
      );
    }

    anim.addListener(listener);
    _moveController.forward(from: 0.0).then((_) {
      anim.removeListener(listener);
      _offCenterNotifier.value = false;
    });

    if (_currentUserLocation == null) {
      _initLocation();
    }
  }

  void _resetToNorth() {
    if (_rotationController.isAnimating) {
      _rotationController.stop();
    }

    var start = _rotationNotifier.value % 360;
    if (start > 180) start -= 360;
    if (start < -180) start += 360;

    if (start.abs() < 0.5) {
      _mapController.rotate(0.0);
      _rotationNotifier.value = 0.0;
      return;
    }

    final anim = Tween<double>(begin: start, end: 0.0).animate(
      CurvedAnimation(parent: _rotationController, curve: Curves.easeOutCubic),
    );

    void listener() {
      _mapController.rotate(anim.value);
      _rotationNotifier.value = anim.value;
    }

    anim.addListener(listener);
    _rotationController.forward(from: 0.0).then((_) {
      anim.removeListener(listener);
    });
  }

  @override
  Widget build(BuildContext context) {
    final activeLocation = _currentUserLocation != null
        ? LatLng(
            _currentUserLocation!.latitude,
            _currentUserLocation!.longitude,
          )
        : widget.initialCenter;

    return Scaffold(
      backgroundColor: AppColors.dynamicBackground,
      body: Stack(
        children: [
          Listener(
            onPointerDown: (_) => _onPointerDown(),
            onPointerUp: (_) => _onPointerUp(),
            onPointerCancel: (_) => _onPointerUp(),
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: activeLocation,
                initialZoom: 16.0,
                minZoom: 12.0,
                maxZoom: 18.0,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all,
                ),
                onPositionChanged: (camera, hasGesture) {
                  if (_rotationNotifier.value != camera.rotation) {
                    _rotationNotifier.value = camera.rotation;
                  }
                  final target = _currentUserLocation != null
                      ? LatLng(
                          _currentUserLocation!.latitude,
                          _currentUserLocation!.longitude,
                        )
                      : widget.initialCenter;
                  final dist = const Distance().distance(camera.center, target);
                  final offCenter = dist > 25.0;
                  if (_offCenterNotifier.value != offCenter) {
                    _offCenterNotifier.value = offCenter;
                  }
                },
              ),
              children: [
                ColorFiltered(
                  colorFilter: AppColors.isCalicoLight
                      ? const ColorFilter.mode(
                          Colors.transparent,
                          BlendMode.dst,
                        )
                      : const ColorFilter.matrix(<double>[
                          0.98,
                          0.02,
                          0.00,
                          0,
                          4,
                          0.02,
                          0.95,
                          0.00,
                          0,
                          1,
                          0.00,
                          0.02,
                          0.88,
                          0,
                          -4,
                          0.00,
                          0.00,
                          0.00,
                          1,
                          0,
                        ]),
                  child: TileLayer(
                    urlTemplate:
                        'https://{s}.tile.openstreetmap.fr/hot/{z}/{x}/{y}.png',
                    subdomains: const ['a', 'b', 'c'],
                    userAgentPackageName: 'com.ryme.pokeiring',
                    tileProvider: _tileProvider,
                    panBuffer: 1,
                    keepBuffer: 2,
                    evictErrorTileStrategy: EvictErrorTileStrategy.none,
                    errorTileCallback: (tile, error, stackTrace) {
                      if (!_hasTileError && mounted) {
                        setState(() {
                          _hasTileError = true;
                        });
                        widget.onTileError?.call();
                      }
                    },
                  ),
                ),
                MarkerLayer(
                  markers: [
                    ..._nearbySightings
                        .where(
                          (s) =>
                              AppConfig.keepMapSightingsAlive || !s.isExpired,
                        )
                        .map((sighting) {
                          return Marker(
                            point: LatLng(
                              sighting.latitude,
                              sighting.longitude,
                            ),
                            width: 68,
                            height: 88,
                            child: CatMarkerAvatar.fromSighting(
                              sighting: sighting,
                              onBoop: () {
                                AudioHapticService.instance.boopPin();
                                _scannerRepository.boopSighting(
                                  sightingId: sighting.id,
                                  userId: widget.currentUserId,
                                );
                              },
                              onTap: () {
                                AudioHapticService.instance.boopPin();
                                CatSightingDetailSheet.show(
                                  context: context,
                                  sighting: sighting,
                                  currentUserId: widget.currentUserId,
                                  onBoop: () {
                                    AudioHapticService.instance.boopPin();
                                    _scannerRepository.boopSighting(
                                      sightingId: sighting.id,
                                      userId: widget.currentUserId,
                                    );
                                  },
                                );
                              },
                            ),
                          );
                        }),
                    Marker(
                      point: activeLocation,
                      width: 44,
                      height: 44,
                      child: _UserLocationMarker(
                        heading: _currentUserLocation?.heading,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    key: widget.locationBadgeKey,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.calicoBlack.withAlpha(235),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: AppColors.primary.withAlpha(85),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withAlpha(55),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.pets_rounded,
                          size: 15,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          _currentUserLocation != null
                              ? '${_currentUserLocation!.latitude.toStringAsFixed(4)}, ${_currentUserLocation!.longitude.toStringAsFixed(4)}'
                              : 'Bankal, Lapu-Lapu City',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  KeyedSubtree(
                    key: widget.compassKey,
                    child: Material(
                      color: AppColors.calicoBlack.withAlpha(235),
                      shape: CircleBorder(
                        side: BorderSide(
                          color: AppColors.primary.withAlpha(85),
                          width: 1.2,
                        ),
                      ),
                      elevation: 4,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _resetToNorth,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: ValueListenableBuilder<double>(
                            valueListenable: _rotationNotifier,
                            builder: (context, rotation, child) {
                              return Transform.rotate(
                                angle: -rotation * (math.pi / 180),
                                child: child,
                              );
                            },
                            child: const RepaintBoundary(
                              child: CutePawCompassPointer(
                                size: 28,
                                padColor: AppColors.primary,
                                baseColor: Color(0xFFFFFAF4),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_hasTileError)
            Positioned(
              top: 70,
              left: 0,
              right: 0,
              child: SafeArea(
                child: FelineStatusBanner(
                  message:
                      'Network issue loading tiles. Serving cached feline map.',
                  icon: Icons.pets,
                  onDismiss: () {
                    setState(() {
                      _hasTileError = false;
                    });
                  },
                ),
              ),
            ),
          Positioned(
            right: 16,
            bottom: 108,
            child: KeyedSubtree(
              key: widget.recenterButtonKey,
              child: Tooltip(
                message: 'Recenter on my location',
                child: ValueListenableBuilder<bool>(
                  valueListenable: _offCenterNotifier,
                  builder: (context, isOffCenter, _) {
                    return PeekingCatRecenterButton(
                      onTap: _recenter,
                      isOffCenter: isOffCenter,
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UserLocationMarker extends StatefulWidget {
  final double? heading;

  const _UserLocationMarker({this.heading});

  @override
  State<_UserLocationMarker> createState() => _UserLocationMarkerState();
}

class _UserLocationMarkerState extends State<_UserLocationMarker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasHeading = widget.heading != null && widget.heading! >= 0;

    return Stack(
      alignment: Alignment.center,
      children: [
        AnimatedBuilder(
          animation: _pulseController,
          builder: (context, child) {
            return Container(
              width: 22 + (18 * _pulseController.value),
              height: 22 + (18 * _pulseController.value),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.primary.withAlpha(
                  ((1.0 - _pulseController.value) * 65).round(),
                ),
              ),
            );
          },
        ),
        if (hasHeading)
          Transform.rotate(
            angle: widget.heading! * (math.pi / 180),
            child: SizedBox(
              width: 44,
              height: 44,
              child: CustomPaint(painter: _HeadingBeamPainter()),
            ),
          ),
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.calicoBlack,
            border: Border.all(color: AppColors.primary, width: 2.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(65),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: const Center(
            child: Icon(Icons.pets_rounded, size: 12, color: Color(0xFFFFFAF4)),
          ),
        ),
      ],
    );
  }
}

class _HeadingBeamPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    final path = Path()
      ..moveTo(center.dx, center.dy)
      ..arcTo(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2 - (math.pi / 6),
        math.pi / 3,
        false,
      )
      ..close();

    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          AppColors.primary.withAlpha(110),
          AppColors.primary.withAlpha(0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.fill;

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
