import 'package:paddock/features/paddock/providers/paddock_provider.dart';
import 'package:paddock/features/paddock/domain/paddock_snapshot.dart';
import 'package:paddock/features/profile/domain/user_stats_model.dart';

class EmptyPaddockNotifier extends PaddockNotifier {
  @override
  Future<PaddockSnapshot> build() async =>
      PaddockSnapshot(cars: [], spots: [], userStats: UserStatsModel());
}
