import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/services/data_purge_service.dart';
import '../../../../core/utils/geohash_utils.dart';
import '../../../achievements/data/repositories/achievements_repository_impl.dart';
import '../../../quests/data/repositories/paw_quests_repository_impl.dart';
import '../../domain/entities/cat_sighting.dart';

class FirebaseSightingsDataSource {
  static final FirebaseSightingsDataSource _instance =
      FirebaseSightingsDataSource._internal();
  static FirebaseSightingsDataSource get instance => _instance;

  final FirebaseFirestore? firestore;
  final FirebaseStorage? storage;

  // Local fallback storage for web/offline/dev runs
  final List<CatSighting> _localSightings = [];
  final StreamController<List<CatSighting>> _localStreamController =
      StreamController<List<CatSighting>>.broadcast();

  static const String _prefSightingsKey = 'pokeiring_user_spawned_sightings';

  factory FirebaseSightingsDataSource({
    FirebaseFirestore? firestore,
    FirebaseStorage? storage,
  }) {
    if (firestore != null || storage != null) {
      return FirebaseSightingsDataSource._internal(
        firestore: firestore,
        storage: storage,
      );
    }
    return _instance;
  }

  FirebaseSightingsDataSource._internal({this.firestore, this.storage}) {
    if (!_isFirebaseAvailable && !DataPurgeService.areSeedsDisabled) {
      _initLocalSeedData();
    }
    _loadPersistedSightings();
  }

  void clearTestData() {
    _localSightings.removeWhere((s) => s.id.startsWith('seed-'));
    _localStreamController.add(List.unmodifiable(_localSightings));
  }

