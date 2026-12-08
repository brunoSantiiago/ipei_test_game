import '../../models/installed_game.dart';

abstract interface class GameStoragePort {
  Future<InstalledGame?> getInstalledGame(String gameId);

  Future<void> saveInstalledGame(InstalledGame game);

  Future<bool> directoryExistsAndHasIndex(String dirPath);

  Future<bool> verifyFile({
    required String filePath,
    required int expectedSizeBytes,
    required String expectedSha256,
  });

  /// Extracts [zipPath] into a temporary directory, rejecting any zip-slip
  /// paths and verifying that `index.html` exists at the root.
  Future<String> extractZipToTemp({
    required String zipPath,
    required String gameId,
    required int version,
  });

  /// Moves [tempExtractDir] into the persistent application support directory
  /// and returns the final directory path.
  Future<String> promoteTempToSupport({
    required String tempExtractDir,
    required String gameId,
    required int version,
  });

  Future<void> deleteDirectory(String dirPath);

  Future<void> cleanupTempPaths(List<String> paths);
}
