import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/service_settings.dart';

class ServiceSettingsScreen extends ConsumerWidget {
  const ServiceSettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
      appBar: AppBar(title: const Text('IA et carte')),
      body: ref.watch(serviceSettingsProvider).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('Impossible de lire les réglages sécurisés.'),
              TextButton(
                  onPressed: () => ref.invalidate(serviceSettingsProvider),
                  child: const Text('Réessayer')),
            ])),
            data: (settings) => _SettingsForm(initial: settings),
          ));
}

class _SettingsForm extends ConsumerStatefulWidget {
  const _SettingsForm({required this.initial});
  final ServiceSettings initial;
  @override
  ConsumerState<_SettingsForm> createState() => _SettingsFormState();
}

class _SettingsFormState extends ConsumerState<_SettingsForm> {
  final _form = GlobalKey<FormState>();
  late String _provider =
      widget.initial.provider == 'openai' ? 'openai' : 'gemini';
  late final _openaiModel =
      TextEditingController(text: widget.initial.openaiModel);
  late final _geminiModel =
      TextEditingController(text: widget.initial.geminiModel);
  late final _openaiKey = TextEditingController(text: widget.initial.openaiKey);
  late final _geminiKey = TextEditingController(text: widget.initial.geminiKey);
  late final _cartoKey = TextEditingController(text: widget.initial.cartoKey);
  bool _saving = false, _showKeys = false;
  String? _message;
  @override
  void dispose() {
    for (final c in [
      _openaiModel,
      _geminiModel,
      _openaiKey,
      _geminiKey,
      _cartoKey
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      await ref.read(serviceSettingsProvider.notifier).save(ServiceSettings(
          provider: _provider,
          openaiModel: _openaiModel.text.trim(),
          geminiModel: _geminiModel.text.trim(),
          openaiKey: _openaiKey.text.trim(),
          geminiKey: _geminiKey.text.trim(),
          cartoKey: _cartoKey.text.trim()));
      if (mounted) {
        setState(() => _message =
            'Réglages enregistrés. Ils seront utilisés dès le prochain scan.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _message =
            'Enregistrement impossible. Vos anciens réglages sont conservés.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(String label, TextEditingController controller,
          {bool secret = false}) =>
      Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: TextFormField(
            key: ValueKey(label),
            controller: controller,
            enabled: !_saving,
            obscureText: secret && !_showKeys,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.visiblePassword,
            decoration: InputDecoration(
                labelText: label, border: const OutlineInputBorder()),
            validator: secret
                ? null
                : (value) => (value ?? '').trim().isEmpty
                    ? 'Renseignez le nom du modèle.'
                    : null,
          ));
  @override
  Widget build(BuildContext context) => SafeArea(
          child: Center(
              child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 700),
        child: Form(
            key: _form,
            child: ListView(padding: const EdgeInsets.all(20), children: [
              const Text(
                  'Choisissez le service qui identifiera vos photos. Les clés sont conservées dans le stockage sécurisé de ce téléphone.'),
              const SizedBox(height: 20),
              DropdownButtonFormField<String>(
                value: _provider,
                isExpanded: true,
                decoration: const InputDecoration(
                    labelText: 'Fournisseur IA', border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'gemini', child: Text('Gemini')),
                  DropdownMenuItem(value: 'openai', child: Text('OpenAI'))
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() {
                          _provider = value!;
                          _message = null;
                        }),
              ),
              const SizedBox(height: 16),
              _field('Modèle IA',
                  _provider == 'openai' ? _openaiModel : _geminiModel),
              const Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: Text(
                      'Le modèle doit accepter les images et les réponses JSON structurées du fournisseur.')),
              _field(
                  'Clé API IA', _provider == 'openai' ? _openaiKey : _geminiKey,
                  secret: true),
              _field('Clé API CARTO', _cartoKey, secret: true),
              SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Afficher les clés'),
                  value: _showKeys,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _showKeys = value)),
              const Text(
                  'Une clé vide désactive le service concerné. Les analyses consomment le quota du propriétaire de la clé IA. Enregistrer ne vérifie pas la validité des clés.'),
              const SizedBox(height: 20),
              FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Enregistrement…' : 'Enregistrer')),
              if (_message != null)
                Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(_message!, semanticsLabel: _message)),
            ])),
      )));
}
