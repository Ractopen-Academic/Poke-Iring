import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/theme/calico_theme_controller.dart';
import '../../../../core/network/network_info.dart';
import '../../../../core/network/network_info_impl.dart';
import '../../../../core/services/location_service.dart';
import '../../../../core/services/location_service_impl.dart';
import '../../../../core/services/onboarding_tutorial_service.dart';
import '../../../../core/widgets/feline_status_banner.dart';
import '../../../../core/widgets/guided_tutorial_overlay.dart';
import '../../../auth/domain/entities/auth_user.dart';
import '../../../auth/domain/repositories/auth_repository.dart';
import '../../../dex/presentation/pages/iring_dex_page.dart';
import '../../../events/presentation/widgets/event_popup_modal.dart';
import '../../../leaderboard/presentation/pages/leaderboard_page.dart';
import '../../../map/domain/repositories/map_repository.dart';
import '../../../map/presentation/pages/live_map_page.dart';
import '../../../scanner/presentation/pages/cat_scanner_page.dart';
import '../../../territory/presentation/widgets/territory_setup_dialog.dart';
import '../widgets/app_bottom_nav_bar.dart';
import '../widgets/iring_center_button.dart';
import 'dashboard_page.dart';
import 'home_feed_page.dart';

class MainNavigationShell extends StatefulWidget {
  final AuthUser user;
  final AuthRepository authRepository;
  final MapRepository? mapRepository;
  final bool? initialOnline;
  final LocationAccessStatus? initialLocationStatus;
  final NetworkInfo? networkInfo;
  final LocationService? locationService;

  const MainNavigationShell({
    super.key,
    required this.user,
    required this.authRepository,
    this.mapRepository,
    this.initialOnline,
    this.initialLocationStatus,
    this.networkInfo,
    this.locationService,
  });

  @visibleForTesting
  static void resetModalState() {
    _MainNavigationShellState._hasRunStartupModals = false;
  }

