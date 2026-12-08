abstract interface class LocalGameServerPort {
  /// Starts an HTTP server bound to 127.0.0.1:8787 serving [rootDir].
  /// Returns the base URL (e.g. `http://127.0.0.1:8787`).
  Future<String> start({required String rootDir});

  Future<void> stop();
}
