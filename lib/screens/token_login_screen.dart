import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../services/voice_ai_service.dart';

/// Tela de login: o usuário informa o token de API uma única vez.
/// O token é validado contra `GET /api/voice/status` (401 = inválido) e
/// depois salvo em cache via [onTokenSalvo].
class TokenLoginScreen extends StatefulWidget {
  final Future<void> Function(String token) onTokenSalvo;

  const TokenLoginScreen({super.key, required this.onTokenSalvo});

  @override
  State<TokenLoginScreen> createState() => _TokenLoginScreenState();
}

class _TokenLoginScreenState extends State<TokenLoginScreen> {
  final TextEditingController _controller = TextEditingController();
  bool _isLoading = false;
  bool _obscure = true;
  String? _erro;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    final token = _controller.text.trim();
    if (token.isEmpty) {
      setState(() => _erro = 'Informe o token de API.');
      return;
    }

    setState(() {
      _isLoading = true;
      _erro = null;
    });

    // Valida o token no backend antes de salvar (401 = token inválido).
    // Falha de rede não invalida: o app pode ser usado offline depois.
    final verificador = VoiceAiService(
      baseUrl: AppConfig.apiUrl,
      apiToken: token,
    );
    final valido = await verificador.tokenValido();
    verificador.dispose();

    if (!valido) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _erro = 'Token de autenticação inválido.';
        });
      }
      return;
    }

    await widget.onTokenSalvo(token);
    if (mounted) setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Vitron'), centerTitle: true),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  Icons.record_voice_over,
                  size: 64,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: 16),
                Text(
                  'Bem-vindo ao Vitron',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  'Informe o token de API para começar. Ele será salvo '
                  'neste dispositivo e não será pedido novamente.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 32),
                TextField(
                  controller: _controller,
                  obscureText: _obscure,
                  enableSuggestions: false,
                  autocorrect: false,
                  textInputAction: TextInputAction.done,
                  onSubmitted: _isLoading ? null : (_) => _entrar(),
                  decoration: InputDecoration(
                    labelText: 'Token de API',
                    hintText: 'VOICE_API_TOKEN',
                    prefixIcon: const Icon(Icons.key),
                    errorText: _erro,
                    border: const OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(12)),
                    ),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscure ? Icons.visibility : Icons.visibility_off,
                      ),
                      onPressed: () => setState(() => _obscure = !_obscure),
                      tooltip: _obscure ? 'Mostrar token' : 'Ocultar token',
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _isLoading ? null : _entrar,
                  icon: _isLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.login),
                  label: Text(_isLoading ? 'Verificando...' : 'Entrar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
