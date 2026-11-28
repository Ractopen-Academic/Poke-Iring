import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/services/audio_haptic_service.dart';
import '../../../achievements/data/repositories/achievements_repository_impl.dart';
import '../../domain/entities/paw_quest.dart';
import '../../domain/entities/quest_template.dart';
import '../../domain/repositories/paw_quests_repository.dart';
import '../datasources/firebase_quest_datasource.dart';

class PawQuestsRepositoryImpl implements PawQuestsRepository {
  static final PawQuestsRepositoryImpl _instance =
      PawQuestsRepositoryImpl._internal();

  static PawQuestsRepositoryImpl get instance => _instance;

  final FirebaseFirestore? _firestore;
  final FirebaseQuestDataSource _questDataSource;

  final Map<String, StreamController<List<PawQuest>>> _userControllers = {};

  factory PawQuestsRepositoryImpl({
    FirebaseFirestore? firestore,
    FirebaseQuestDataSource? questDataSource,
  }) {
    if (firestore != null || questDataSource != null) {
      return PawQuestsRepositoryImpl._internal(firestore, questDataSource);
    }
    return _instance;
  }

  PawQuestsRepositoryImpl._internal([
    this._firestore,
    FirebaseQuestDataSource? questDataSource,
  ]) : _questDataSource = questDataSource ?? FirebaseQuestDataSource.instance {
    _questDataSource.watchQuestPool().listen((_) {
      for (final uid in _userControllers.keys) {
        _emitQuests(uid);
      }
    });
  }