  bool get _isFirebaseAvailable {
    try {
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  void _initLocalSeedData() {
    final now = DateTime.now();
    _localSightings.addAll([
      CatSighting(
        id: 'seed-sighting-1',
        userId: 'dev-user-calico',
        authorName: 'CalicoQueen',
        photoUrl: 'https://images.unsplash.com/photo-1548247416-ec66f4900b2e?w=600&auto=format&fit=crop&q=80',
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
        quirk: 'Perched high on a wooden sari-sari store awning.',
        boopsCount: 14,
        boopedBy: const ['dev-user-ace'],
        createdAt: now.subtract(const Duration(hours: 3)),
      ),
      CatSighting(
        id: 'seed-sighting-2',
        userId: 'dev-user-ace',
        authorName: 'WhiskersAce',
        photoUrl: 'https://images.unsplash.com/photo-1514888286974-6c03e2ca1dba?w=600&auto=format&fit=crop&q=80',
        stickerUrl: '',
        latitude: 10.3128,
        longitude: 123.9705,
        geohash: 'w721x',
        barangay: 'Bankal',
        city: 'Lapu-Lapu City',
        region: 'Central Visayas',
        country: 'Philippines',
        breed: 'Domestic Shorthair (Puspin)',
        coatPattern: 'Orange Tabby',
        dominantColor: 'Ginger Tabby',
        rarityMultiplier: 1.2,
        pawPoints: 85,
        quirk: 'Loafing beside a sleeping tricycle puppy.',
        boopsCount: 9,
        boopedBy: const [],
        createdAt: now.subtract(const Duration(hours: 6)),
      ),
      CatSighting(
        id: 'seed-sighting-3',
        userId: 'dev-user-prowler',
        authorName: 'ProwlerSam',
        photoUrl: 'https://images.unsplash.com/photo-1533738363-b7f9aef128ce?w=600&auto=format&fit=crop&q=80',
        stickerUrl: '',
        latitude: 10.3170,
        longitude: 123.9750,
        geohash: 'w721x',
        barangay: 'Bankal',
        city: 'Lapu-Lapu City',
        region: 'Central Visayas',
        country: 'Philippines',
        breed: 'Tuxedo Puspin',
        coatPattern: 'Tuxedo',
        dominantColor: 'Black & White',
        rarityMultiplier: 1.3,
        pawPoints: 95,
        quirk: 'Stretching paws in the warm morning sun.',
        boopsCount: 6,
        boopedBy: const [],
        createdAt: now.subtract(const Duration(hours: 12)),
      ),
      CatSighting(
        id: 'seed-sighting-4',
        userId: 'dev-user-tabby',
        authorName: 'TabbyTracker',
        photoUrl: 'https://images.unsplash.com/photo-1573865526739-10659fec78a5?w=600&auto=format&fit=crop&q=80',
        stickerUrl: '',
        latitude: 10.3142,
        longitude: 123.9718,
        geohash: 'w721x',
        barangay: 'Bankal',
        city: 'Lapu-Lapu City',
        region: 'Central Visayas',
        country: 'Philippines',
        breed: 'Domestic Shorthair (Puspin)',
        coatPattern: 'Tabby',
        dominantColor: 'Classic Brown Tabby',
        rarityMultiplier: 1.1,
        pawPoints: 75,
        quirk:
            'Observing passersby with keen golden eyes from an acacia shade.',
        boopsCount: 11,
        boopedBy: const [],
        createdAt: now.subtract(const Duration(hours: 18)),
      ),
      CatSighting(
        id: 'seed-sighting-5',
        userId: 'dev-user-tortie',
        authorName: 'TortieScout',
        photoUrl: 'https://images.unsplash.com/photo-1561948955-570b270e7c36?w=600&auto=format&fit=crop&q=80',
        stickerUrl: '',
        latitude: 10.3160,
        longitude: 123.9762,
        geohash: 'w721x',
        barangay: 'Bankal',
        city: 'Lapu-Lapu City',
        region: 'Central Visayas',
        country: 'Philippines',
        breed: 'Puspin Tortoiseshell',
        coatPattern: 'Tortoiseshell',
        dominantColor: 'Amber & Charcoal',
        rarityMultiplier: 1.3,
        pawPoints: 115,
        quirk: 'Sneaking behind blooming bougainvillea pots.',
        boopsCount: 16,
        boopedBy: const [],
        createdAt: now.subtract(const Duration(days: 1, hours: 2)),
      ),
      CatSighting(
        id: 'seed-sighting-6',
        userId: 'dev-user-siamese',
        authorName: 'SiameseSeeker',
        photoUrl: 'https://images.unsplash.com/photo-1513245543132-31f507417b26?w=600&auto=format&fit=crop&q=80',
        stickerUrl: '',
        latitude: 10.3185,
        longitude: 123.9780,
        geohash: 'w721x',
        barangay: 'Bankal',
        city: 'Lapu-Lapu City',
        region: 'Central Visayas',
        country: 'Philippines',
        breed: 'Siamese',
        coatPattern: 'Colorpoint',
        dominantColor: 'Seal Point',
        rarityMultiplier: 1.6,
        pawPoints: 155,
        quirk: 'Perched serenely on a tiled garden patio fence.',
        boopsCount: 28,
        boopedBy: const [],
        createdAt: now.subtract(const Duration(days: 1, hours: 8)),
      ),
    ]);
  }

  Future<CatSighting> saveSighting({
    required CatSighting sighting,
    required Uint8List originalBytes,
    required Uint8List stickerBytes,
  }) async {
    if (_isFirebaseAvailable) {
      try {
        final st = storage ?? FirebaseStorage.instance;
        final db = firestore ?? FirebaseFirestore.instance;

        // 1. Upload original photo
        final photoRef = st.ref().child(
          'sightings/${sighting.userId}/${sighting.id}_full.jpg',
        );
        await photoRef.putData(
          originalBytes,
          SettableMetadata(contentType: 'image/jpeg'),
        );
        final photoUrl = await photoRef.getDownloadURL();

        // 2. Upload sticker cutout
        final stickerRef = st.ref().child(
          'sightings/${sighting.userId}/${sighting.id}_sticker.png',
        );
        await stickerRef.putData(
          stickerBytes,
          SettableMetadata(contentType: 'image/png'),
        );
        final stickerUrl = await stickerRef.getDownloadURL();

        final awardedPoints = sighting.pawPoints;

        final persistedSighting = sighting.copyWith(
          photoUrl: photoUrl,
          stickerUrl: stickerUrl,
          pawPoints: awardedPoints,
        );

        // 3. Save sighting document in Firestore
        await db.collection('sightings').doc(sighting.id).set({
          ...persistedSighting.toMap(),
          'createdAt': FieldValue.serverTimestamp(),
          'location': GeoPoint(sighting.latitude, sighting.longitude),
        });

        // 4. Atomically increment player totals in users collection
        await db.collection('users').doc(sighting.userId).set({
          'totalPawPoints': FieldValue.increment(awardedPoints),
          'totalSnaps': FieldValue.increment(1),
          'lastActive': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        unawaited(
          PawQuestsRepositoryImpl.instance.recordCatScan(
            userId: sighting.userId,
            breed: sighting.breed,
            coatPattern: sighting.coatPattern,
            timestamp: sighting.createdAt,
          ),
        );
        _notifyAchievements(persistedSighting);

        return persistedSighting;
      } catch (e) {
        debugPrint('Firebase saveSighting error ($e). Saving locally.');
      }
    }

    // Local update & live spawn broadcast
    _localSightings.removeWhere((s) => s.id == sighting.id);
    _localSightings.insert(0, sighting);
    unawaited(_persistSightings());
    unawaited(
      PawQuestsRepositoryImpl.instance.recordCatScan(
        userId: sighting.userId,
        breed: sighting.breed,
        coatPattern: sighting.coatPattern,
        timestamp: sighting.createdAt,
      ),
    );
    _notifyAchievements(sighting);
    _localStreamController.add(List.unmodifiable(_localSightings));
    return sighting;
  }

  Future<void> _loadPersistedSightings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawList = prefs.getStringList(_prefSightingsKey);
      if (rawList != null && rawList.isNotEmpty) {
        final loaded = rawList.map((str) {
          final map = jsonDecode(str) as Map<String, dynamic>;
          return CatSighting.fromMap(map);
        }).toList();

        for (final item in loaded.reversed) {
          if (!_localSightings.any((s) => s.id == item.id)) {
            _localSightings.insert(0, item);
          }
        }
        _localStreamController.add(List.unmodifiable(_localSightings));
      }
    } catch (e) {
      debugPrint('Error loading persisted sightings: $e');
    }
  }

  Future<void> _persistSightings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userSightings = _localSightings
          .where((s) => s.id.isNotEmpty && !s.id.startsWith('seed-'))
          .take(20)
          .toList();
      final rawList = userSightings.map((s) => jsonEncode(s.toMap())).toList();
      await prefs.setStringList(_prefSightingsKey, rawList);
    } catch (e) {
      debugPrint('Error persisting user sightings: $e');
    }
  }

