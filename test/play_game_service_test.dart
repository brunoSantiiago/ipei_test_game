import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:ipei_test_game/core/models/game_catalog_entry.dart';
import 'package:ipei_test_game/core/models/game_launch_state.dart';
import 'package:ipei_test_game/core/ports/out/catalog_port.dart';
import 'package:ipei_test_game/core/ports/out/game_downloader_port.dart';
import 'package:ipei_test_game/core/ports/out/local_game_server_port.dart';
import 'package:ipei_test_game/core/services/play_game_service.dart';
import 'package:ipei_test_game/infra/server/shelf_local_game_server.dart';
import 'package:ipei_test_game/infra/storage/local_catalog_cache.dart';
import 'package:ipei_test_game/infra/storage/local_game_storage.dart';
import 'package:path/path.dart' as p;

class _FakeCatalogRemote implements CatalogRemotePort {
  _FakeCatalogRemote(this.onFetch);

  final Future<List<GameCatalogEntry>> Function() onFetch;

  @override
  Future<List<GameCatalogEntry>> fetchCatalog() => onFetch();
}

class _FakeDownloader implements GameDownloaderPort {
  _FakeDownloader(this.onDownload);

  int downloadCount = 0;
  final Future<String> Function(
    String url,
    void Function(double? progress) onProgress,
  )
  onDownload;

  @override
  Future<String> downloadToTempFile({
    required String url,
    required void Function(double? progress) onProgress,
  }) {
    downloadCount++;
    return onDownload(url, onProgress);
  }
}

class _FakeServer implements LocalGameServerPort {
  String? lastRootDir;
  bool stopped = false;

  @override
  Future<String> start({required String rootDir}) async {
    lastRootDir = rootDir;
    stopped = false;
    return 'http://127.0.0.1:8787';
  }

  @override
  Future<void> stop() async {
    stopped = true;
  }
}

Future<({String zipPath, String sha256Hex, int sizeBytes})> _createZipFile({
  required Directory tempDir,
  required String fileName,
  required Map<String, String> entries,
}) async {
  final archive = Archive();
  for (final MapEntry(:key, :value) in entries.entries) {
    final bytes = utf8.encode(value);
    archive.addFile(ArchiveFile(key, bytes.length, bytes));
  }
  final zipBytes = ZipEncoder().encode(archive);
  final zipFile = File(p.join(tempDir.path, fileName));
  await zipFile.writeAsBytes(zipBytes, flush: true);

  final digest = sha256.convert(zipBytes).toString();
  return (zipPath: zipFile.path, sha256Hex: digest, sizeBytes: zipBytes.length);
}

