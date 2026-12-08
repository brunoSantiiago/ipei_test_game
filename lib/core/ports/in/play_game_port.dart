import '../../models/game_launch_state.dart';

abstract interface class PlayGamePort {
  Stream<GameLaunchEvent> playGame(String gameId);

  Future<void> stopGameSession();
}