  /// Resets the navigation tab and startup modal state for a fresh user session.
  /// Guarantees that any new login or re-authenticated session lands strictly
  /// on the primary Home Feed dashboard (tab index 0).
  static void resetSession() {
    _MainNavigationShellState._activeTabIndex = 0;
    _MainNavigationShellState._hasRunStartupModals = false;
    _MainNavigationShellState._activeSessionUserId = null;
  }

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell>
    with SingleTickerProviderStateMixin {
  static int _activeTabIndex = 0;
  static bool _hasRunStartupModals = false;
  static String? _activeSessionUserId;

  late int _currentIndex;

  late final AnimationController _tabEnterController;
  late final Animation<double> _tabFade;
  late final Animation<Offset> _tabSlide;

  late final NetworkInfo _networkInfo;
  late final LocationService _locationService;
  StreamSubscription<bool>? _networkSubscription;
  StreamSubscription<bool>? _locationSubscription;

  late bool _isOnline;
  late bool _isLocationServiceEnabled;
  bool _dismissedOfflineBanner = false;
  bool _dismissedGpsBanner = false;
  bool _isTutorialShowing = false;

  final GlobalKey _centerSnapKey = GlobalKey();
  final GlobalKey _homeAvatarKey = GlobalKey();
  final GlobalKey _homeHuntKey = GlobalKey();
  final GlobalKey _homeQuestsKey = GlobalKey();
  final GlobalKey _radarLocationKey = GlobalKey();
  final GlobalKey _radarCompassKey = GlobalKey();
  final GlobalKey _radarRecenterKey = GlobalKey();
  final GlobalKey _dexTabsKey = GlobalKey();
  final GlobalKey _dexSearchKey = GlobalKey();
  final GlobalKey _ranksTerritoryKey = GlobalKey();
  final GlobalKey _ranksCategoryKey = GlobalKey();
  final GlobalKey _ranksScopeKey = GlobalKey();

  Future<void> _openAccountPage() async {
    var triggeredFreshFromSettings = false;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DashboardPage(
          user: widget.user,
          authRepository: widget.authRepository,
          onOpenMap: () {
            Navigator.pop(context);
            _selectTab(1);
          },
          onTestFirstExperience: () {
            triggeredFreshFromSettings = true;
            Navigator.pop(context);
            _selectTab(0);
          },
        ),
      ),
    );
    if (mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 240));
      if (mounted) {
        _maybeShowTutorialForTab(
          triggeredFreshFromSettings ? 0 : _currentIndex,
        );
      }
    }
  }

  List<Widget> _buildPages() {
    return [
      HomeFeedPage(
        key: const PageStorageKey<String>('home_tab'),
        user: widget.user,
        onOpenLeaderboard: () => _selectTab(3),
        onOpenAccount: _openAccountPage,
        onOpenRadar: () => _selectTab(1),
        onOpenScanner: _openQuickSnapCamera,
        profileAvatarKey: _homeAvatarKey,
        catHuntCardKey: _homeHuntKey,
        questsSectionKey: _homeQuestsKey,
      ),
      LiveMapPage(
        key: const PageStorageKey<String>('map_tab'),
        locationService: _locationService,
        isMapActive: _currentIndex == 1,
        currentUserId: widget.user.id.isNotEmpty
            ? widget.user.id
            : widget.user.email,
        onClose: () => _selectTab(0),
        locationBadgeKey: _radarLocationKey,
        compassKey: _radarCompassKey,
        recenterButtonKey: _radarRecenterKey,
      ),
      IringDexPage(
        key: const PageStorageKey<String>('dex_tab'),
        user: widget.user,
        viewTabsKey: _dexTabsKey,
        searchButtonKey: _dexSearchKey,
      ),
      LeaderboardPage(
        key: const PageStorageKey<String>('leaderboard_tab'),
        currentUserId: widget.user.id.isNotEmpty
            ? widget.user.id
            : widget.user.email,
        initialBarangay: 'Bankal',
        initialCity: 'Lapu-Lapu City',
        initialCountry: 'Philippines',
        bottomPadding: 108.0,
        isAdmin: widget.user.isAdminRole,
        promptTerritorySetup: false,
        territoryHeaderKey: _ranksTerritoryKey,
        categoryTabsKey: _ranksCategoryKey,
        scopePillsKey: _ranksScopeKey,
      ),
    ];
  }

  @override
  void initState() {
    super.initState();
    final currentUserId = widget.user.id.isNotEmpty
        ? widget.user.id
        : widget.user.email;
    if (_activeSessionUserId != currentUserId) {
      _activeSessionUserId = currentUserId;
      _activeTabIndex = 0;
      _hasRunStartupModals = false;
    }
    _currentIndex = _activeTabIndex;
    CalicoThemeController.instance.addListener(_handleCoatModeChanged);
    OnboardingTutorialService.instance.resetVersion.addListener(
      _handleTutorialReset,
    );
    _tabEnterController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      value: 1.0,
    );
    _tabFade = CurvedAnimation(
      parent: _tabEnterController,
      curve: Curves.easeOutCubic,
    );
    _tabSlide = Tween<Offset>(begin: const Offset(0, 0.025), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _tabEnterController,
            curve: Curves.easeOutCubic,
          ),
        );
    _networkInfo = widget.networkInfo ?? NetworkInfoImpl();
    _locationService = widget.locationService ?? LocationServiceImpl();
    _isOnline = widget.initialOnline ?? true;
    _isLocationServiceEnabled =
        widget.initialLocationStatus != LocationAccessStatus.serviceDisabled;

    _networkSubscription = _networkInfo.onConnectivityChanged.listen((status) {
      if (mounted) {
        setState(() {
          _isOnline = status;
          if (status) _dismissedOfflineBanner = false;
        });
      }
    });

    _locationSubscription = _locationService.onServiceStatusChanged.listen((
      enabled,
    ) {
      if (mounted) {
        setState(() {
          _isLocationServiceEnabled = enabled;
          if (enabled) _dismissedGpsBanner = false;
        });
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runStartupModalsSequentially();
    });
  }

  Future<void> _runStartupModalsSequentially() async {
    if (!mounted || _hasRunStartupModals) return;
    _hasRunStartupModals = true;
    final userId = widget.user.id.isNotEmpty
        ? widget.user.id
        : widget.user.email;

    await TerritorySetupDialog.checkAndShow(context, userId: userId);
    if (!mounted) return;

    await Future<void>.delayed(const Duration(milliseconds: 180));
    if (!mounted) return;

    await EventPopupModal.checkAndShow(
      context,
      userId: userId,
      userDisplayName: widget.user.displayName.isNotEmpty
          ? widget.user.displayName
          : widget.user.email.split('@').first,
      userPhotoUrl: widget.user.photoUrl,
    );
    if (!mounted) return;

    await Future<void>.delayed(const Duration(milliseconds: 180));
    if (!mounted) return;

    await _maybeShowTutorialForTab(_currentIndex);
  }

  void _handleTutorialReset() {
    if (!mounted) return;
    Future<void>.delayed(const Duration(milliseconds: 240), () {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        _maybeShowTutorialForTab(_currentIndex);
      }
    });
  }

  Future<void> _maybeShowTutorialForTab(int tabIndex) async {
    if (!mounted ||
        _isTutorialShowing ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final userId = widget.user.id.isNotEmpty
        ? widget.user.id
        : widget.user.email;

    late final TutorialScreen screen;
    late final String label;
    late final List<TutorialStep> steps;

    switch (tabIndex) {
      case 0:
        screen = TutorialScreen.home;
        label = 'Home';
        steps = [
          TutorialStep(
            targetKey: _centerSnapKey,
            title: 'Take a Cat Photo',
            description:
                'Tap this orange button anytime to snap or upload a cat photo.',
            icon: Icons.camera_alt_rounded,
          ),
          TutorialStep(
            targetKey: _homeHuntKey,
            title: 'Your Cat Hunt',
            description: 'See how many cats you have found, or jump to the camera and map.',
            icon: Icons.pets_rounded,
          ),
          TutorialStep(
            targetKey: _homeQuestsKey,
            title: 'Daily Quests',
            description: 'Spot cats and boop pins to finish quests and claim bonus points.',
            icon: Icons.task_alt_rounded,
          ),
          TutorialStep(
            targetKey: _homeAvatarKey,
            title: 'Profile & Settings',
            description: 'Tap your photo to see Achievements, change themes, or replay this guide.',
            icon: Icons.person_outline_rounded,
          ),
        ];
        break;
      case 1:
        screen = TutorialScreen.radar;
        label = 'Radar';
        steps = [
          TutorialStep(
            targetKey: _radarLocationKey,
            title: 'Live Cat Map',
            description: 'Cats spotted nearby show up here. Tap any cat pin to view or boop it.',
            icon: Icons.radar_rounded,
          ),
          TutorialStep(
            targetKey: _radarCompassKey,
            title: 'Compass',
            description: 'Tap the paw compass to point the map back to North.',
            icon: Icons.explore_outlined,
          ),
          TutorialStep(
            targetKey: _radarRecenterKey,
            title: 'Find My Location',
            description:
                'Tap this cat button to center the map on where you are.',
            icon: Icons.my_location_rounded,
          ),
          TutorialStep(
            targetKey: _centerSnapKey,
            title: 'Pin a Cat',
            description: 'See a real cat nearby? Tap here to take a photo and pin it on the map.',
            icon: Icons.add_a_photo_rounded,
          ),
        ];
        break;
      case 2:
        screen = TutorialScreen.dex;
        label = 'Iring-Dex';
        steps = [
          TutorialStep(
            targetKey: _dexTabsKey,
            title: 'Switch Views',
            description: 'Switch between all cat breeds, your photo album, and your sighting map.',
            icon: Icons.auto_awesome_mosaic_rounded,
          ),
          TutorialStep(
            targetKey: _dexSearchKey,
            title: 'Search Cats',
            description: 'Tap here to search by breed or coat color.',
            icon: Icons.search_rounded,
          ),
        ];
        break;
      case 3:
        screen = TutorialScreen.ranks;
        label = 'Ranks';
        steps = [
          TutorialStep(
            targetKey: _ranksTerritoryKey,
            title: 'Your Home Area',
            description: 'Your rankings match your Barangay and City. Tap here to view your area.',
            icon: Icons.location_on_rounded,
          ),
          TutorialStep(
            targetKey: _ranksCategoryKey,
            title: 'Switch Rankings',
            description:
                'Compare players by total Paw Points or most cats snapped.',
            icon: Icons.leaderboard_rounded,
          ),
          TutorialStep(
            targetKey: _ranksScopeKey,
            title: 'Change Area Size',
            description: 'Tap these chips to view Barangay, City, Region, Country, or Global ranks.',
            icon: Icons.public_rounded,
          ),
        ];
        break;
      default:
        return;
    }

    final shouldShow = await OnboardingTutorialService.instance.shouldShow(
      userId,
      screen,
    );
    if (!shouldShow ||
        !mounted ||
        _currentIndex != tabIndex ||
        _isTutorialShowing ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }

    _isTutorialShowing = true;
    try {
      await GuidedTutorialOverlay.show(
        context,
        screenLabel: label,
        steps: steps,
        onComplete: () =>
            OnboardingTutorialService.instance.markSeen(userId, screen),
        onSkip: () =>
            OnboardingTutorialService.instance.markSeen(userId, screen),
        onSkipAll: () =>
            OnboardingTutorialService.instance.markAllSkipped(userId),
      );
    } finally {
      _isTutorialShowing = false;
    }
  }

  @override
  void dispose() {
    CalicoThemeController.instance.removeListener(_handleCoatModeChanged);
    OnboardingTutorialService.instance.resetVersion.removeListener(
      _handleTutorialReset,
    );
    _tabEnterController.dispose();
    _networkSubscription?.cancel();
    _locationSubscription?.cancel();
    super.dispose();
  }

  void _handleCoatModeChanged() {
    if (mounted) setState(() {});
  }

  void _selectTab(int index) {
    final changed = _currentIndex != index;
    _activeTabIndex = index;
    setState(() {
      _currentIndex = index;
    });
    if (changed) {
      _tabEnterController.forward(from: 0.0);
      Future<void>.delayed(const Duration(milliseconds: 320), () {
        if (mounted && _currentIndex == index) {
          _maybeShowTutorialForTab(index);
        }
      });
    }
  }

  DateTime? _lastSnapLaunchTime;

  void _handleIringCenterTap() {
    final now = DateTime.now();
    if (_lastSnapLaunchTime != null &&
        now.difference(_lastSnapLaunchTime!) <
            const Duration(milliseconds: 600)) {
      return;
    }
    _lastSnapLaunchTime = now;
    _openQuickSnapCamera();
  }

  Future<void> _openQuickSnapCamera() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => CatScannerPage(
          user: widget.user,
          locationService: _locationService,
        ),
      ),
    );
    if (saved == true && mounted) {
      _selectTab(1);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: CalicoThemeController.instance,
      builder: (context, _) {
        final showOffline = !_isOnline && !_dismissedOfflineBanner;
        final showGpsDisabled =
            !_isLocationServiceEnabled && !_dismissedGpsBanner && !showOffline;
        final isRadarTab = _currentIndex == 1;

        return Scaffold(
          extendBody: true,
          backgroundColor: AppColors.dynamicBackground,
          body: Stack(
            children: [
              FadeTransition(
                opacity: _tabFade,
                child: SlideTransition(
                  position: _tabSlide,
                  child: IndexedStack(
                    index: _currentIndex,
                    children: _buildPages(),
                  ),
                ),
              ),
              if (showOffline)
                Positioned(
                  top: isRadarTab ? 56 : 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    child: FelineStatusBanner(
                      message: 'Offline mode: exploration is limited to cached territories.',
                      icon: Icons.pets,
                      actionLabel: 'Retry',
                      onAction: () async {
                        final online = await _networkInfo.isConnected;
                        if (mounted) {
                          setState(() => _isOnline = online);
                        }
                      },
                      onDismiss: () =>
                          setState(() => _dismissedOfflineBanner = true),
                    ),
                  ),
                )
              else if (showGpsDisabled)
                Positioned(
                  top: isRadarTab ? 56 : 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    child: FelineStatusBanner(
                      message: 'GPS disabled. Exploration map centered on default zone.',
                      icon: Icons.location_off,
                      actionLabel: 'Enable',
                      onAction: () => _locationService.openLocationSettings(),
                      onDismiss: () =>
                          setState(() => _dismissedGpsBanner = true),
                    ),
                  ),
                ),
            ],
          ),
          floatingActionButton: KeyedSubtree(
            key: _centerSnapKey,
            child: IringCenterButton(
              onTap: _handleIringCenterTap,
              isMapOpen: isRadarTab,
            ),
          ),
          floatingActionButtonLocation:
              FloatingActionButtonLocation.centerDocked,
          bottomNavigationBar: AppBottomNavBar(
            currentIndex: _currentIndex,
            onTabSelected: _selectTab,
          ),
        );
      },
    );
  }
}
