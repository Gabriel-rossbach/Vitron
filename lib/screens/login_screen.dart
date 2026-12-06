import 'package:flutter/material.dart';

import '../services/auth_store.dart';
import '../services/login_validator.dart';
import '../services/voice_ai_service.dart';

/// Tela de login de sessão: POST /api/login com id + senha.
///
/// Em caso de sucesso, o JWT e o userId são salvos em [AuthStore]
/// (flutter_secure_storage) e o app navega para a tela principal.
class LoginScreen extends StatefulWidget {
  final VoiceAiService service;
  final Future<void> Function() onLoginSuccess;
  final VoidCallback? onTrocarTokenApi;

  const LoginScreen({
    super.key,
    required this.service,
    required this.onLoginSuccess,
    this.onTrocarTokenApi,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _idController = TextEditingController();
  final TextEditingController _senhaController = TextEditingController();

  bool _isLoading = false;
  bool _obscure = true;
  String? _erro;

  @override
  void dispose() {
    _idController.dispose();
    _senhaController.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    final valido = _formKey.currentState?.validate() ?? false;
    if (!valido) return;

    setState(() {
      _isLoading = true;
      _erro = null;
    });

    try {
      final resultado = await widget.service.login(
        _idController.text,
        _senhaController.text,
      );
      await AuthStore.salvarSessao(
        jwt: resultado.token,
        userId: resultado.userId,
      );
      await widget.onLoginSuccess();
    } on VoiceApiException catch (e) {
      if (mounted) setState(() => _erro = e.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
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
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.lock_outline,
                    size: 64,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Entrar no Vitron',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Informe seu ID e senha para obter a sessão de acesso.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 32),
                  TextFormField(
                    controller: _idController,
                    decoration: const InputDecoration(
                      labelText: 'ID do usuário',
                      hintText: 'ex.: aluno',
                      prefixIcon: Icon(Icons.person),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.all(Radius.circular(12)),
                      ),
                    ),
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.username],
                    validator: LoginValidator.validarId,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _senhaController,
                    obscureText: _obscure,
                    decoration: InputDecoration(
                      labelText: 'Senha',
                      prefixIcon: const Icon(Icons.lock),
                      border: const OutlineInputBorder(
                        borderRadius: BorderRadius.all(Radius.circular(12)),
                      ),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscure ? Icons.visibility : Icons.visibility_off,
                        ),
                        onPressed: () => setState(() => _obscure = !_obscure),
                        tooltip: _obscure ? 'Mostrar senha' : 'Ocultar senha',
                      ),
                    ),
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    onFieldSubmitted: _isLoading ? null : (_) => _entrar(),
                    validator: LoginValidator.validarSenha,
                  ),
                  if (_erro != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _erro!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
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
                    label: Text(_isLoading ? 'Entrando...' : 'Entrar'),
                  ),
                  if (widget.onTrocarTokenApi != null) ...[
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: widget.onTrocarTokenApi,
                      child: const Text('Usar outro token de API'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
