import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/ports/out/game_downloader_port.dart';

class HttpGameDownloader implements GameDownloaderPort {
  HttpGameDownloader({
    required this._client,
    Future<Directory> Function()? tempDirProvider,
  }) : _tempDirProvider = tempDirProvider ?? getTemporaryDirectory;

  final http.Client _client;
  final Future<Directory> Function() _tempDirProvider;

  @override
  Future<String> downloadToTempFile({
    required String url,
    required void Function(double? progress) onProgress,
  }) async {
    final tempDir = await _tempDirProvider();
    final fileName = 'game_${DateTime.now().microsecondsSinceEpoch}.zip';
    final file = File(p.join(tempDir.path, fileName));

    final request = http.Request('GET', Uri.parse(url));
    final response = await _client
        .send(request)
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode} ao baixar $url');
    }

    final totalBytes = response.contentLength;
    var receivedBytes = 0;
    final sink = file.openWrite();

    try {
      await for (final chunk in response.stream) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        if (totalBytes != null && totalBytes > 0) {
          onProgress((receivedBytes / totalBytes).clamp(0.0, 1.0));
        } else {
          onProgress(null);
        }
      }
      await sink.flush();
    } catch (_) {
      await sink.close();
      if (await file.exists()) {
        await file.delete();
      }
      rethrow;
    }
    await sink.close();
    return file.path;
  }
}
