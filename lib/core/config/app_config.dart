abstract final class AppConfig {
  static const carAiProvider =
      String.fromEnvironment('CAR_AI_PROVIDER', defaultValue: 'gemini');
  static const openaiApiKey = String.fromEnvironment('OPENAI_API_KEY');
  static const openaiModel =
      String.fromEnvironment('OPENAI_MODEL', defaultValue: 'gpt-6.1-terra');
  static const geminiApiKey = String.fromEnvironment('GEMINI_API_KEY');
  static const geminiModel = String.fromEnvironment('GEMINI_MODEL',
      defaultValue: 'gemini-3.5-flash-lite');
  static const cartoApiKey = String.fromEnvironment('CARTO_API_KEY');

  static bool get hasGeminiApiKey => geminiApiKey.trim().isNotEmpty;
}
