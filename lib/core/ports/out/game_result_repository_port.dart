import '../../models/game_result.dart';

abstract interface class GameResultRepositoryPort {
  /// Insere ou substitui o resultado da sessão ([GameResult.sessionId]).
  Future<void> upsert(GameResult result);

  /// Todos os resultados, do mais recente para o mais antigo.
  Future<List<GameResult>> list({String? gameId});
}
