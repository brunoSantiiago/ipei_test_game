import '../logging/app_logger.dart';
import '../models/game_result.dart';
import '../ports/in/record_game_result_port.dart';
import '../ports/out/game_result_repository_port.dart';

class RecordGameResultService implements RecordGameResultPort {
  RecordGameResultService({required this._repository});

  final GameResultRepositoryPort _repository;

  // Serializa as gravações: o jogo pode enviar eventos em sequência rápida.
  Future<void> _queue = Future.value();

  @override
  Future<GameResult?> record(Object? payload) {
    final GameResult incoming;
    try {
      incoming = GameResult.fromGamePayload(payload);
    } on FormatException catch (e) {
      talker.error('[record] payload inválido: ${e.message} | $payload');
      return Future.value(null);
    }

    final completer = _queue.then((_) => _save(incoming));
    _queue = completer.then((_) {}, onError: (_) {});
    return completer;
  }

  Future<GameResult?> _save(GameResult incoming) async {
    final existing = (await _repository.list()).where(
      (r) => r.sessionId == incoming.sessionId,
    );
    if (existing.isNotEmpty) {
      final current = existing.first;
      // Uma sessão concluída não volta a "em andamento"; nada regride.
      if (current.isCompleted && !incoming.isCompleted) {
        talker.warning(
          '[record] ignorado: sessão ${incoming.sessionId} já concluída.',
        );
        return null;
      }
      if (!current.isCompleted &&
          !incoming.isCompleted &&
          incoming.durationMs < current.durationMs) {
        talker.warning('[record] ignorado: evento obsoleto (duração menor).');
        return null;
      }
    }
    await _repository.upsert(incoming);
    talker.info(
      '[record] salvo sessão ${incoming.sessionId} (${incoming.status.name})',
    );
    return incoming;
  }

  @override
  Future<List<GameResult>> history({String? gameId}) =>
      _repository.list(gameId: gameId);

  @override
  Future<GameResult?> lastCompleted(String gameId) async {
    final all = await _repository.list(gameId: gameId);
    for (final r in all) {
      if (r.isCompleted) return r;
    }
    return null;
  }
}
