abstract interface class GameDownloaderPort {
  /// Downloads [url] to a temporary file and returns its path.
  /// Reports progress in [0.0, 1.0], or null when content-length is unknown.
  Future<String> downloadToTempFile({
    required String url,
    required void Function(double? progress) onProgress,
  });
}
