import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:voice_ai/models/chat_message.dart';
import 'package:voice_ai/services/auth_store.dart';
import 'package:voice_ai/services/login_validator.dart';
import 'package:voice_ai/services/token_store.dart';
import 'package:voice_ai/services/voice_ai_service.dart';

void main() {
  group('ChatMessage', () {
    test('mensagem de usuário não precisa de áudio', () {
      final msg = ChatMessage(
        id: '1',
        texto: 'olá',
        isUser: true,
        timestamp: DateTime(2026, 12, 4),
      );
      expect(msg.isUser, isTrue);
      expect(msg.audioBytes, isNull);
    });

    test('mensagem da IA guarda o áudio em memória', () {
      final msg = ChatMessage(
        id: '2',
        texto: 'resposta',
        isUser: false,
        audioBytes: Uint8List.fromList([1, 2, 3]),
        timestamp: DateTime(2026, 12, 4),
      );
      expect(msg.audioBytes, isNotNull);
      expect(msg.audioBytes!.length, 3);
    });
  });

  group('VoiceAiService.validarTexto — regras do backend', () {
    test('rejeita texto vazio', () {
      expect(
        () => VoiceAiService.validarTexto('   '),
        throwsA(
          isA<VoiceApiException>().having(
            (e) => e.message,
            'message',
            'Digite uma mensagem antes de enviar.',
          ),
        ),
      );
    });

    test('rejeita texto com mais de 400 caracteres', () {
      expect(
        () => VoiceAiService.validarTexto('a' * 401),
        throwsA(
          isA<VoiceApiException>().having(
            (e) => e.message,
            'message',
            'A mensagem deve ter no máximo 400 caracteres.',
          ),
        ),
      );
    });

    test('aceita exatamente 400 caracteres e faz trim', () {
      expect(VoiceAiService.validarTexto('  oi  '), 'oi');
      expect(VoiceAiService.validarTexto('a' * 400).length, 400);
    });
  });

  group('TokenStore — cache do token', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('carregar retorna null quando não há token salvo', () async {
      expect(await TokenStore.carregar(), isNull);
    });

    test('salvar + carregar + limpar', () async {
      await TokenStore.salvar('token-123');
      expect(await TokenStore.carregar(), 'token-123');
      await TokenStore.limpar();
      expect(await TokenStore.carregar(), isNull);
    });

    test('token vazio é tratado como ausente', () async {
      await TokenStore.salvar('');
      expect(await TokenStore.carregar(), isNull);
    });
  });

  group('LoginValidator — regras do /api/login', () {
    test('id obrigatório', () {
      expect(LoginValidator.validarId(''), 'Informe o ID do usuário.');
      expect(LoginValidator.validarId('   '), 'Informe o ID do usuário.');
    });

    test('id não pode conter espaços', () {
      expect(
        LoginValidator.validarId(' alu no '),
        'O ID não pode conter espaços em branco.',
      );
      expect(
        LoginValidator.validarId('aluno\t01'),
        'O ID não pode conter espaços em branco.',
      );
    });

    test('id válido passa sem erro', () {
      expect(LoginValidator.validarId('aluno'), isNull);
      expect(LoginValidator.validarId('  aluno  '), isNull);
    });

    test('senha obrigatória e entre 6 e 128 caracteres', () {
      expect(LoginValidator.validarSenha(''), 'Informe a senha.');
      expect(
        LoginValidator.validarSenha('12345'),
        'A senha deve ter entre 6 e 128 caracteres.',
      );
      expect(
        LoginValidator.validarSenha('a' * 129),
        'A senha deve ter entre 6 e 128 caracteres.',
      );
      expect(LoginValidator.validarSenha('123456'), isNull);
      expect(LoginValidator.validarSenha('a' * 128), isNull);
    });
  });

  group('AuthStore — sessão JWT em secure storage', () {
    setUp(() {
      FlutterSecureStorage.setMockInitialValues({});
    });

    test('carregar retorna null sem sessão salva', () async {
      expect(await AuthStore.carregarJwt(), isNull);
      expect(await AuthStore.carregarUserId(), isNull);
    });

    test('salvar sessão + carregar + limpar', () async {
      await AuthStore.salvarSessao(jwt: 'jwt-abc', userId: 'aluno');
      expect(await AuthStore.carregarJwt(), 'jwt-abc');
      expect(await AuthStore.carregarUserId(), 'aluno');
      await AuthStore.limpar();
      expect(await AuthStore.carregarJwt(), isNull);
      expect(await AuthStore.carregarUserId(), isNull);
    });
  });
}
