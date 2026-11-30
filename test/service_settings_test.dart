import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paddock/core/config/service_settings.dart';
import 'package:paddock/features/map/providers/map_provider.dart';
import 'package:paddock/features/scanner/providers/scanner_provider.dart';
import 'package:paddock/features/scanner/data/openai_car_service.dart';
import 'package:paddock/features/scanner/data/gemini_car_service.dart';
import 'package:paddock/features/profile/presentation/service_settings_screen.dart';

class MemorySettings extends SettingsStore {
  ServiceSettings value = const ServiceSettings();
  bool failWrite = false;
  @override
  Future<ServiceSettings> read() async => value;
  @override
  Future<void> write(ServiceSettings value) async {
    if (failWrite) throw StateError('write failed');
    this.value = value;
  }
}

void main() {
  test('saved settings update both services, persist and allow clearing keys',
      () async {
    final store = MemorySettings();
    final container = ProviderContainer(
        overrides: [settingsStoreProvider.overrideWithValue(store)]);
    addTearDown(container.dispose);
    await container.read(serviceSettingsProvider.future);
    expect(container.read(carAnalyzerProvider), isA<GeminiCarService>());
    await container.read(serviceSettingsProvider.notifier).save(
        const ServiceSettings(
            provider: 'openai',
            openaiKey: 'fixture-ai',
            cartoKey: 'fixture-map'));
    expect(container.read(carAnalyzerProvider), isA<OpenAiCarService>());
    expect(container.read(carAnalyzerProvider).isConfigured, isTrue);
    expect(container.read(mapApiKeyProvider), 'fixture-map');
    final reopened = ProviderContainer(
        overrides: [settingsStoreProvider.overrideWithValue(store)]);
    addTearDown(reopened.dispose);
    expect((await reopened.read(serviceSettingsProvider.future)).openaiKey,
        'fixture-ai');
    store.failWrite = true;
    await expectLater(
        container
            .read(serviceSettingsProvider.notifier)
            .save(const ServiceSettings()),
        throwsStateError);
    expect(container.read(mapApiKeyProvider), 'fixture-map');
    store.failWrite = false;
    await container
        .read(serviceSettingsProvider.notifier)
        .save(const ServiceSettings());
    expect(container.read(mapApiKeyProvider), isEmpty);
    expect(container.read(carAnalyzerProvider).isConfigured, isFalse);
  });
  testWidgets('profile settings mask keys, retain provider drafts and save',
      (tester) async {
    final store = MemorySettings();
    await tester.pumpWidget(ProviderScope(
        overrides: [settingsStoreProvider.overrideWithValue(store)],
        child: const MaterialApp(home: ServiceSettingsScreen())));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('Clé API IA')), 'gemini-fixture');
    expect(
        tester.widget<TextFormField>(find.byKey(const ValueKey('Clé API IA'))),
        isNotNull);
    expect(
        tester
            .widgetList<EditableText>(find.byType(EditableText))
            .where((e) => e.obscureText)
            .length,
        2);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OpenAI').last);
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('Clé API IA')), 'openai-fixture');
    await tester.enterText(
        find.byKey(const ValueKey('Clé API CARTO')), 'carto-fixture');
    await tester.scrollUntilVisible(find.text('Enregistrer'), 200,
        scrollable: find
            .descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable))
            .first);
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(store.value.provider, 'openai');
    expect(store.value.geminiKey, 'gemini-fixture');
    expect(store.value.openaiKey, 'openai-fixture');
    expect(store.value.cartoKey, 'carto-fixture');
    expect(tester.takeException(), isNull);
  });
}
