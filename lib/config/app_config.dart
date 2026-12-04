/// Configurações lidas em tempo de compilação via `--dart-define`.
///
/// Nunca hardcode o token no repositório. Execute com:
/// ```sh
/// fvm flutter run \
///   --dart-define=VOICE_API_URL=https://voz.163-176-170-134.sslip.io \
///   --dart-define=VOICE_API_TOKEN=SEU_TOKEN_AQUI
/// ```
abstract final class AppConfig {
  static const String apiUrl = String.fromEnvironment(
    'VOICE_API_URL',
    defaultValue: 'https://voz.163-176-170-134.sslip.io',
  );

  static const String apiToken = String.fromEnvironment('VOICE_API_TOKEN');

  static bool get tokenConfigurado => apiToken.isNotEmpty;
}