  Stream<List<CatSighting>> watchNearbySightings({
    required double latitude,
    required double longitude,
    double radiusKm = 5.0,
  }) async* {
    List<CatSighting> filterNearby(List<CatSighting> source) {
      if (radiusKm <= 0 || (latitude == 0 && longitude == 0)) {
        return source;
      }
      return source.where((s) {
        return GeohashUtils.distanceKm(
              latitude,
              longitude,
              s.latitude,
              s.longitude,
            ) <=
            radiusKm;
      }).toList();
    }

    if (_isFirebaseAvailable) {
      try {
        final db = firestore ?? FirebaseFirestore.instance;
        yield* db
            .collection('sightings')
            .orderBy('createdAt', descending: true)
            .limit(100)
            .snapshots()
            .map((snapshot) {
              final list = snapshot.docs.map((doc) {
                final data = doc.data();
                data['id'] = doc.id;
                if (data['createdAt'] is Timestamp) {
                  data['createdAt'] = (data['createdAt'] as Timestamp)
                      .toDate()
                      .toIso8601String();
                }
                return CatSighting.fromMap(data);
              }).toList();

              return filterNearby(list);
            });
        return;
      } catch (e) {
        debugPrint(
          'Firebase watchNearbySightings error ($e). Streaming local.',
        );
      }
    }

    yield List.unmodifiable(filterNearby(_localSightings));
    yield* _localStreamController.stream.map(
      (list) => List.unmodifiable(filterNearby(list)),
    );
  }

  Stream<List<CatSighting>> watchSightingsByUser(String userId) async* {
    if (_isFirebaseAvailable) {
      try {
        final db = firestore ?? FirebaseFirestore.instance;
        yield* db
            .collection('sightings')
            .where('userId', isEqualTo: userId)
            .snapshots()
            .map((snapshot) {
              final list = snapshot.docs.map((doc) {
                final data = doc.data();
                data['id'] = doc.id;
                if (data['createdAt'] is Timestamp) {
                  data['createdAt'] = (data['createdAt'] as Timestamp)
                      .toDate()
                      .toIso8601String();
                }
                return CatSighting.fromMap(data);
              }).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

              return list;
            })
            .handleError((Object e) {
              debugPrint('Firestore watchSightingsByUser stream error: $e');
            });
        return;
      } catch (e) {
        debugPrint(
          'Firebase watchSightingsByUser error ($e). Streaming local.',
        );
      }
    }

    yield _filterLocalByUser(userId);
    yield* _localStreamController.stream.map((_) => _filterLocalByUser(userId));
  }

  List<CatSighting> _filterLocalByUser(String userId) {
    final userSightings = _localSightings
        .where((s) => s.userId == userId)
        .toList();
    return List.unmodifiable(userSightings);
  }

