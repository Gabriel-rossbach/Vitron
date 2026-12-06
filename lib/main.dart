import 'package:flutter/material.dart';

import 'config/app_config.dart';
import 'screens/login_screen.dart';
import 'screens/token_login_screen.dart';
import 'screens/voice_chat_screen.dart';
import 'services/auth_store.dart';
import 'services/token_store.dart';
import 'services/voice_ai_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Token estático da API: --dart-define=VOICE_API_TOKEN > cache local.
  final tokenCache = await TokenStore.carregar();
  final tokenInicial =
      AppConfig.tokenConfigurado ? AppConfig.apiToken : tokenCache;

  runApp(VoiceAiApp(staticTokenInicial: tokenInicial));
}

class VoiceAiApp extends StatefulWidget {
  final String? staticTokenInicial;

  const VoiceAiApp({super.key, this.staticTokenInicial});

  @override
  State<VoiceAiApp> createState() => _VoiceAiAppState();
}

class _VoiceAiAppState extends State<VoiceAiApp> {
  late VoiceAiService _service;
  String? _staticToken;
  String? _jwt;
  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    _staticToken = widget.staticTokenInicial;
    _service = _criarServico(_staticToken ?? '');
    _carregarSessao();
  }

  VoiceAiService _criarServico(String apiToken) => VoiceAiService(
        baseUrl: AppConfig.apiUrl,
        apiToken: apiToken,
        jwtToken: _jwt,
        onSessionExpired: _onSessaoExpirada,
      );

  /// Ao abrir o app, verifica se existe JWT salvo (flutter_secure_storage).
  Future<void> _carregarSessao() async {
    _jwt = await AuthStore.carregarJwt();
    _service.setJwt(_jwt);
    if (mounted) setState(() => _carregando = false);
  }

  /// 401 em qualquer rota protegida: limpa o JWT e volta para o login.
  Future<void> _onSessaoExpirada() async {
    await AuthStore.limpar();
    if (!mounted) return;
    setState(() => _jwt = null);
  }

  Future<void> _onTokenApiSalvo(String token) async {
    await TokenStore.salvar(token);
    if (!mounted) return;
    setState(() {
      _staticToken = token;
      _service.dispose();
      _service = _criarServico(token);
    });
  }

  Future<void> _onLoginSuccess() async {
    _jwt = await AuthStore.carregarJwt();
    _service.setJwt(_jwt);
    if (mounted) setState(() {});
  }

  Future<void> _onSair() async {
    await AuthStore.limpar();
    _service.setJwt(null);
    if (!mounted) return;
    setState(() => _jwt = null);
  }

  Future<void> _onTrocarTokenApi() async {
    await TokenStore.limpar();
    await AuthStore.limpar();
    _service.setJwt(null);
    if (!mounted) return;
    setState(() {
      _staticToken = null;
      _jwt = null;
    });
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final temTokenApi = _staticToken != null && _staticToken!.isNotEmpty;

    return MaterialApp(
      title: 'Vitron',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.deepPurple,
          brightness: Brightness.dark,
        ),
      ),
      home: _carregando
          ? const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            )
          : !temTokenApi
              ? TokenLoginScreen(onTokenSalvo: _onTokenApiSalvo)
              : _jwt == null
                  ? LoginScreen(
                      service: _service,
                      onLoginSuccess: _onLoginSuccess,
                      onTrocarTokenApi: _onTrocarTokenApi,
                    )
                  : VoiceChatScreen(service: _service, onSair: _onSair),
    );
  }
}
