import 'paw_quest.dart';

class QuestTemplate {
  final String id;
  final String title;
  final String description;
  final QuestCategory category;
  final QuestType type;
  final double targetValue;
  final int rewardPawPoints;
  final String? targetBreed;
  final bool isActive;
  final int weight;

  const QuestTemplate({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.type,
    required this.targetValue,
    required this.rewardPawPoints,
    this.targetBreed,
    this.isActive = true,
    this.weight = 10,
  });

  QuestTemplate copyWith({
    String? id,
    String? title,
    String? description,
    QuestCategory? category,
    QuestType? type,
    double? targetValue,
    int? rewardPawPoints,
    String? targetBreed,
    bool? isActive,
    int? weight,
  }) {
    return QuestTemplate(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      category: category ?? this.category,
      type: type ?? this.type,
      targetValue: targetValue ?? this.targetValue,
      rewardPawPoints: rewardPawPoints ?? this.rewardPawPoints,
      targetBreed: targetBreed ?? this.targetBreed,
      isActive: isActive ?? this.isActive,
      weight: weight ?? this.weight,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'category': category.name,
      'type': type.name,
      'targetValue': targetValue,
      'rewardPawPoints': rewardPawPoints,
      'targetBreed': targetBreed,
      'isActive': isActive,
      'weight': weight,
    };
  }

  factory QuestTemplate.fromMap(Map<String, dynamic> map) {
    return QuestTemplate(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? 'Exploration Quest',
      description: map['description'] as String? ?? '',
      category: QuestCategory.values.firstWhere(
        (c) => c.name == map['category'],
        orElse: () => QuestCategory.daily,
      ),
      type: QuestType.values.firstWhere(
        (t) => t.name == map['type'],
        orElse: () => QuestType.scanCat,
      ),
      targetValue: (map['targetValue'] as num?)?.toDouble() ?? 1.0,
      rewardPawPoints: map['rewardPawPoints'] as int? ?? 50,
      targetBreed: map['targetBreed'] as String?,
      isActive: map['isActive'] as bool? ?? true,
      weight: map['weight'] as int? ?? 10,
    );
  }

  static List<QuestTemplate> defaultCatalog() {
    return const [
      // Daily Scan & Golden Hour
      QuestTemplate(
        id: 'tpl_first_snap',
        title: 'First Spot of the Day',
        description: 'Take a photo of 1 cat today.',
        category: QuestCategory.daily,
        type: QuestType.scanCat,
        targetValue: 1,
        rewardPawPoints: 40,
        weight: 10,
      ),
      QuestTemplate(
        id: 'tpl_double_scout',
        title: 'Neighborhood Patrol',
        description: 'Spot and save 2 cats today.',
        category: QuestCategory.daily,
        type: QuestType.scanCat,
        targetValue: 2,
        rewardPawPoints: 60,
        weight: 10,
      ),
      QuestTemplate(
        id: 'tpl_triple_spotter',
        title: 'Feline Scout',
        description: 'Spot and save 3 cats today.',
        category: QuestCategory.daily,
        type: QuestType.scanCat,
        targetValue: 3,
        rewardPawPoints: 85,
        weight: 8,
      ),
      QuestTemplate(
        id: 'tpl_golden_hour_snap',
        title: 'Golden Hour Snap',
        description: 'Spot a cat between 5:00 PM and 7:00 PM.',
        category: QuestCategory.daily,
        type: QuestType.goldenHour,
        targetValue: 1,
        rewardPawPoints: 65,
        weight: 9,
      ),
      // Daily Breed / Coat Bounties
      QuestTemplate(
        id: 'tpl_puspin_discovery',
        title: 'Puspin Discovery',
        description: 'Spot and save a Puspin cat.',
        category: QuestCategory.daily,
        type: QuestType.scanBreed,
        targetValue: 1,
        rewardPawPoints: 50,
        targetBreed: 'Puspin',
        weight: 10,
      ),
      QuestTemplate(
        id: 'tpl_calico_whispers',
        title: 'Calico Whispers',
        description: 'Spot and save a Calico cat.',
        category: QuestCategory.daily,
        type: QuestType.scanBreed,
        targetValue: 1,
        rewardPawPoints: 60,
        targetBreed: 'Calico',
        weight: 8,
      ),
      QuestTemplate(
        id: 'tpl_tabby_tracker',
        title: 'Tabby Tracker',
        description: 'Spot and save a Tabby cat.',
        category: QuestCategory.daily,
        type: QuestType.scanBreed,
        targetValue: 1,
        rewardPawPoints: 50,
        targetBreed: 'Tabby',
        weight: 10,
      ),
      QuestTemplate(
        id: 'tpl_tuxedo_charm',
        title: 'Tuxedo Charm',
        description: 'Spot and save a Tuxedo cat.',
        category: QuestCategory.daily,
        type: QuestType.scanBreed,
        targetValue: 1,
        rewardPawPoints: 55,
        targetBreed: 'Tuxedo',
        weight: 8,
      ),
      // Daily Community Social
      QuestTemplate(
        id: 'tpl_friendly_neighbor',
        title: 'Friendly Neighbor',
        description: 'Boop 3 cat pins on the map.',
        category: QuestCategory.daily,
        type: QuestType.boopSightings,
        targetValue: 3,
        rewardPawPoints: 40,
        weight: 10,
      ),
      QuestTemplate(
        id: 'tpl_map_cheerleader',
        title: 'Map Cheerleader',
        description: 'Boop 5 cat pins on the map.',
        category: QuestCategory.daily,
        type: QuestType.boopSightings,
        targetValue: 5,
        rewardPawPoints: 60,
        weight: 8,
      ),
      // Weekly Milestones
      QuestTemplate(
        id: 'tpl_weekly_cat_hunter',
        title: 'Weekly Cat Hunter',
        description: 'Spot and save 5 cats this week.',
        category: QuestCategory.weekly,
        type: QuestType.scanCat,
        targetValue: 5,
        rewardPawPoints: 200,
        weight: 10,
      ),
      QuestTemplate(
        id: 'tpl_weekly_dex_builder',
        title: 'Dex Builder',
        description: 'Spot and save 10 cats this week.',
        category: QuestCategory.weekly,
        type: QuestType.scanCat,
        targetValue: 10,
        rewardPawPoints: 350,
        weight: 8,
      ),
      QuestTemplate(
        id: 'tpl_weekly_boop_marathon',
        title: 'Community Pillar',
        description: 'Boop 8 cat pins on the map this week.',
        category: QuestCategory.weekly,
        type: QuestType.boopSightings,
        targetValue: 8,
        rewardPawPoints: 180,
        weight: 10,
      ),
      QuestTemplate(
        id: 'tpl_weekly_community_star',
        title: 'Neighborhood Ally',
        description: 'Boop 15 cat pins on the map this week.',
        category: QuestCategory.weekly,
        type: QuestType.boopSightings,
        targetValue: 15,
        rewardPawPoints: 260,
        weight: 8,
      ),
      QuestTemplate(
        id: 'tpl_multi_breed_chronicler',
        title: 'Species Chronicler',
        description: 'Save 4 cat sightings to your Iring-Dex.',
        category: QuestCategory.weekly,
        type: QuestType.scanBreed,
        targetValue: 4,
        rewardPawPoints: 300,
        weight: 8,
      ),
    ];
  }
}
