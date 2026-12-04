# Vitron

Aplicativo Flutter (**Vitron**) de conversação por voz e texto com IA (pt-BR).
O backend processa a pergunta com LLM e sintetiza a resposta via Piper TTS,
retornando texto + MP3 em Base64 para reprodução imediata no aparelho.

## Executar (FVM)

Basta rodar — na primeira abertura o app mostra a **tela de login do token**,
que é validado contra a API e salvo em cache local (SharedPreferences):

```sh
fvm flutter run
```

O token também pode ser injetado em build via `--dart-define` (tem prioridade
sobre o cache e pula a tela de login — nunca commitar o token no Git):

```sh
fvm flutter run \
  --dart-define=VOICE_API_URL=https://voz.163-176-170-134.sslip.io \
  --dart-define=VOICE_API_TOKEN=SEU_TOKEN_AQUI
```

Para trocar o token salvo, use o ícone de logout na AppBar do chat.

## Estrutura

```
lib/
├── main.dart                          # App root, injeta o serviço
├── config/app_config.dart             # VOICE_API_URL / VOICE_API_TOKEN via String.fromEnvironment
├── models/chat_message.dart           # id, texto, isUser, audioBytes, timestamp
├── services/voice_ai_service.dart     # Dio, deviceId (UUID v4 persistido), base64Decode, AudioPlayer
└── screens/voice_chat_screen.dart     # Chat, controles de áudio e entrada por voz/texto
```

## API (Authorization: Bearer \<VOICE_API_TOKEN\>)

| Endpoint | Uso |
|---|---|
| `GET /api/health` | Health check (público) |
| `POST /api/voice/wake` | Pré-aquece GPU T4 (fire-and-forget no initState) |
| `GET /api/voice/status` | Indicador de status (Modo Rápido / GPU Ativa) |
| `POST /api/voice/chat` | Envia `{texto, deviceId}`, recebe `{texto, audioBase64, mimeType}` |

## Regras de UX/concorrência implementadas

- Durante `isLoading`: botão enviar, microfone e `onSubmitted` desabilitados;
  botão **Cancelar** usa `CancelToken` do Dio.
- Erros mapeados: 400 (mantém texto no campo), 401, 429 ("Aguarde a resposta
  anterior terminar."), 502, timeouts e falta de conexão.
- Cada balão da IA tem **Ouvir novamente** (reproduz `Uint8List` da RAM) e a
  AppBar tem botão global para parar o áudio.
- Campo de texto com `maxLength: 400` e contador visível.

## Testes/análise

```sh
fvm flutter analyze
fvm flutter test
```
