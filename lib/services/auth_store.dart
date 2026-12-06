import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persistência segura da sessão (JWT + userId) em flutter_secure_storage.
///
/// Diferente do token estático de API ([TokenStore]), o JWT expira (2h) e
/// deve ficar no armazenamento criptografado do dispositivo.
abstract final class AuthStore {
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  static const String chaveJwt = 'voice_jwt';
  static const String chaveUserId = 'voice_user_id';

  static Future<void> salvarSessao({
    required String jwt,
    required String userId,
  }) async {
    await _storage.write(key: chaveJwt, value: jwt);
    await _storage.write(key: chaveUserId, value: userId);
  }

  static Future<String?> carregarJwt() => _storage.read(key: chaveJwt);

  static Future<String?> carregarUserId() => _storage.read(key: chaveUserId);

  static Future<void> limpar() async {
    await _storage.delete(key: chaveJwt);
    await _storage.delete(key: chaveUserId);
  }
}
