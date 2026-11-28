abstract final class AppRoutes {
  static const paddock = '/paddock';
  static const map = '/map';
  static const achievements = '/achievements';
  static const profile = '/profile';
  static const scanner = '/scanner';
  static const reveal = '/scanner/reveal';

  static String carDetail(String id) =>
      '$paddock/car/${Uri.encodeComponent(id)}';
}
