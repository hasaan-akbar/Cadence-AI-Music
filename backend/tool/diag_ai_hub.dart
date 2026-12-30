import 'dart:io';

import 'package:cadence_ai_backend/backend.dart';

Future<void> main() async {
  final env = EnvironmentConfig.load(
    envFilePath:
        r'd:\My Items\mydocx\6th semester\All Labs\AI_Music\app\cadence_ai\backend\.env',
  );
  final config = AppConfig.fromEnvironment(env);
  stdout.writeln(
    'AI Config: provider=${config.ai.resolvedProvider}, model=${config.ai.resolvedModel}, '
    'baseUrl=${config.ai.apiBaseUrl}, externalConfigured=${config.ai.isExternalConfigured}',
  );

  final gateway = ConfiguredAssistantAiGateway(
    config: config.ai,
    fallbackToCatalogOnOutage: false,
  );

  final history = <AssistantMessageRecord>[];
  final prompts = <String>[
    'Hello!',
    'Recommend some Bollywood songs for a late night drive',
    'Create a 30 minute workout playlist for me',
    'Suggest songs similar to Tum Hi Ho',
  ];

  try {
    for (var i = 0; i < prompts.length; i++) {
      final prompt = prompts[i];
      stdout.writeln('\n--- Turn ${i + 1}: "$prompt" (history=${history.length}) ---');
      try {
        final res = await gateway.generateReply(
          AssistantGatewayRequest(
            userId: 'diag_user',
            requestId: 'diag_req_$i',
            prompt: prompt,
            recentMessages: List<AssistantMessageRecord>.unmodifiable(history),
            catalogCandidates: const <AssistantTrackRecord>[
              AssistantTrackRecord(
                trackId: '1087506',
                title: 'Bollywood - Chillout Mix',
                artistId: '386200',
                artistName: 'Hasenchat',
                audioUrl: 'https://prod-1.storage.jamendo.com/?trackid=1087506',
                durationSeconds: 210,
                genres: <String>['bollywood', 'chillout'],
              ),
              AssistantTrackRecord(
                trackId: 'ANM13',
                title: 'Bombay Tu Hi Re x ATTLAS',
                artistId: 'eA8qD',
                artistName: 'PARTYPREET',
                audioUrl: '/api/v1/music/online/audius/tracks/ANM13/stream',
                durationSeconds: 150,
                genres: <String>['bollywood', 'electronic'],
              ),
            ],
          ),
        );
        stdout.writeln(
          'OK: provider=${res.provider}, model=${res.modelVersion}, intent=${res.intent}, '
          'replyLen=${res.replyText.length}, proposal=${res.proposal?.title}',
        );
        history.add(
          AssistantMessageRecord(
            messageId: 'u_$i',
            userId: 'diag_user',
            role: AssistantMessageRole.user,
            content: prompt,
            createdAt: DateTime.now().toUtc(),
          ),
        );
        history.add(
          AssistantMessageRecord(
            messageId: 'a_$i',
            userId: 'diag_user',
            role: AssistantMessageRole.assistant,
            content: res.replyText,
            createdAt: DateTime.now().toUtc(),
          ),
        );
      } catch (e, st) {
        stdout.writeln('FAILED: ${e.runtimeType}: $e');
        stdout.writeln('Stack (first 8 lines):\n${st.toString().split('\n').take(8).join('\n')}');
      }
    }
  } finally {
    gateway.close(force: true);
  }
}