  bool get _isFirebaseAvailable {
    try {
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Stream<List<PawQuest>> watchQuests(String userId) {
    if (!_userControllers.containsKey(userId)) {
      _userControllers[userId] = StreamController<List<PawQuest>>.broadcast();
    }

    _emitQuests(userId);

    return _userControllers[userId]!.stream;
  }

  Future<void> _emitQuests(String userId) async {
    try {
      final quests = await _generateQuests(userId);
      final controller = _userControllers[userId];
      if (controller != null && !controller.isClosed) {
        controller.add(quests);
      }
    } catch (e) {
      debugPrint('Error generating quests: $e');
    }
  }

  Future<List<PawQuest>> _generateQuests(String userId) async {
    final now = DateTime.now();
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {}

    Set<String> cloudClaimedIds = const <String>{};
    Map<String, double> cloudProgress = const <String, double>{};
    if (_isFirebaseAvailable && userId.isNotEmpty) {
      try {
        final db = _firestore ?? FirebaseFirestore.instance;
        final userDoc = await db
            .collection('users')
            .doc(userId)
            .get()
            .timeout(const Duration(milliseconds: 1200));
        if (userDoc.exists) {
          final data = userDoc.data() ?? {};
          final rawClaimed = data['claimedQuests'] as List<dynamic>?;
          if (rawClaimed != null) {
            cloudClaimedIds = rawClaimed.map((e) => e.toString()).toSet();
          }
          final rawProg = data['questProgress'] as Map<String, dynamic>?;
          if (rawProg != null) {
            cloudProgress = rawProg.map(
              (k, v) => MapEntry(k, (v as num?)?.toDouble() ?? 0.0),
            );
          }
        }
      } catch (_) {}
    }

    // 1. Fetch active pool from datasource, excluding retired step/distance quests
    final pool = await _questDataSource.getQuestPool();
    final activeTemplates = pool
        .where(
          (t) =>
              t.isActive &&
              t.type != QuestType.steps &&
              t.type != QuestType.distance,
        )
        .toList();
    final effectivePool = activeTemplates.isNotEmpty
        ? activeTemplates
        : QuestTemplate.defaultCatalog();

    // 2. Midnight expiration for daily quests
    final midnightToday = DateTime(now.year, now.month, now.day, 23, 59, 59);
    final dateKey =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';

    // 3. Sunday midnight expiration for weekly quests (Monday-Sunday ISO boundary)
    final daysUntilSunday = DateTime.sunday - now.weekday;
    final sundayMidnight = DateTime(
      now.year,
      now.month,
      now.day + daysUntilSunday,
      23,
      59,
      59,
    );
    final weekKey = _currentWeekKey(now);

    // Seeded selection for daily quests (up to 3 distinct slots)
    final activeDaily = effectivePool
        .where((t) => t.category == QuestCategory.daily)
        .toList();
    final dailyRandom = Random(dateKey.hashCode);
    activeDaily.shuffle(dailyRandom);

    final selectedDaily = <QuestTemplate>[];
    void pickDaily(bool Function(QuestTemplate) predicate) {
      for (final tpl in activeDaily) {
        if (!selectedDaily.any((s) => s.id == tpl.id) && predicate(tpl)) {
          selectedDaily.add(tpl);
          return;
        }
      }
    }

    pickDaily(
      (t) => t.type == QuestType.scanCat || t.type == QuestType.goldenHour,
    );
    pickDaily((t) => t.type == QuestType.scanBreed);
    pickDaily((t) => t.type == QuestType.boopSightings);
    for (final tpl in activeDaily) {
      if (selectedDaily.length >= 3) break;
      if (!selectedDaily.any((s) => s.id == tpl.id)) {
        selectedDaily.add(tpl);
      }
    }

    // Seeded selection for weekly quests
    final activeWeekly = effectivePool
        .where((t) => t.category == QuestCategory.weekly)
        .toList();
    final weeklyRandom = Random(weekKey.hashCode);
    activeWeekly.shuffle(weeklyRandom);
    final selectedWeekly = activeWeekly.take(2).toList();

    final quests = <PawQuest>[];

    // Build Daily Quests
    for (final tpl in selectedDaily) {
      final instanceId = '${tpl.id}_$dateKey';
      final legacyStepsKey = tpl.type == QuestType.steps
          ? 'daily_steps_$dateKey'
          : null;
      final legacyDistKey = tpl.type == QuestType.distance
          ? 'daily_dist_$dateKey'
          : null;
      final legacyBountyKey = tpl.type == QuestType.scanBreed
          ? 'daily_bounty_$dateKey'
          : null;

      final progress =
          cloudProgress[instanceId] ??
          prefs?.getDouble('quest_progress_${userId}_$instanceId') ??
          (legacyStepsKey != null
              ? prefs?.getDouble('quest_progress_${userId}_$legacyStepsKey')
              : null) ??
          (legacyDistKey != null
              ? prefs?.getDouble('quest_progress_${userId}_$legacyDistKey')
              : null) ??
          (legacyBountyKey != null
              ? prefs?.getDouble('quest_progress_${userId}_$legacyBountyKey')
              : null) ??
          0.0;

      final isClaimed =
          cloudClaimedIds.contains(instanceId) ||
          (prefs?.getBool('quest_claimed_${userId}_$instanceId') ??
              (legacyStepsKey != null
                  ? prefs?.getBool('quest_claimed_${userId}_$legacyStepsKey')
                  : null) ??
              false);

      quests.add(
        PawQuest(
          id: instanceId,
          title: tpl.title,
          description: tpl.description,
          category: tpl.category,
          type: tpl.type,
          targetValue: tpl.targetValue,
          currentValue: progress,
          rewardPawPoints: tpl.rewardPawPoints,
          isClaimed: isClaimed,
          expiresAt: midnightToday,
          targetBreed: tpl.targetBreed,
        ),
      );
    }

    // Build Weekly Quests
    for (final tpl in selectedWeekly) {
      final instanceId = '${tpl.id}_$weekKey';
      final legacyStepsKey = tpl.type == QuestType.steps
          ? 'weekly_steps_$weekKey'
          : null;
      final legacyBoopKey = tpl.type == QuestType.boopSightings
          ? 'weekly_boop_$weekKey'
          : null;

      final progress =
          cloudProgress[instanceId] ??
          prefs?.getDouble('quest_progress_${userId}_$instanceId') ??
          (legacyStepsKey != null
              ? prefs?.getDouble('quest_progress_${userId}_$legacyStepsKey')
              : null) ??
          (legacyBoopKey != null
              ? prefs?.getDouble('quest_progress_${userId}_$legacyBoopKey')
              : null) ??
          0.0;

      final isClaimed =
          cloudClaimedIds.contains(instanceId) ||
          (prefs?.getBool('quest_claimed_${userId}_$instanceId') ??
              (legacyStepsKey != null
                  ? prefs?.getBool('quest_claimed_${userId}_$legacyStepsKey')
                  : null) ??
              false);

      quests.add(
        PawQuest(
          id: instanceId,
          title: tpl.title,
          description: tpl.description,
          category: tpl.category,
          type: tpl.type,
          targetValue: tpl.targetValue,
          currentValue: progress,
          rewardPawPoints: tpl.rewardPawPoints,
          isClaimed: isClaimed,
          expiresAt: sundayMidnight,
          targetBreed: tpl.targetBreed,
        ),
      );
    }

    return quests;
  }

  static String _currentWeekKey(DateTime now) {
    final mondayOfWeek = DateTime(
      now.year,
      now.month,
      now.day - (now.weekday - DateTime.monday),
    );
    return '${mondayOfWeek.year}_${mondayOfWeek.month.toString().padLeft(2, '0')}_${mondayOfWeek.day.toString().padLeft(2, '0')}';
  }

  @override
  Future<void> syncHealthProgress({
    required String userId,
    required int stepsToday,
    required double distanceKm,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now();
      final dateKey =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
      final weekKey = _currentWeekKey(now);

      final dailyStepsKey = 'quest_progress_${userId}_daily_steps_$dateKey';
      final prevTodaySteps = prefs.getDouble(dailyStepsKey) ?? 0.0;
      final stepDelta = (stepsToday.toDouble() - prevTodaySteps).clamp(
        0.0,
        double.infinity,
      );

      // Daily Steps
      await prefs.setDouble(dailyStepsKey, stepsToday.toDouble());
      // Daily Distance
      await prefs.setDouble(
        'quest_progress_${userId}_daily_dist_$dateKey',
        distanceKm,
      );

      // Weekly Steps (accumulated across days within the Monday-Sunday week)
      final weeklyKey = 'quest_progress_${userId}_weekly_steps_$weekKey';
      final currentWeekly = prefs.getDouble(weeklyKey) ?? 0.0;
      if (stepDelta > 0) {
        await prefs.setDouble(weeklyKey, currentWeekly + stepDelta);
      }

      // Also update matching quest instances
      final quests = await _generateQuests(userId);
      for (final q in quests) {
        if (q.category == QuestCategory.daily && q.type == QuestType.steps) {
          await prefs.setDouble(
            'quest_progress_${userId}_${q.id}',
            stepsToday.toDouble(),
          );
        } else if (q.category == QuestCategory.daily &&
            q.type == QuestType.distance) {
          await prefs.setDouble('quest_progress_${userId}_${q.id}', distanceKm);
        } else if (q.category == QuestCategory.weekly &&
            q.type == QuestType.steps &&
            stepDelta > 0) {
          final cur =
              prefs.getDouble('quest_progress_${userId}_${q.id}') ?? 0.0;
          await prefs.setDouble(
            'quest_progress_${userId}_${q.id}',
            cur + stepDelta,
          );
        }
      }

      await _emitQuests(userId);
    } catch (_) {}
  }

  @override
  Future<void> recordCatScan({
    required String userId,
    required String breed,
    String coatPattern = '',
    required DateTime timestamp,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final dateKey =
          '${timestamp.year}${timestamp.month.toString().padLeft(2, '0')}${timestamp.day.toString().padLeft(2, '0')}';
      final bountyKey = 'quest_progress_${userId}_daily_bounty_$dateKey';

      final current = prefs.getDouble(bountyKey) ?? 0.0;
      await prefs.setDouble(bountyKey, current + 1.0);

      final isGoldenHour = timestamp.hour >= 17 && timestamp.hour < 19;
      final lowerBreed = breed.toLowerCase();
      final lowerPattern = coatPattern.toLowerCase();
      final cloudProgressUpdates = <String, double>{};

      final quests = await _generateQuests(userId);
      for (final q in quests) {
        var matches = false;
        if (q.type == QuestType.scanCat) {
          matches = true;
        } else if (q.type == QuestType.scanBreed) {
          final target = q.targetBreed?.toLowerCase().trim();
          matches =
              target == null ||
              target.isEmpty ||
              lowerBreed.contains(target) ||
              lowerPattern.contains(target);
        } else if (q.type == QuestType.goldenHour) {
          matches = isGoldenHour;
        }

        if (matches) {
          final cur =
              prefs.getDouble('quest_progress_${userId}_${q.id}') ?? 0.0;
          final nextVal = cur + 1.0;
          await prefs.setDouble('quest_progress_${userId}_${q.id}', nextVal);
          cloudProgressUpdates[q.id] = nextVal;
        }
      }

      if (cloudProgressUpdates.isNotEmpty &&
          _isFirebaseAvailable &&
          userId.isNotEmpty) {
        try {
          final db = _firestore ?? FirebaseFirestore.instance;
          await db.collection('users').doc(userId).set({
            'questProgress': cloudProgressUpdates,
            'lastActive': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        } catch (e) {
          debugPrint('Firebase recordCatScan progress sync error: $e');
        }
      }

      await _emitQuests(userId);
    } catch (_) {}
  }

  @override
  Future<void> recordBoop({required String userId}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final weekKey = _currentWeekKey(DateTime.now());
      final boopKey = 'quest_progress_${userId}_weekly_boop_$weekKey';

      final current = prefs.getDouble(boopKey) ?? 0.0;
      await prefs.setDouble(boopKey, current + 1.0);

      final cloudProgressUpdates = <String, double>{};
      final quests = await _generateQuests(userId);
      for (final q in quests) {
        if (q.type == QuestType.boopSightings) {
          final cur =
              prefs.getDouble('quest_progress_${userId}_${q.id}') ?? 0.0;
          final nextVal = cur + 1.0;
          await prefs.setDouble('quest_progress_${userId}_${q.id}', nextVal);
          cloudProgressUpdates[q.id] = nextVal;
        }
      }

      if (cloudProgressUpdates.isNotEmpty &&
          _isFirebaseAvailable &&
          userId.isNotEmpty) {
        try {
          final db = _firestore ?? FirebaseFirestore.instance;
          await db.collection('users').doc(userId).set({
            'questProgress': cloudProgressUpdates,
            'lastActive': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        } catch (e) {
          debugPrint('Firebase recordBoop progress sync error: $e');
        }
      }

      await _emitQuests(userId);
    } catch (_) {}
  }

  @override
  Future<int> claimReward({
    required String userId,
    required String questId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final claimedKey = 'quest_claimed_${userId}_$questId';

    final isAlreadyClaimed = prefs.getBool(claimedKey) ?? false;
    if (isAlreadyClaimed) {
      return 0;
    }

    final quests = await _generateQuests(userId);
    final quest = quests.firstWhere(
      (q) =>
          q.id == questId ||
          (questId.startsWith('daily_steps_') &&
              q.category == QuestCategory.daily &&
              q.type == QuestType.steps) ||
          (questId.startsWith('daily_dist_') &&
              q.category == QuestCategory.daily &&
              q.type == QuestType.distance) ||
          (questId.startsWith('weekly_steps_') &&
              q.category == QuestCategory.weekly &&
              q.type == QuestType.steps),
      orElse: () => throw ArgumentError('Quest not found: $questId'),
    );

    if (!quest.isCompleted || quest.isClaimed) {
      return 0;
    }

    // 1. Authoritative backend check & atomic increment when Firebase is available
    if (_isFirebaseAvailable && userId.isNotEmpty) {
      try {
        final db = _firestore ?? FirebaseFirestore.instance;
        final userRef = db.collection('users').doc(userId);
        final userSnap = await userRef.get();
        final existingClaims =
            (userSnap.data()?['claimedQuests'] as List<dynamic>? ?? const [])
                .map((e) => e.toString())
                .toSet();
        if (existingClaims.contains(quest.id) ||
            existingClaims.contains(questId)) {
          await prefs.setBool(claimedKey, true);
          await prefs.setBool('quest_claimed_${userId}_${quest.id}', true);
          return 0;
        }
        await userRef.set({
          'totalPawPoints': FieldValue.increment(quest.rewardPawPoints),
          'claimedQuests': FieldValue.arrayUnion([quest.id, questId]),
          'lastActive': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (e) {
        debugPrint('Firebase claimReward error ($e). Claimed locally.');
      }
    }

    // 2. Mark claimed locally
    await prefs.setBool(claimedKey, true);
    await prefs.setBool('quest_claimed_${userId}_${quest.id}', true);
    unawaited(AudioHapticService.instance.claimQuest());

    unawaited(
      AchievementsRepositoryImpl.instance.recordProgressMetric(
        userId: userId,
        metricKey: 'mastery_quests_claimed',
        incrementBy: 1,
      ),
    );
    unawaited(
      AchievementsRepositoryImpl.instance.recordProgressMetric(
        userId: userId,
        metricKey: 'mastery_paw_points',
        incrementBy: quest.rewardPawPoints.toDouble(),
      ),
    );

    await _emitQuests(userId);
    return quest.rewardPawPoints;
  }
}
