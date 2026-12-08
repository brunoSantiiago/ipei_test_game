import '../../models/game_result.dart';

abstract interface class RecordGameResultPort {
  /// Recebe o payload bruto enviado pelo jogo. Retorna o resultado registrado,
  /// ou null se o payload for inválido ou obsoleto.
  Future<GameResult?> record(Object? payload);

  Future<List<GameResult>> history({String? gameId});

  Future<GameResult?> lastCompleted(String gameId);
}
