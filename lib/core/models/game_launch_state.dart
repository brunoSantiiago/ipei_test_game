class GameSession {
  const GameSession({
    required this.gameId,
    required this.url,
    required this.version,
    this.isFallbackOldVersion = false,
  });

  final String gameId;
  final String url;
  final int version;
  final bool isFallbackOldVersion;
}

sealed class GameLaunchEvent {
  const GameLaunchEvent();
}

class GameLaunchChecking extends GameLaunchEvent {
  const GameLaunchChecking();
}

class GameLaunchDownloading extends GameLaunchEvent {
  const GameLaunchDownloading(this.progress);

  /// Progress from 0.0 to 1.0, or null if total size is unknown.
  final double? progress;
}

class GameLaunchInstalling extends GameLaunchEvent {
  const GameLaunchInstalling();
}

class GameLaunchReady extends GameLaunchEvent {
  const GameLaunchReady(this.session);

  final GameSession session;
}

class GameLaunchError extends GameLaunchEvent {
  const GameLaunchError(this.message);

  final String message;
}
