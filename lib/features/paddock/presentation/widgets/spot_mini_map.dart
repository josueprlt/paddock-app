import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/spot_model.dart';

class SpotMiniMap extends StatefulWidget {
  const SpotMiniMap(
      {required this.spot,
      required this.color,
      this.apiKey = AppConfig.cartoApiKey,
      this.tileProvider,
      super.key});
  final SpotModel spot;
  final Color color;
  final String apiKey;
  final TileProvider? tileProvider;
  @override
  State<SpotMiniMap> createState() => _SpotMiniMapState();
}

class _SpotMiniMapState extends State<SpotMiniMap> {
  bool _failed = false;
  int _attempt = 0;
  void _tileFailed() {
    if (_failed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_failed) setState(() => _failed = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final configured = widget.apiKey.trim().isNotEmpty;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
              height: 220,
              child: !configured || _failed
                  ? ColoredBox(
                      color: AppColors.surface,
                      child: Center(
                          child: SingleChildScrollView(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(LucideIcons.map,
                                        color: AppColors.textSecondary),
                                    const SizedBox(height: 10),
                                    const Text('Fond de carte indisponible',
                                        textAlign: TextAlign.center),
                                    if (_failed)
                                      TextButton(
                                          onPressed: () => setState(() {
                                                _failed = false;
                                                _attempt++;
                                              }),
                                          child:
                                              const Text('Réessayer la carte')),
                                  ]))))
                  : FlutterMap(
                      key: ValueKey('${widget.spot.id}-$_attempt'),
                      options: MapOptions(
                          initialCenter: LatLng(
                              widget.spot.latitude, widget.spot.longitude),
                          initialZoom: 15,
                          backgroundColor: AppColors.surface,
                          interactionOptions: const InteractionOptions(
                              flags: InteractiveFlag.none)),
                      children: [
                          TileLayer(
                              urlTemplate:
                                  'https://basemaps.cartocdn.com/rastertiles/dark_all/{z}/{x}/{y}.png?key=${Uri.encodeQueryComponent(widget.apiKey.trim())}',
                              tileProvider: widget.tileProvider,
                              userAgentPackageName: 'com.paddock.paddock',
                              maxNativeZoom: 20,
                              errorTileCallback: (_, __, ___) => _tileFailed()),
                          MarkerLayer(markers: [
                            Marker(
                                point: LatLng(widget.spot.latitude,
                                    widget.spot.longitude),
                                width: 44,
                                height: 44,
                                child: Container(
                                    decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: AppColors.background,
                                        border: Border.all(
                                            color: widget.color, width: 2)),
                                    child: Icon(LucideIcons.mapPin,
                                        color: widget.color, size: 24)))
                          ])
                        ]))),
      if (configured)
        const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('© OpenStreetMap contributors · © CARTO',
                style:
                    TextStyle(fontSize: 10, color: AppColors.textSecondary))),
    ]);
  }
}
