import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum TutorialScreen { home, radar, scanner, dex, ranks }

class OnboardingTutorialService {
  static final OnboardingTutorialService instance =
      OnboardingTutorialService._internal();

  OnboardingTutorialService._internal();

  final ValueNotifier<int> resetVersion = ValueNotifier<int>(0);

  String _seenKey(String userId, TutorialScreen screen) =>
      'tutorial_seen_${userId}_${screen.name}';

  String _skippedAllKey(String userId) => 'tutorial_skipped_all_$userId';

  String _repeatEveryTimeKey(String userId) =>
      'tutorial_repeat_every_time_$userId';

  Future<bool> isRepeatEveryTimeEnabled(String userId) async {
    if (userId.isEmpty) return false;
    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(milliseconds: 300),
      );
      return prefs.getBool(_repeatEveryTimeKey(userId)) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> setRepeatEveryTime(String userId, bool enabled) async {
    if (userId.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(milliseconds: 300),
      );
      await prefs.setBool(_repeatEveryTimeKey(userId), enabled);
      if (enabled) {
        await prefs.remove(_skippedAllKey(userId));
        for (final screen in TutorialScreen.values) {
          await prefs.remove(_seenKey(userId, screen));
        }
        resetVersion.value++;
      }
    } catch (_) {}
  }

  Future<bool> shouldShow(String userId, TutorialScreen screen) async {
    if (userId.isEmpty) return false;
    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(milliseconds: 300),
      );
      if (prefs.getBool(_repeatEveryTimeKey(userId)) ?? false) {
        return true;
      }
      if (prefs.getBool(_skippedAllKey(userId)) ?? false) {
        return false;
      }
      return !(prefs.getBool(_seenKey(userId, screen)) ?? false);
    } catch (_) {
      return false;
    }
  }

  Future<void> markSeen(String userId, TutorialScreen screen) async {
    if (userId.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(milliseconds: 300),
      );
      await prefs.setBool(_seenKey(userId, screen), true);
    } catch (_) {}
  }

  Future<void> markAllSkipped(String userId) async {
    if (userId.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(milliseconds: 300),
      );
      await prefs.setBool(_repeatEveryTimeKey(userId), false);
      await prefs.setBool(_skippedAllKey(userId), true);
      for (final screen in TutorialScreen.values) {
        await prefs.setBool(_seenKey(userId, screen), true);
      }
    } catch (_) {}
  }

  Future<void> resetAllTutorials(String userId) async {
    if (userId.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(milliseconds: 300),
      );
      await prefs.remove(_skippedAllKey(userId));
      for (final screen in TutorialScreen.values) {
        await prefs.remove(_seenKey(userId, screen));
      }
    } catch (_) {}
    resetVersion.value++;
  }

  /// Resets all first-time tutorials and event launch popups so an existing
  /// account can test the brand-new explorer experience from Home.
  Future<void> triggerFreshExperience(String userId) async {
    if (userId.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(milliseconds: 300),
      );
      await prefs.remove(_skippedAllKey(userId));
      for (final screen in TutorialScreen.values) {
        await prefs.remove(_seenKey(userId, screen));
      }
      for (final key in prefs.getKeys().toList()) {
        if (key.startsWith('event_popup_dismissed_')) {
          await prefs.remove(key);
        }
      }
    } catch (_) {}
    resetVersion.value++;
  }
}
