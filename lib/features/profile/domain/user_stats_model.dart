class UserStatsModel {
  UserStatsModel({this.totalXp = 0}) {
    if (totalXp < 0) {
      throw ArgumentError.value(
          totalXp, 'totalXp', 'Doit être positif ou nul.');
    }
  }

  final int totalXp;

  int get level => totalXp ~/ 500 + 1;
  int get xpIntoLevel => totalXp % 500;
  int get xpForNextLevel => 500;
  double get levelProgress => xpIntoLevel / xpForNextLevel;

  Map<String, Object?> toMap() => {'total_xp': totalXp};

  factory UserStatsModel.fromMap(Map<String, Object?> map) {
    final value = map['total_xp'];
    if (value is! int || value < 0) {
      throw const FormatException(
          'Le total XP doit être un entier positif ou nul.');
    }
    return UserStatsModel(totalXp: value);
  }
}
