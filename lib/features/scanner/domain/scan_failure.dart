enum ScanFailureKind {
  configuration,
  network,
  quota,
  analysis,
  camera,
  permission,
  permissionForever,
  locationDisabled,
  locationAccuracy,
  storage
}

class ScanFailure implements Exception {
  const ScanFailure(this.kind, this.message);
  final ScanFailureKind kind;
  final String message;
  @override
  String toString() => message;
}

class ScanCancelled implements Exception {}

class ScanCancellation {
  bool _cancelled = false;
  void cancel() => _cancelled = true;
  void check() {
    if (_cancelled) throw ScanCancelled();
  }
}

enum ScanStage {
  capturing('Capture de la rencontre…'),
  locating('Recherche de votre position…'),
  compressing('Préparation de la photo…'),
  analyzing('Identification du véhicule…'),
  saving('Ajout à votre Paddock…');

  const ScanStage(this.label);
  final String label;
}
