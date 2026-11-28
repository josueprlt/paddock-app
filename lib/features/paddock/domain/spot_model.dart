import '../../../core/utils/distance_utils.dart';

class SpotModel {
  SpotModel({
    required this.id,
    required this.carId,
    required this.latitude,
    required this.longitude,
    required DateTime spottedAt,
  }) : spottedAt = spottedAt.toUtc() {
    if (id.trim().isEmpty || carId.trim().isEmpty) {
      throw ArgumentError(
          'Les identifiants du spot et de la carte sont requis.');
    }
    DistanceUtils.validateCoordinates(latitude, longitude);
  }

  final String id;
  final String carId;
  final double latitude;
  final double longitude;
  final DateTime spottedAt;

  Map<String, Object?> toMap() => {
        'id': id,
        'car_id': carId,
        'latitude': latitude,
        'longitude': longitude,
        'spotted_at': spottedAt.toIso8601String(),
      };

  factory SpotModel.fromMap(Map<String, Object?> map) {
    try {
      return SpotModel(
        id: map['id'] as String,
        carId: map['car_id'] as String,
        latitude: (map['latitude'] as num).toDouble(),
        longitude: (map['longitude'] as num).toDouble(),
        spottedAt: DateTime.parse(map['spotted_at'] as String),
      );
    } on TypeError catch (error) {
      throw FormatException('Spot enregistré invalide : $error');
    } on ArgumentError catch (error) {
      throw FormatException('Spot enregistré invalide : $error');
    }
  }
}
