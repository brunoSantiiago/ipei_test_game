enum GameResultStatus { inProgress, completed }

/// Resultado de uma partida enviado pelo jogo (handler JS `gameResult`).
class GameResult {
  const GameResult({
    required this.sessionId,
    required this.gameId,
    required this.status,
    required this.durationMs,
    required this.score,
    required this.hits,
    required this.mistakes,
    required this.levelsCompleted,
    required this.receivedAt,
  });

  static const int supportedSchemaVersion = 1;

  final String sessionId;
  final String gameId;
  final GameResultStatus status;
  final int durationMs;

  /// Percentual de acertos (0 a 100) ou null se ainda não houve tentativas.
  final int? score;
  final int hits;
  final int mistakes;
  final int levelsCompleted;
  final DateTime receivedAt;

  bool get isCompleted => status == GameResultStatus.completed;

  Duration get duration => Duration(milliseconds: durationMs);

  String get formattedDuration => formatDuration(duration);

  static String formatDuration(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  /// Converte o payload do jogo. Lança [FormatException] se for inválido.
  factory GameResult.fromGamePayload(Object? payload, {DateTime? now}) {
    if (payload is! Map) {
      throw const FormatException('Payload do jogo não é um objeto.');
    }
    final json = Map<String, dynamic>.from(payload);
    if (json['schemaVersion'] != supportedSchemaVersion) {
      throw FormatException(
        'schemaVersion não suportado: ${json['schemaVersion']}',
      );
    }
    final sessionId = json['sessionId'];
    final gameId = json['gameId'];
    if (sessionId is! String || sessionId.isEmpty) {
      throw const FormatException('sessionId ausente.');
    }
    if (gameId is! String || gameId.isEmpty) {
      throw const FormatException('gameId ausente.');
    }
    final status = switch (json['status']) {
      'completed' => GameResultStatus.completed,
      'in_progress' => GameResultStatus.inProgress,
      final other => throw FormatException('status inválido: $other'),
    };

    int intField(String key) {
      final value = json[key];
      if (value is! num) throw FormatException('Campo "$key" inválido.');
      return value.toInt();
    }

    return GameResult(
      sessionId: sessionId,
      gameId: gameId,
      status: status,
      durationMs: intField('durationMs'),
      score: (json['score'] as num?)?.toInt(),
      hits: intField('hits'),
      mistakes: intField('mistakes'),
      levelsCompleted: intField('levelsCompleted'),
      receivedAt: now ?? DateTime.now(),
    );
  }

  factory GameResult.fromJson(Map<String, dynamic> json) {
    return GameResult(
      sessionId: json['sessionId'] as String,
      gameId: json['gameId'] as String,
      status: json['status'] == 'completed'
          ? GameResultStatus.completed
          : GameResultStatus.inProgress,
      durationMs: (json['durationMs'] as num).toInt(),
      score: (json['score'] as num?)?.toInt(),
      hits: (json['hits'] as num).toInt(),
      mistakes: (json['mistakes'] as num).toInt(),
      levelsCompleted: (json['levelsCompleted'] as num).toInt(),
      receivedAt: DateTime.parse(json['receivedAt'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'sessionId': sessionId,
      'gameId': gameId,
      'status': isCompleted ? 'completed' : 'in_progress',
      'durationMs': durationMs,
      'score': score,
      'hits': hits,
      'mistakes': mistakes,
      'levelsCompleted': levelsCompleted,
      'receivedAt': receivedAt.toIso8601String(),
    };
  }
}
