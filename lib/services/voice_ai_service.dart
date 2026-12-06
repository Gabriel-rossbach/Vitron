import 'dart:convert';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class VoiceChatResult {
  final String texto;
  final Uint8List audioBytes;

  VoiceChatResult({
    required this.texto,
    required this.audioBytes,
  });
}

class LoginResult {
  final String token;
  final String userId;
  final int expiresIn;

  LoginResult({
    required this.token,
    required this.userId,
    required this.expiresIn,
  });
}

class VoiceApiException implements Exception {
  final int? statusCode;
  final String message;

  VoiceApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// Cliente da API de voz com autenticação dupla:
/// - `X-Voice-Token`: token estático do cliente (VOICE_API_TOKEN);
/// - `Authorization: Bearer <JWT>`: sessão individual obtida em POST /api/login.
///
/// Qualquer resposta 401 (exceto no próprio /api/login) limpa o JWT e chama
/// [onSessionExpired] para redirecionar o usuário à tela de login.
class VoiceAiService {
  final Dio _dio;
  final AudioPlayer _player = AudioPlayer();
  final String _apiToken;
  final void Function()? _onSessionExpired;
  String? _jwtToken;
  String? _deviceId;

  VoiceAiService({
    required String baseUrl,
    required this._apiToken,
    this._jwtToken,
    this._onSessionExpired,
  })  : _dio = Dio(
          BaseOptions(
            baseUrl: baseUrl,
            connectTimeout: const Duration(seconds: 10),
            sendTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 60),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
          ),
        ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          options.headers['X-Voice-Token'] = _apiToken;
          final jwt = _jwtToken;
          if (jwt != null && jwt.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $jwt';
          }
          handler.next(options);
        },
        onError: (e, handler) {
          final ehLogin = e.requestOptions.path == '/api/login';
          if (e.response?.statusCode == 401 && !ehLogin) {
            _jwtToken = null;
            _onSessionExpired?.call();
          }
          handler.next(e);
        },
      ),
    );
  }

  Stream<PlayerState> get playerStateStream => _player.onPlayerStateChanged;

  String? get jwtToken => _jwtToken;

  void setJwt(String? jwt) => _jwtToken = jwt;

  Future<String> getDeviceId() async {
    if (_deviceId != null) return _deviceId!;

    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString('voice_device_id');

    if (id == null || id.isEmpty) {
      id = const Uuid().v4();
      await prefs.setString('voice_device_id', id);
    }

    _deviceId = id;
    return id;
  }

  /// POST /api/login — autentica com id + senha e devolve o JWT de sessão.
  ///
  /// Erros 401 aqui significam credenciais/X-Voice-Token inválidos (não expiram
  /// sessão, pois ainda não existe sessão).
  Future<LoginResult> login(String id, String senha) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/login',
        data: {'id': id.trim(), 'senha': senha},
        options: Options(receiveTimeout: const Duration(seconds: 15)),
      );
      final data = response.data;
      if (data == null || data['token'] == null) {
        throw VoiceApiException('Resposta inválida do servidor de login.');
      }
      _jwtToken = data['token'] as String;
      return LoginResult(
        token: _jwtToken!,
        userId: (data['userId'] as String?) ?? '',
        expiresIn: (data['expiresIn'] as num?)?.toInt() ?? 0,
      );
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        throw VoiceApiException('Requisição cancelada.');
      }
      throw VoiceApiException(
        _extrairMensagemErro(e),
        statusCode: e.response?.statusCode,
      );
    }
  }

  /// POST /api/enviar — envia dados autenticados (201 Created).
  /// A identidade é extraída pelo servidor exclusivamente do JWT.
  Future<Map<String, dynamic>> enviarDados(
    String mensagem, {
    CancelToken? cancelToken,
  }) async {
    final texto = mensagem.trim();
    if (texto.isEmpty) {
      throw VoiceApiException('A mensagem não pode ser vazia.');
    }
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/enviar',
        data: {'mensagem': texto},
        cancelToken: cancelToken,
      );
      return response.data ?? <String, dynamic>{};
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        throw VoiceApiException('Requisição cancelada.');
      }
      throw VoiceApiException(
        _extrairMensagemErro(e),
        statusCode: e.response?.statusCode,
      );
    }
  }

  /// Pré-aquece a GPU T4 em segundo plano sem bloquear a UI
  Future<void> preAquecerGpu() async {
    try {
      await _dio.post(
        '/api/voice/wake',
        options: Options(receiveTimeout: const Duration(seconds: 10)),
      );
    } on DioException {
      // Ignora falhas silenciosamente: o /chat funciona mesmo sem a T4 pronta
    }
  }

  /// Consulta o estado atual da GPU (INICIANDO, PRONTO, PARADA, DESABILITADA)
  Future<String> consultarStatusGpu() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/voice/status',
        options: Options(receiveTimeout: const Duration(seconds: 8)),
      );
      return (response.data?['status'] as String?) ?? 'DESCONHECIDO';
    } on DioException {
      return 'OFFLINE';
    }
  }

  /// Valida e normaliza o prompt antes do envio (regras do backend).
  static String validarTexto(String mensagem) {
    final textoLimpo = mensagem.trim();
    if (textoLimpo.isEmpty) {
      throw VoiceApiException('Digite uma mensagem antes de enviar.');
    }
    if (textoLimpo.length > 400) {
      throw VoiceApiException('A mensagem deve ter no máximo 400 caracteres.');
    }
    return textoLimpo;
  }

  /// Envia o prompt via Dio, decodifica o MP3 em memória e inicia a reprodução
  Future<VoiceChatResult> enviarETocar(
    String mensagem, {
    CancelToken? cancelToken,
  }) async {
    final textoLimpo = validarTexto(mensagem);

    final deviceId = await getDeviceId();

    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/voice/chat',
        data: {
          'texto': textoLimpo,
          'deviceId': deviceId,
        },
        cancelToken: cancelToken,
      );

      final data = response.data;
      if (data == null || data['audioBase64'] == null || data['texto'] == null) {
        throw VoiceApiException('Resposta inválida do servidor de voz.');
      }

      final String textoResposta = data['texto'] as String;
      final Uint8List mp3Bytes = base64Decode(data['audioBase64'] as String);

      await reproduzirBytes(mp3Bytes);

      return VoiceChatResult(
        texto: textoResposta,
        audioBytes: mp3Bytes,
      );
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        throw VoiceApiException('Requisição cancelada.');
      }
      throw VoiceApiException(
        _extrairMensagemErro(e),
        statusCode: e.response?.statusCode,
      );
    }
  }

  String _extrairMensagemErro(DioException e) {
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      return 'O servidor demorou muito para responder. Tente novamente.';
    }

    if (e.type == DioExceptionType.connectionError) {
      return 'Sem conexão com o servidor de voz.';
    }

    final data = e.response?.data;
    if (data is Map && data['erro'] != null) {
      return data['erro'].toString();
    }

    return switch (e.response?.statusCode) {
      401 => 'Sessão expirada. Faça login novamente.',
      429 => 'Aguarde a resposta anterior terminar.',
      502 => 'Não foi possível gerar a resposta de voz agora.',
      _ => 'Erro de comunicação (${e.response?.statusCode ?? 'desconhecido'}).',
    };
  }

  Future<void> reproduzirBytes(Uint8List mp3Bytes) async {
    await _player.stop();
    await _player.play(BytesSource(mp3Bytes));
  }

  Future<void> pararAudio() => _player.stop();

  void dispose() {
    _player.dispose();
    _dio.close(force: true);
  }
}