  Future<void> boopSighting({
    required String sightingId,
    required String userId,
  }) async {
    if (userId.isEmpty) return;
    if (_isFirebaseAvailable) {
      try {
        final db = firestore ?? FirebaseFirestore.instance;
        final docRef = db.collection('sightings').doc(sightingId);
        final doc = await docRef.get();
        if (doc.exists) {
          final data = doc.data() ?? {};
          final boopedByRaw = data['boopedBy'] as List<dynamic>? ?? const [];
          if (boopedByRaw.map((e) => e.toString()).contains(userId)) {
            return; // Already booped on server — prevent duplicate point farming
          }
          final authorId = data['userId']?.toString();
          await docRef.update({
            'boopsCount': FieldValue.increment(1),
            'boopedBy': FieldValue.arrayUnion([userId]),
          });

          // Award +5 community points to author (if not self-booping)
          if (authorId != null && authorId.isNotEmpty && authorId != userId) {
            await db.collection('users').doc(authorId).set({
              'totalPawPoints': FieldValue.increment(5),
            }, SetOptions(merge: true));
          }
          unawaited(
            PawQuestsRepositoryImpl.instance.recordBoop(userId: userId),
          );
          unawaited(
            AchievementsRepositoryImpl.instance.recordProgressMetric(
              userId: userId,
              metricKey: 'community_boops_given',
              incrementBy: 1,
            ),
          );
          return;
        }
      } catch (e) {
        debugPrint('Firebase boopSighting error ($e). Applying locally.');
      }
    }

    // Local update
    final index = _localSightings.indexWhere((s) => s.id == sightingId);
    if (index != -1) {
      final s = _localSightings[index];
      if (!s.boopedBy.contains(userId)) {
        final updatedBooped = List<String>.from(s.boopedBy)..add(userId);
        _localSightings[index] = s.copyWith(
          boopsCount: s.boopsCount + 1,
          boopedBy: updatedBooped,
        );
        unawaited(PawQuestsRepositoryImpl.instance.recordBoop(userId: userId));
        unawaited(
          AchievementsRepositoryImpl.instance.recordProgressMetric(
            userId: userId,
            metricKey: 'community_boops_given',
            incrementBy: 1,
          ),
        );
        _localStreamController.add(List.unmodifiable(_localSightings));
      }
    }
  }

