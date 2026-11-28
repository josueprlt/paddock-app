import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../paddock/presentation/widgets/car_card_widget.dart';
import '../../domain/mapped_spot.dart';

class SpotsMapCanvas extends StatefulWidget {
  const SpotsMapCanvas(
      {required this.groups,
      required this.apiKey,
      required this.tiles,
      required this.onSelect,
      super.key});
  final List<List<MappedSpot>> groups;
  final String apiKey;
  final TileProvider Function() tiles;
  final ValueChanged<List<MappedSpot>> onSelect;
  @override
  State<SpotsMapCanvas> createState() => _SpotsMapCanvasState();
}

class _SpotsMapCanvasState extends State<SpotsMapCanvas> {
  final _controller = MapController();
  late TileProvider _tiles = widget.tiles();
  bool _failed = false, _ready = false;
  int _attempt = 0;
  List<LatLng> get _points => [
        for (final group in widget.groups)
          LatLng(group.first.spot.latitude.clamp(-85.05112878, 85.05112878),
              group.first.spot.longitude)
      ];
  CameraFit get _fit => CameraFit.bounds(
      bounds: LatLngBounds.fromPoints(_points, drawInSingleWorld: true),
      padding: const EdgeInsets.all(48),
      maxZoom: 16,
      minZoom: 0);
  void _tileFailed() {
    if (_failed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_failed) {
        setState(() {
          _failed = true;
          _ready = false;
        });
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return ColoredBox(
          color: AppColors.surface,
          child: Center(
              child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(LucideIcons.map,
                        size: 36, color: AppColors.textSecondary),
                    const SizedBox(height: 16),
                    const Text('Le fond de carte n’a pas pu être chargé.',
                        textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    TextButton(
                        onPressed: () => setState(() {
                              _tiles = widget.tiles();
                              _failed = false;
                              _attempt++;
                            }),
                        child: const Text('Réessayer la carte')),
                  ]))));
    }
    return Stack(children: [
      FlutterMap(
          key: ValueKey(_attempt),
          mapController: _controller,
          options: MapOptions(
              initialCenter: _points.first,
              initialZoom: 15,
              initialCameraFit: widget.groups.length > 1 ? _fit : null,
              backgroundColor: AppColors.surface,
              minZoom: 0,
              maxZoom: 20,
              onMapReady: () {
                if (mounted) setState(() => _ready = true);
              },
              interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate)),
          children: [
            TileLayer(
                tileProvider: _tiles,
                urlTemplate:
                    'https://basemaps.cartocdn.com/rastertiles/dark_all/{z}/{x}/{y}.png?key=${Uri.encodeQueryComponent(widget.apiKey.trim())}',
                userAgentPackageName: 'com.paddock.paddock',
                maxNativeZoom: 20,
                errorTileCallback: (_, __, ___) => _tileFailed()),
            MarkerLayer(markers: [
              for (final group in widget.groups)
                Marker(
                    point: LatLng(
                        group.first.spot.latitude
                            .clamp(-85.05112878, 85.05112878),
                        group.first.spot.longitude),
                    width: 48,
                    height: 48,
                    child: _SpotMarker(
                        entries: group, onTap: () => widget.onSelect(group)))
            ]),
          ]),
      Positioned(
          right: 10,
          top: 10,
          child: IconButton.filled(
              tooltip: 'Voir tous les spots',
              onPressed: _ready
                  ? () {
                      _controller.fitCamera(_fit);
                    }
                  : null,
              style: IconButton.styleFrom(
                  backgroundColor: AppColors.surface,
                  foregroundColor: AppColors.textPrimary),
              icon: const Icon(LucideIcons.maximize, size: 20))),
    ]);
  }
}

class _SpotMarker extends StatelessWidget {
  const _SpotMarker({required this.entries, required this.onTap});
  final List<MappedSpot> entries;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final rarest = entries
        .reduce(
            (a, b) => a.car.rarity.xpReward >= b.car.rarity.xpReward ? a : b)
        .car;
    final color = rarityColor(rarest.rarity);
    final label = entries.length > 1
        ? '${entries.length} rencontres à cet endroit'
        : '${rarest.brand} ${rarest.model}, ${rarest.rarity.label}';
    return Tooltip(
        message: label,
        child: Semantics(
            button: true,
            label: label,
            child: Material(
                color: AppColors.background,
                shape: CircleBorder(side: BorderSide(color: color, width: 2)),
                child: InkWell(
                    key: ValueKey('marker-${entries.first.spot.id}'),
                    customBorder: const CircleBorder(),
                    onTap: onTap,
                    child: Center(
                        child: entries.length > 1
                            ? Padding(
                                padding: const EdgeInsets.all(7),
                                child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('${entries.length}',
                                        style: TextStyle(
                                            color: color,
                                            fontWeight: FontWeight.bold))))
                            : Icon(LucideIcons.mapPin,
                                color: color, size: 24))))));
  }
}
