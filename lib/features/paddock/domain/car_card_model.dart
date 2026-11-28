import 'dart:convert';

enum CarRarity {
  common(50, 'Commun'),
  rare(150, 'Rare'),
  epic(400, 'Épique'),
  legendary(1000, 'Légendaire');

  const CarRarity(this.xpReward, this.label);

  final int xpReward;
  final String label;

  static CarRarity fromValue(String value) {
    return values.firstWhere(
      (rarity) => rarity.name == value,
      orElse: () => throw FormatException('Rareté inconnue : $value'),
    );
  }
}

String normalizeCarIdentity(String value) => value.trim().toLowerCase();

class CarCardModel {
  CarCardModel({
    required this.id,
    required String brand,
    required String model,
    required this.rarity,
    required List<String> tags,
    required this.imagePath,
    required DateTime firstSeenAt,
    required DateTime lastSeenAt,
    this.generation,
    this.estimatedHp,
    this.bodyType,
    this.color,
    this.anecdote,
    this.timesSeen = 1,
  })  : brand = brand.trim(),
        model = model.trim(),
        tags = List.unmodifiable(tags),
        firstSeenAt = firstSeenAt.toUtc(),
        lastSeenAt = lastSeenAt.toUtc() {
    if (id.trim().isEmpty || this.brand.isEmpty || this.model.isEmpty) {
      throw ArgumentError('Identifiant, marque et modèle sont obligatoires.');
    }
    if (imagePath.trim().isEmpty) {
      throw ArgumentError.value(imagePath, 'imagePath', 'Photo obligatoire.');
    }
    if (timesSeen < 1) {
      throw ArgumentError.value(timesSeen, 'timesSeen', 'Doit être positif.');
    }
    if (estimatedHp != null && estimatedHp! < 0) {
      throw ArgumentError.value(
          estimatedHp, 'estimatedHp', 'Doit être positif ou nul.');
    }
    if (this.lastSeenAt.isBefore(this.firstSeenAt)) {
      throw ArgumentError('La dernière rencontre précède la première.');
    }
  }

  final String id;
  final String brand;
  final String model;
  final String? generation;
  final int? estimatedHp;
  final String? bodyType;
  final String? color;
  final CarRarity rarity;
  final List<String> tags;
  final String? anecdote;
  final String imagePath;
  final int timesSeen;
  final DateTime firstSeenAt;
  final DateTime lastSeenAt;

  Map<String, Object?> toMap() => {
        'id': id,
        'brand': brand,
        'model': model,
        'generation': generation,
        'estimated_hp': estimatedHp,
        'body_type': bodyType,
        'color': color,
        'rarity': rarity.name,
        'tags': jsonEncode(tags),
        'anecdote': anecdote,
        'image_path': imagePath,
        'times_seen': timesSeen,
        'first_seen_at': firstSeenAt.toIso8601String(),
        'last_seen_at': lastSeenAt.toIso8601String(),
      };

  factory CarCardModel.fromMap(Map<String, Object?> map) {
    try {
      final tags = jsonDecode(map['tags'] as String);
      if (tags is! List || tags.any((tag) => tag is! String)) {
        throw const FormatException(
            'Les tags doivent être une liste de textes.');
      }
      return CarCardModel(
        id: map['id'] as String,
        brand: map['brand'] as String,
        model: map['model'] as String,
        generation: map['generation'] as String?,
        estimatedHp: map['estimated_hp'] as int?,
        bodyType: map['body_type'] as String?,
        color: map['color'] as String?,
        rarity: CarRarity.fromValue(map['rarity'] as String),
        tags: tags.cast<String>(),
        anecdote: map['anecdote'] as String?,
        imagePath: map['image_path'] as String,
        timesSeen: map['times_seen'] as int,
        firstSeenAt: DateTime.parse(map['first_seen_at'] as String),
        lastSeenAt: DateTime.parse(map['last_seen_at'] as String),
      );
    } on TypeError catch (error) {
      throw FormatException('Carte enregistrée invalide : $error');
    } on ArgumentError catch (error) {
      throw FormatException('Carte enregistrée invalide : $error');
    }
  }

  CarCardModel copyWith({
    String? imagePath,
    int? timesSeen,
    DateTime? lastSeenAt,
  }) =>
      CarCardModel(
        id: id,
        brand: brand,
        model: model,
        generation: generation,
        estimatedHp: estimatedHp,
        bodyType: bodyType,
        color: color,
        rarity: rarity,
        tags: tags,
        anecdote: anecdote,
        imagePath: imagePath ?? this.imagePath,
        timesSeen: timesSeen ?? this.timesSeen,
        firstSeenAt: firstSeenAt,
        lastSeenAt: lastSeenAt ?? this.lastSeenAt,
      );
}