  Future<int> voteSightingAudit({
    required String sightingId,
    required String userId,
    required bool isCat,
    String guessedBreed = '',
    String guessedPattern = '',
    String guessedColor = '',
  }) async {
    // 1. Fetch sighting to evaluate match
    CatSighting? sighting;
    if (_isFirebaseAvailable) {
      try {
        final db = firestore ?? FirebaseFirestore.instance;
        final docRef = db.collection('sightings').doc(sightingId);
        final doc = await docRef.get();
        if (doc.exists) {
          final data = doc.data()!;
          data['id'] = doc.id;
          sighting = CatSighting.fromMap(data);
        }
      } catch (_) {}
    }

    if (sighting == null) {
      final idx = _localSightings.indexWhere((s) => s.id == sightingId);
      if (idx != -1) sighting = _localSightings[idx];
    }

    if (sighting == null) return 0;

    // Check 3-day community lifespan
    if (sighting.isPastCommunityLifespan) {
      throw StateError('This sighting has expired (older than 3 days).');
    }

    // Check user cannot audit their own sighting
    if (sighting.userId == userId) {
      throw StateError('You cannot audit or verify your own sighting.');
    }

    // Check user has not already voted on this exact sighting
    if (sighting.verifiedByUsers.contains(userId) ||
        sighting.rejectedByUsers.contains(userId)) {
      throw StateError('You have already verified this photo.');
    }

    // Calculate score
    int earnedPoints = 0;
    if (!isCat) {
      earnedPoints = 5; // Verified fake
    } else {
      earnedPoints = 2; // Base real-cat vote

      // Check breed match
      if (guessedBreed.isNotEmpty) {
        final sBreed = sighting.breed.toLowerCase();
        final gBreed = guessedBreed.toLowerCase();
        if (sBreed == gBreed || (gBreed == 'uncategorized' && sBreed.isEmpty)) {
          earnedPoints += 8;
        }
      }

      // Check pattern match
      if (guessedPattern.isNotEmpty) {
        final sPattern = sighting.coatPattern.toLowerCase();
        final gPattern = guessedPattern.toLowerCase();
        if (sPattern.contains(gPattern) || gPattern.contains(sPattern)) {
          earnedPoints += 5;
        }
      }

      // Check color match
      if (guessedColor.isNotEmpty) {
        final sColor = sighting.dominantColor.toLowerCase();
        final gColor = guessedColor.toLowerCase();
        if (sColor.contains(gColor) || gColor.contains(sColor)) {
          earnedPoints += 3;
        }
      }

      // Bonus for all 3 correct
      if (earnedPoints >= 18) {
        earnedPoints = 20;
      }
    }

    if (_isFirebaseAvailable) {
      try {
        final db = firestore ?? FirebaseFirestore.instance;
        final docRef = db.collection('sightings').doc(sightingId);
        final authorId = sighting.userId;

        if (isCat) {
          await docRef.update({
            'humanUpvotes': FieldValue.increment(1),
            'verifiedByUsers': FieldValue.arrayUnion([userId]),
          });
          await db.collection('users').doc(userId).set({
            'totalPawPoints': FieldValue.increment(earnedPoints),
          }, SetOptions(merge: true));
          if (authorId.isNotEmpty && authorId != userId) {
            await db.collection('users').doc(authorId).set({
              'totalPawPoints': FieldValue.increment(5),
            }, SetOptions(merge: true));
          }
        } else {
          await docRef.update({
            'humanDownvotes': FieldValue.increment(1),
            'rejectedByUsers': FieldValue.arrayUnion([userId]),
          });
          await db.collection('users').doc(userId).set({
            'totalPawPoints': FieldValue.increment(earnedPoints),
          }, SetOptions(merge: true));
        }
        return earnedPoints;
      } catch (e) {
        debugPrint('Firebase voteSightingAudit error ($e). Applying locally.');
      }
    }

    // Local in-memory update
    final index = _localSightings.indexWhere((s) => s.id == sightingId);
    if (index != -1) {
      final s = _localSightings[index];
      if (isCat) {
        final up = List<String>.from(s.verifiedByUsers)..add(userId);
        _localSightings[index] = s.copyWith(
          humanUpvotes: s.humanUpvotes + 1,
          verifiedByUsers: up,
        );
      } else {
        final down = List<String>.from(s.rejectedByUsers)..add(userId);
        _localSightings[index] = s.copyWith(
          humanDownvotes: s.humanDownvotes + 1,
          rejectedByUsers: down,
        );
      }
      _localStreamController.add(List.unmodifiable(_localSightings));
    }

    return earnedPoints;
  }

  Future<void> voteSighting({
    required String sightingId,
    required String userId,
    required bool isCat,
  }) async {
    await voteSightingAudit(
      sightingId: sightingId,
      userId: userId,
      isCat: isCat,
    );
  }

  void _notifyAchievements(CatSighting sighting) {
    final achievements = AchievementsRepositoryImpl.instance;
    final userId = sighting.userId;
    unawaited(
      achievements.recordProgressMetric(
        userId: userId,
        metricKey: 'discovery_scans',
        incrementBy: 1,
      ),
    );
    if (sighting.breed.toLowerCase().contains('puspin') ||
        sighting.coatPattern.toLowerCase().contains('tabby') ||
        sighting.coatPattern.toLowerCase().contains('calico') ||
        sighting.coatPattern.toLowerCase().contains('tortie')) {
      unawaited(
        achievements.recordProgressMetric(
          userId: userId,
          metricKey: 'discovery_puspin',
          incrementBy: 1,
        ),
      );
    }
    final hour = sighting.createdAt.hour;
    if (hour >= 21 || hour < 4) {
      unawaited(
        achievements.recordProgressMetric(
          userId: userId,
          metricKey: 'env_night',
          incrementBy: 1,
        ),
      );
    } else if (hour >= 17 && hour < 19) {
      unawaited(
        achievements.recordProgressMetric(
          userId: userId,
          metricKey: 'env_golden_hour',
          incrementBy: 1,
        ),
      );
    } else if (hour >= 5 && hour < 8) {
      unawaited(
        achievements.recordProgressMetric(
          userId: userId,
          metricKey: 'env_dawn',
          incrementBy: 1,
        ),
      );
    }
    if (sighting.rarityMultiplier >= 1.2) {
      unawaited(
        achievements.recordProgressMetric(
          userId: userId,
          metricKey: 'dex_metallic',
          incrementBy: 1,
        ),
      );
    }
    unawaited(
      achievements.recordProgressMetric(
        userId: userId,
        metricKey: 'mastery_paw_points',
        incrementBy: sighting.pawPoints.toDouble(),
      ),
    );
  }
}
