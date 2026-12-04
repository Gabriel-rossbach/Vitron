import 'package:shared_preferences/shared_preferences.dart';

/// Cache local do token de API em SharedPreferences.
///
/// Permite rodar o app sem `--dart-define=VOICE_API_TOKEN`: o usuário informa
/// o token uma vez na tela de login e ele fica salvo neste dispositivo.
abstract final class TokenStore {
  static const String chave = 'voice_api_token';

  static Future<String?> carregar() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(chave);
    return (token == null || token.isEmpty) ? null : token;
  }

  static Future<void> salvar(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(chave, token);
  }

  static Future<void> limpar() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(chave);
  }
}
