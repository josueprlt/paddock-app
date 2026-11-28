import '../../paddock/domain/car_card_model.dart';

class CarAnalysisResult {
  CarAnalysisResult({
    required this.isValidSpot,
    required this.isPhotoOfScreen,
    required this.isToyOrMiniature,
    required this.rarity,
    required List<String> tags,
    this.rejectionReason,
    String? brand,
    String? model,
    this.generation,
    this.estimatedHp,
    this.bodyType,
    this.color,
    this.anecdote,
  })  : brand = brand?.trim(),
        model = model?.trim(),
        tags = List.unmodifiable(tags) {
    if (isAccepted &&
        (this.brand == null ||
            this.brand!.isEmpty ||
            this.model == null ||
            this.model!.isEmpty)) {
      throw ArgumentError(
          'Une identification valide exige une marque et un modèle.');
    }
    if (estimatedHp != null && estimatedHp! < 0) {
      throw ArgumentError.value(
          estimatedHp, 'estimatedHp', 'Doit être positif ou nul.');
    }
  }

  final bool isValidSpot;
  final bool isPhotoOfScreen;
  final bool isToyOrMiniature;
  final String? rejectionReason;
  final String? brand;
  final String? model;
  final String? generation;
  final int? estimatedHp;
  final String? bodyType;
  final String? color;
  final CarRarity rarity;
  final List<String> tags;
  final String? anecdote;

  // Treat contradictory flags as a rejection even when is_valid_spot is true.
  bool get isAccepted => isValidSpot && !isPhotoOfScreen && !isToyOrMiniature;

  factory CarAnalysisResult.fromJson(Map<String, dynamic> json) {
    const keys = {
      'is_valid_spot',
      'is_photo_of_screen',
      'is_toy_or_miniature',
      'rejection_reason',
      'brand',
      'model',
      'generation',
      'estimated_hp',
      'body_type',
      'color',
      'rarity',
      'tags',
      'anecdote',
    };
    if (!json.keys.toSet().containsAll(keys)) {
      throw const FormatException('La réponse IA est incomplète.');
    }
    try {
      final tags = json['tags'];
      if (tags is! List || tags.any((tag) => tag is! String)) {
        throw const FormatException(
            'Les tags IA doivent être une liste de textes.');
      }
      return CarAnalysisResult(
        isValidSpot: json['is_valid_spot'] as bool,
        isPhotoOfScreen: json['is_photo_of_screen'] as bool,
        isToyOrMiniature: json['is_toy_or_miniature'] as bool,
        rejectionReason: json['rejection_reason'] as String?,
        brand: json['brand'] as String?,
        model: json['model'] as String?,
        generation: json['generation'] as String?,
        estimatedHp: json['estimated_hp'] as int?,
        bodyType: json['body_type'] as String?,
        color: json['color'] as String?,
        rarity: CarRarity.fromValue(json['rarity'] as String),
        tags: tags.cast<String>(),
        anecdote: json['anecdote'] as String?,
      );
    } on TypeError catch (error) {
      throw FormatException('La réponse IA contient un type invalide : $error');
    } on ArgumentError catch (error) {
      throw FormatException(
          'La réponse IA contient une valeur invalide : $error');
    }
  }

  Map<String, dynamic> toJson() => {
        'is_valid_spot': isValidSpot,
        'is_photo_of_screen': isPhotoOfScreen,
        'is_toy_or_miniature': isToyOrMiniature,
        'rejection_reason': rejectionReason,
        'brand': brand,
        'model': model,
        'generation': generation,
        'estimated_hp': estimatedHp,
        'body_type': bodyType,
        'color': color,
        'rarity': rarity.name,
        'tags': tags,
        'anecdote': anecdote,
      };
}
