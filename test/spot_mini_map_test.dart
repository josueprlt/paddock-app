import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paddock/features/paddock/presentation/widgets/spot_mini_map.dart';
import 'support/scanner_fakes.dart';

class LocalTiles extends TileProvider {
  final urls = <String>[];
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    urls.add(getTileUrl(coordinates, options));
    return FileImage(File('test/fixtures/tiny.jpg'));
  }
}

void main() {
  testWidgets('missing configuration makes no tile request', (tester) async {
    final tiles = LocalTiles();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SpotMiniMap(
                spot: fixtureOutcome().saved!.spot,
                color: Colors.amber,
                apiKey: '',
                tileProvider: tiles))));
    await tester.pumpAndSettle();
    expect(tiles.urls, isEmpty);
    expect(find.text('Fond de carte indisponible'), findsOneWidget);
  });
  testWidgets('configured preview centers saved spot and attributes tiles',
      (tester) async {
    final tiles = LocalTiles();
    final spot = fixtureOutcome().saved!.spot;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SpotMiniMap(
                spot: spot,
                color: Colors.amber,
                apiKey: 'test key',
                tileProvider: tiles))));
    await tester.pumpAndSettle();
    expect(tiles.urls, isNotEmpty);
    expect(tiles.urls.first, contains('rastertiles/dark_all/'));
    expect(tiles.urls.first, endsWith('?key=test+key'));
    final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
    expect(map.options.initialCenter.latitude, spot.latitude);
    expect(map.options.initialCenter.longitude, spot.longitude);
    final marker =
        tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers.single;
    expect(marker.point.latitude, spot.latitude);
    expect(find.text('© OpenStreetMap contributors · © CARTO'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
