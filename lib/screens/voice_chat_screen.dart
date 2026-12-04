import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:uuid/uuid.dart';

import '../models/chat_message.dart';
import '../services/voice_ai_service.dart';

class VoiceChatScreen extends StatefulWidget {
  final VoiceAiService service;
  final Future<void> Function()? onTrocarToken;

  const VoiceChatScreen({super.key, required this.service, this.onTrocarToken});

  @override
  State<VoiceChatScreen> createState() => _VoiceChatScreenState();
}

class _VoiceChatScreenState extends State<VoiceChatScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final SpeechToText _speech = SpeechToText();
  final List<ChatMessage> _mensagens = [];

  StreamSubscription<PlayerState>? _playerSubscription;
  Timer? _statusTimer;
  CancelToken? _cancelToken;

  bool _isLoading = false;
  bool _isPlaying = false;
  bool _speechDisponivel = false;
  bool _ouvindo = false;
  String _statusGpu = 'DESCONHECIDO';

  VoiceAiService get _service => widget.service;

  @override
  void initState() {
    super.initState();

    // Pré-aquecimento fire-and-forget: falhas são ignoradas silenciosamente.
    unawaited(_service.preAquecerGpu());

    unawaited(_atualizarStatusGpu());
    _statusTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_atualizarStatusGpu()),
    );

    _playerSubscription = _service.playerStateStream.listen((state) {
      if (!mounted) return;
      setState(() => _isPlaying = state == PlayerState.playing);
    });

    unawaited(_inicializarSpeech());
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    _playerSubscription?.cancel();
    _cancelToken?.cancel();
    _textController.dispose();
    _scrollController.dispose();
    unawaited(_speech.stop());
    super.dispose();
  }

  Future<void> _atualizarStatusGpu() async {
    final status = await _service.consultarStatusGpu();
    if (!mounted) return;
    setState(() => _statusGpu = status);
  }

  Future<void> _inicializarSpeech() async {
    try {
      final disponivel = await _speech.initialize(
        onStatus: (status) {
          if (!mounted) return;
          if (status == 'done' || status == 'notListening') {
            setState(() => _ouvindo = false);
          }
        },
        onError: (_) {
          if (!mounted) return;
          setState(() => _ouvindo = false);
        },
      );
      if (!mounted) return;
      setState(() => _speechDisponivel = disponivel);
    } catch (_) {
      // STT é opcional: se falhar, o chat por texto continua funcionando.
    }
  }

  Future<void> _alternarMicrofone() async {
    if (_isLoading) return;

    if (_ouvindo) {
      await _speech.stop();
      if (mounted) setState(() => _ouvindo = false);
      return;
    }

    final permissao = await Permission.microphone.request();
    if (!mounted) return;
    if (!permissao.isGranted) {
      _mostrarErro('Permissão de microfone negada.');
      return;
    }

    if (!_speechDisponivel) {
      await _inicializarSpeech();
      if (!_speechDisponivel) {
        _mostrarErro('Reconhecimento de voz não disponível neste aparelho.');
        return;
      }
    }

    setState(() => _ouvindo = true);
    await _speech.listen(
      listenOptions: SpeechListenOptions(
        localeId: 'pt_BR',
        listenMode: ListenMode.dictation,
        partialResults: true,
      ),
      onResult: (result) {
        if (!mounted) return;
        final texto = result.recognizedWords;
        setState(() {
          _textController.text = texto.length > 400
              ? texto.substring(0, 400)
              : texto;
          _textController.selection = TextSelection.fromPosition(
            TextPosition(offset: _textController.text.length),
          );
        });
      },
    );
  }

  Future<void> _enviarMensagem() async {
    if (_isLoading) return;

    final texto = _textController.text.trim();
    if (texto.isEmpty) {
      _mostrarErro('Digite uma mensagem antes de enviar.');
      return;
    }
    if (texto.length > 400) {
      _mostrarErro('A mensagem deve ter no máximo 400 caracteres.');
      return;
    }

    if (_ouvindo) {
      await _speech.stop();
      _ouvindo = false;
    }

    final cancelToken = CancelToken();
    setState(() {
      _cancelToken = cancelToken;
      _isLoading = true;
      _mensagens.add(
        ChatMessage(
          id: const Uuid().v4(),
          texto: texto,
          isUser: true,
          timestamp: DateTime.now(),
        ),
      );
    });
    _rolarParaFinal();

    try {
      final resultado = await _service.enviarETocar(
        texto,
        cancelToken: cancelToken,
      );
      if (!mounted) return;

      setState(() {
        _mensagens.add(
          ChatMessage(
            id: const Uuid().v4(),
            texto: resultado.texto,
            isUser: false,
            audioBytes: resultado.audioBytes,
            timestamp: DateTime.now(),
          ),
        );
        // Só limpa o campo após o sucesso: em caso de erro 400 o texto
        // permanece para edição.
        _textController.clear();
      });
      _rolarParaFinal();
    } on VoiceApiException catch (e) {
      if (!mounted) return;
      _mostrarErro(e.message);
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _cancelToken = null;
        });
      }
    }
  }

  void _cancelarEnvio() {
    _cancelToken?.cancel('Cancelado pelo usuário');
  }

  Future<void> _confirmarTrocaToken() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Trocar token?'),
        content: const Text(
          'O token salvo neste dispositivo será apagado e será necessário '
          'informá-lo novamente.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Trocar'),
          ),
        ],
      ),
    );
    if (confirmar == true && widget.onTrocarToken != null) {
      await widget.onTrocarToken!();
    }
  }

  void _mostrarErro(String mensagem) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensagem)));
  }

  void _rolarParaFinal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Vitron'),
        centerTitle: true,
        actions: [
          if (_isPlaying)
            IconButton(
              icon: const Icon(Icons.stop_circle_outlined),
              tooltip: 'Parar áudio',
              onPressed: _service.pararAudio,
            ),
          if (widget.onTrocarToken != null)
            IconButton(
              icon: const Icon(Icons.logout),
              tooltip: 'Trocar token de API',
              onPressed: _confirmarTrocaToken,
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _IndicadorStatusGpu(status: _statusGpu),
            Expanded(
              child: _mensagens.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          'Olá! Pergunte algo por texto ou pelo microfone '
                          'e eu respondo com voz.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      itemCount: _mensagens.length,
                      itemBuilder: (context, index) => _BalaoMensagem(
                        mensagem: _mensagens[index],
                        onOuvirNovamente: () {
                          final bytes = _mensagens[index].audioBytes;
                          if (bytes != null) {
                            unawaited(_service.reproduzirBytes(bytes));
                          }
                        },
                      ),
                    ),
            ),
            if (_isLoading)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text('Pensando e gerando voz...'),
                    ),
                    TextButton.icon(
                      onPressed: _cancelarEnvio,
                      icon: const Icon(Icons.close, size: 18),
                      label: const Text('Cancelar'),
                    ),
                  ],
                ),
              ),
            _buildAreaEntrada(theme),
          ],
        ),
      ),
    );
  }

  Widget _buildAreaEntrada(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: _textController,
              maxLength: 400,
              maxLines: 4,
              minLines: 1,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.send,
              onSubmitted: _isLoading ? null : (_) => _enviarMensagem(),
              decoration: InputDecoration(
                hintText: _ouvindo
                    ? 'Ouvindo... fale agora'
                    : 'Digite sua pergunta...',
                counterText: '${_textController.text.length}/400',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Row(
              children: [
                IconButton.filledTonal(
                  onPressed: _isLoading ? null : _alternarMicrofone,
                  tooltip: _ouvindo ? 'Parar de ouvir' : 'Falar',
                  icon: Icon(
                    _ouvindo ? Icons.mic : Icons.mic_none,
                    color: _ouvindo ? theme.colorScheme.error : null,
                  ),
                ),
                const SizedBox(width: 4),
                IconButton.filled(
                  onPressed: _isLoading ? null : _enviarMensagem,
                  tooltip: 'Enviar',
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IndicadorStatusGpu extends StatelessWidget {
  final String status;

  const _IndicadorStatusGpu({required this.status});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final (rotulo, cor, icone) = switch (status) {
      'PRONTO' => ('GPU Ativa', Colors.green, Icons.bolt),
      'PARADA' || 'INICIANDO' => (
          'Modo Rápido',
          Colors.orange,
          Icons.cloud_outlined,
        ),
      'DESABILITADA' => ('Modo Rápido', Colors.grey, Icons.cloud_off),
      'OFFLINE' => ('Servidor offline', Colors.red, Icons.wifi_off),
      _ => ('Conectando...', Colors.grey, Icons.sync),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 14, color: cor),
          const SizedBox(width: 6),
          Text(
            rotulo,
            style: theme.textTheme.labelSmall?.copyWith(color: cor),
          ),
        ],
      ),
    );
  }
}

class _BalaoMensagem extends StatelessWidget {
  final ChatMessage mensagem;
  final VoidCallback onOuvirNovamente;

  const _BalaoMensagem({
    required this.mensagem,
    required this.onOuvirNovamente,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isUser = mensagem.isUser;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.82,
        ),
        decoration: BoxDecoration(
          color: isUser
              ? theme.colorScheme.primaryContainer
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16).copyWith(
            bottomRight: isUser ? const Radius.circular(4) : null,
            bottomLeft: isUser ? null : const Radius.circular(4),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(mensagem.texto, style: theme.textTheme.bodyMedium),
            if (!isUser && mensagem.audioBytes != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: TextButton.icon(
                  onPressed: onOuvirNovamente,
                  icon: const Icon(Icons.volume_up, size: 18),
                  label: const Text('Ouvir novamente'),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
