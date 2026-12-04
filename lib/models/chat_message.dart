import 'dart:typed_data';

/// Mensagem exibida no chat (enviada pelo usuário ou respondida pela IA).
///
/// O áudio das respostas da IA fica em memória (RAM) para permitir
/// "Ouvir novamente" sem nova requisição à API.
class ChatMessage {
  final String id;
  final String texto;
  final bool isUser;
  final Uint8List? audioBytes;
  final DateTime timestamp;

  const ChatMessage({
    required this.id,
    required this.texto,
    required this.isUser,
    this.audioBytes,
    required this.timestamp,
  });
}