void main() {
  late Directory rootTemp;
  late Directory supportDir;
  late Directory workTempDir;
  late LocalCatalogCache catalogCache;
  late LocalGameStorage storage;
  late _FakeServer server;

  setUp(() async {
    rootTemp = await Directory.systemTemp.createTemp('playzulo_poc_test_');
    supportDir = await Directory(p.join(rootTemp.path, 'support')).create();
    workTempDir = await Directory(p.join(rootTemp.path, 'temp')).create();
    catalogCache = LocalCatalogCache(
      supportDirProvider: () async => supportDir,
    );
    storage = LocalGameStorage(
      supportDirProvider: () async => supportDir,
      tempDirProvider: () async => workTempDir,
    );
    server = _FakeServer();
  });

  tearDown(() async {
    if (await rootTemp.exists()) {
      await rootTemp.delete(recursive: true);
    }
  });

  test('instalação completa e reutilização sem novo download', () async {
    final zipInfo = await _createZipFile(
      tempDir: rootTemp,
      fileName: 'source_v1.zip',
      entries: {'index.html': '<html>v1</html>'},
    );

    final entry = GameCatalogEntry(
      id: 'memoria-dos-bichinhos',
      version: 1,
      url: 'http://example.com/memoria_v1.zip',
      sha256: zipInfo.sha256Hex,
      sizeBytes: zipInfo.sizeBytes,
      tags: const ['memoria', '3-5'],
    );

    final downloader = _FakeDownloader((url, onProgress) async {
      final copyPath = p.join(workTempDir.path, 'dl_v1.zip');
      await File(zipInfo.zipPath).copy(copyPath);
      onProgress(0.5);
      onProgress(1.0);
      return copyPath;
    });

    final service = PlayGameService(
      catalogRemote: _FakeCatalogRemote(() async => [entry]),
      catalogCache: catalogCache,
      downloader: downloader,
      storage: storage,
      server: server,
    );

    final events1 = await service.playGame('memoria-dos-bichinhos').toList();
    expect(events1.whereType<GameLaunchDownloading>(), isNotEmpty);
    final ready1 = events1.whereType<GameLaunchReady>().single;
    expect(ready1.session.version, 1);
    expect(ready1.session.url, 'http://127.0.0.1:8787');
    expect(ready1.session.isFallbackOldVersion, isFalse);
    expect(downloader.downloadCount, 1);
    expect(
      File(p.join(server.lastRootDir!, 'index.html')).existsSync(),
      isTrue,
    );

    final events2 = await service.playGame('memoria-dos-bichinhos').toList();
    expect(events2.whereType<GameLaunchDownloading>(), isEmpty);
    final ready2 = events2.whereType<GameLaunchReady>().single;
    expect(ready2.session.version, 1);
    expect(downloader.downloadCount, 1);
  });

  test('sha256 inválido falha, limpa temporários e não instala', () async {
    final zipInfo = await _createZipFile(
      tempDir: rootTemp,
      fileName: 'corrupt.zip',
      entries: {'index.html': '<html>corrupt</html>'},
    );

    final entry = GameCatalogEntry(
      id: 'memoria-dos-bichinhos',
      version: 1,
      url: 'http://example.com/memoria_v1.zip',
      sha256: '0' * 64,
      sizeBytes: zipInfo.sizeBytes,
      tags: const ['memoria'],
    );

    late String downloadedPath;
    final downloader = _FakeDownloader((url, onProgress) async {
      downloadedPath = p.join(workTempDir.path, 'bad_sha.zip');
      await File(zipInfo.zipPath).copy(downloadedPath);
      return downloadedPath;
    });

    final service = PlayGameService(
      catalogRemote: _FakeCatalogRemote(() async => [entry]),
      catalogCache: catalogCache,
      downloader: downloader,
      storage: storage,
      server: server,
    );

    final events = await service.playGame('memoria-dos-bichinhos').toList();
    expect(events.whereType<GameLaunchError>(), isNotEmpty);
    expect(await storage.getInstalledGame('memoria-dos-bichinhos'), isNull);
    expect(File(downloadedPath).existsSync(), isFalse);
  });

  test(
    'zip malicioso (zip slip) é bloqueado e não grava fora da pasta',
    () async {
      final zipInfo = await _createZipFile(
        tempDir: rootTemp,
        fileName: 'malicious.zip',
        entries: {'../evil.txt': 'pwned', 'index.html': '<html>ok</html>'},
      );

      final entry = GameCatalogEntry(
        id: 'memoria-dos-bichinhos',
        version: 1,
        url: 'http://example.com/evil.zip',
        sha256: zipInfo.sha256Hex,
        sizeBytes: zipInfo.sizeBytes,
        tags: const ['memoria'],
      );

      final downloader = _FakeDownloader((url, onProgress) async {
        final copyPath = p.join(workTempDir.path, 'evil_dl.zip');
        await File(zipInfo.zipPath).copy(copyPath);
        return copyPath;
      });

      final service = PlayGameService(
        catalogRemote: _FakeCatalogRemote(() async => [entry]),
        catalogCache: catalogCache,
        downloader: downloader,
        storage: storage,
        server: server,
      );

      final events = await service.playGame('memoria-dos-bichinhos').toList();
      expect(events.whereType<GameLaunchError>(), isNotEmpty);
      expect(File(p.join(workTempDir.path, 'evil.txt')).existsSync(), isFalse);
      expect(await storage.getInstalledGame('memoria-dos-bichinhos'), isNull);
    },
  );

  test('falha de rede sem jogo instalado retorna mensagem clara', () async {
    final service = PlayGameService(
      catalogRemote: _FakeCatalogRemote(
        () async => throw const SocketException('offline'),
      ),
      catalogCache: catalogCache,
      downloader: _FakeDownloader(
        (url, onProgress) async => throw UnimplementedError(),
      ),
      storage: storage,
      server: server,
    );

    final events = await service.playGame('memoria-dos-bichinhos').toList();
    final err = events.whereType<GameLaunchError>().single;
    expect(err.message, contains('Sem conexão'));
  });

  test('atualização com falha mantém versão antiga e abre offline', () async {
    final v1Zip = await _createZipFile(
      tempDir: rootTemp,
      fileName: 'v1.zip',
      entries: {'index.html': '<html>v1</html>'},
    );
    final v1Entry = GameCatalogEntry(
      id: 'memoria-dos-bichinhos',
      version: 1,
      url: 'http://example.com/v1.zip',
      sha256: v1Zip.sha256Hex,
      sizeBytes: v1Zip.sizeBytes,
      tags: const ['memoria'],
    );

    final serviceV1 = PlayGameService(
      catalogRemote: _FakeCatalogRemote(() async => [v1Entry]),
      catalogCache: catalogCache,
      downloader: _FakeDownloader((url, onProgress) async {
        final copyPath = p.join(workTempDir.path, 'v1_dl.zip');
        await File(v1Zip.zipPath).copy(copyPath);
        return copyPath;
      }),
      storage: storage,
      server: server,
    );
    await serviceV1.playGame('memoria-dos-bichinhos').toList();

    final v2Entry = GameCatalogEntry(
      id: 'memoria-dos-bichinhos',
      version: 2,
      url: 'http://example.com/v2.zip',
      sha256: 'f' * 64,
      sizeBytes: 100,
      tags: const ['memoria'],
    );

    final serviceV2Fail = PlayGameService(
      catalogRemote: _FakeCatalogRemote(() async => [v2Entry]),
      catalogCache: catalogCache,
      downloader: _FakeDownloader((url, onProgress) async {
        throw const SocketException('queda durante download');
      }),
      storage: storage,
      server: server,
    );

    final events = await serviceV2Fail
        .playGame('memoria-dos-bichinhos')
        .toList();
    final ready = events.whereType<GameLaunchReady>().single;
    expect(ready.session.version, 1);
    expect(ready.session.isFallbackOldVersion, isTrue);

    final installed = await storage.getInstalledGame('memoria-dos-bichinhos');
    expect(installed?.version, 1);
    expect(
      await storage.directoryExistsAndHasIndex(installed!.installPath),
      isTrue,
    );
  });

  test('servidor shelf local responde em 127.0.0.1:8787 com Cache-Control: no-store', () async {
    final gameDir = await Directory(p.join(rootTemp.path, 'game_srv')).create();
    await File(p.join(gameDir.path, 'index.html')).writeAsString('<h1>ok</h1>');

    final shelfServer = ShelfLocalGameServer(port: 8787);
    final url = await shelfServer.start(rootDir: gameDir.path);
    expect(url, 'http://127.0.0.1:8787');

    try {
      final response = await http.get(Uri.parse('$url/index.html'));
      expect(response.statusCode, 200);
      expect(response.body, '<h1>ok</h1>');
      expect(response.headers['cache-control'], 'no-store');
    } finally {
      await shelfServer.stop();
    }
  });
}
