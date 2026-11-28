import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pokeiring/core/services/onboarding_tutorial_service.dart';
import 'package:pokeiring/core/widgets/guided_tutorial_overlay.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('OnboardingTutorialService', () {
    test('tracks per-screen seen state, skip all, and reset', () async {
      final service = OnboardingTutorialService.instance;
      const userId = 'tutorial-tester-1';

      expect(await service.shouldShow(userId, TutorialScreen.home), isTrue);
      expect(await service.shouldShow(userId, TutorialScreen.radar), isTrue);

      await service.markSeen(userId, TutorialScreen.home);
      expect(await service.shouldShow(userId, TutorialScreen.home), isFalse);
      expect(await service.shouldShow(userId, TutorialScreen.radar), isTrue);

      await service.markAllSkipped(userId);
      for (final screen in TutorialScreen.values) {
        expect(await service.shouldShow(userId, screen), isFalse);
      }

      final beforeReset = service.resetVersion.value;
      await service.resetAllTutorials(userId);
      expect(service.resetVersion.value, equals(beforeReset + 1));
      for (final screen in TutorialScreen.values) {
        expect(await service.shouldShow(userId, screen), isTrue);
      }
    });

    test(
      'Always Show Guide repeats tips until disabled or skipped all',
      () async {
        final service = OnboardingTutorialService.instance;
        const userId = 'tutorial-repeat-user';

        await service.markSeen(userId, TutorialScreen.home);
        expect(await service.shouldShow(userId, TutorialScreen.home), isFalse);

        await service.setRepeatEveryTime(userId, true);
        expect(await service.isRepeatEveryTimeEnabled(userId), isTrue);
        expect(await service.shouldShow(userId, TutorialScreen.home), isTrue);

        await service.markSeen(userId, TutorialScreen.home);
        expect(await service.shouldShow(userId, TutorialScreen.home), isTrue);

        await service.markAllSkipped(userId);
        expect(await service.isRepeatEveryTimeEnabled(userId), isFalse);
        expect(await service.shouldShow(userId, TutorialScreen.home), isFalse);
      },
    );

    test(
      'triggerFreshExperience clears seen tutorials and event dismissals',
      () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('event_popup_dismissed_ev1_2026-11-29', true);

        final service = OnboardingTutorialService.instance;
        const userId = 'tutorial-fresh-user';
        await service.markAllSkipped(userId);
        expect(await service.shouldShow(userId, TutorialScreen.home), isFalse);

        await service.triggerFreshExperience(userId);
        expect(await service.shouldShow(userId, TutorialScreen.home), isTrue);
        expect(prefs.getBool('event_popup_dismissed_ev1_2026-11-29'), isNull);
      },
    );
  });

  group('GuidedTutorialOverlay Widget', () {
    testWidgets('advances through steps with Next and completes on Got It', (
      tester,
    ) async {
      final key1 = GlobalKey();
      final key2 = GlobalKey();
      var completed = false;
      var skipped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  ElevatedButton(
                    key: key1,
                    onPressed: () {},
                    child: const Text('Target One'),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    key: key2,
                    onPressed: () {},
                    child: const Text('Target Two'),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () {
                      GuidedTutorialOverlay.show(
                        context,
                        screenLabel: 'Home',
                        steps: [
                          TutorialStep(
                            targetKey: key1,
                            title: 'First Step',
                            description: 'Tap the first button here.',
                            icon: Icons.pets_rounded,
                          ),
                          TutorialStep(
                            targetKey: key2,
                            title: 'Second Step',
                            description: 'Tap the second button here.',
                            icon: Icons.camera_alt_rounded,
                          ),
                        ],
                        onComplete: () => completed = true,
                        onSkip: () => skipped = true,
                      );
                    },
                    child: const Text('Launch Guide'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Launch Guide'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('HOME GUIDE · 1/2'), findsOneWidget);
      expect(find.text('First Step'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);

      await tester.tap(find.text('Next'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('HOME GUIDE · 2/2'), findsOneWidget);
      expect(find.text('Second Step'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);

      await tester.tap(find.text('Done'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(completed, isTrue);
      expect(skipped, isFalse);
      expect(find.text('Second Step'), findsNothing);
    });

    testWidgets('supports Skip and Skip all guides actions', (tester) async {
      final key1 = GlobalKey();
      var skipped = false;
      var skippedAll = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  ElevatedButton(
                    key: key1,
                    onPressed: () {},
                    child: const Text('Target'),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      GuidedTutorialOverlay.show(
                        context,
                        screenLabel: 'Radar',
                        steps: [
                          TutorialStep(
                            targetKey: key1,
                            title: 'Radar Tip',
                            description: 'Inspect cat sightings on map.',
                            icon: Icons.radar_rounded,
                          ),
                        ],
                        onComplete: () {},
                        onSkip: () => skipped = true,
                        onSkipAll: () => skippedAll = true,
                      );
                    },
                    child: const Text('Open Radar Guide'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Radar Guide'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      await tester.tap(find.text('Skip'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(skipped, isTrue);
      expect(skippedAll, isFalse);

      await tester.tap(find.text('Open Radar Guide'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      await tester.tap(find.text('Skip all'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(skippedAll, isTrue);
    });

    testWidgets(
      'aligns spotlight accurately inside an offset phone shell and advances on tap',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final targetKey = GlobalKey();
        var completed = false;

        await tester.pumpWidget(
          Center(
            child: SizedBox(
              width: 420,
              height: 840,
              child: MaterialApp(
                home: Scaffold(
                  body: Align(
                    alignment: Alignment.topLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 24, top: 40),
                      child: ElevatedButton(
                        key: targetKey,
                        onPressed: () {},
                        child: const Text('Offset Target'),
                      ),
                    ),
                  ),
                  floatingActionButton: Builder(
                    builder: (context) => FloatingActionButton(
                      onPressed: () {
                        GuidedTutorialOverlay.show(
                          context,
                          screenLabel: 'Home',
                          steps: [
                            TutorialStep(
                              targetKey: targetKey,
                              title: 'Spot Target',
                              description: 'Spotlight should align locally.',
                              icon: Icons.pets_rounded,
                            ),
                          ],
                          onComplete: () => completed = true,
                          onSkip: () {},
                        );
                      },
                      child: const Icon(Icons.play_arrow),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byType(FloatingActionButton));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        final spotlight = GuidedTutorialOverlay.lastSpotlightRect;
        expect(spotlight, isNotNull);
        final shellTopLeft = tester.getTopLeft(find.byType(MaterialApp));
        final expectedLocal = tester
            .getRect(find.byKey(targetKey))
            .shift(-shellTopLeft);
        expect(spotlight!.left, closeTo(expectedLocal.left - 8.0, 2.0));
        expect(spotlight.right, closeTo(expectedLocal.right + 8.0, 2.0));
        expect(spotlight.top, closeTo(expectedLocal.top - 8.0, 2.0));

        // Tapping the spotlight hole inside the offset shell advances and completes
        final targetGlobalCenter = tester.getCenter(find.byKey(targetKey));
        await tester.tapAt(targetGlobalCenter);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(completed, isTrue);
      },
    );
  });
}
