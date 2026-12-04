import 'package:flutter/material.dart';

import 'config/app_config.dart';
import 'screens/token_login_screen.dart';
import 'screens/voice_chat_screen.dart';
import 'services/token_store.dart';
import 'services/voice_ai_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Prioridade: --dart-define=VOICE_API_TOKEN > token salvo em cache local.
  final tokenCache = await TokenStore.carregar();
  final tokenInicial =
      AppConfig.tokenConfigurado ? AppConfig.apiToken : tokenCache;

  runApp(VoiceAiApp(tokenInicial: tokenInicial));
}

class VoiceAiApp extends StatefulWidget {
  final String? tokenInicial;

  const VoiceAiApp({super.key, this.tokenInicial});

  @override
  State<VoiceAiApp> createState() => _VoiceAiAppState();
}

class _VoiceAiAppState extends State<VoiceAiApp> {
  VoiceAiService? _service;

  @override
  void initState() {
    super.initState();
    final token = widget.tokenInicial;
    if (token != null && token.isNotEmpty) {
      _service = _criarServico(token);
    }
  }

  VoiceAiService _criarServico(String token) =>
      VoiceAiService(baseUrl: AppConfig.apiUrl, apiToken: token);

  Future<void> _onTokenSalvo(String token) async {
    await TokenStore.salvar(token);
    if (!mounted) return;
    setState(() => _service = _criarServico(token));
  }

  Future<void> _onTrocarToken() async {
    _service?.dispose();
    await TokenStore.limpar();
    if (!mounted) return;
    setState(() => _service = null);
  }

  @override
  void dispose() {
    _service?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final service = _service;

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
      home: service == null
          ? TokenLoginScreen(onTokenSalvo: _onTokenSalvo)
          : VoiceChatScreen(service: service, onTrocarToken: _onTrocarToken),
    );
  }
}
