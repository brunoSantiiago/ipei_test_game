import 'dart:async';

import 'package:ipei_test_game/core/logging/app_logger.dart';

import '../models/game_catalog_entry.dart';
import '../models/game_launch_state.dart';
import '../models/installed_game.dart';
import '../ports/in/play_game_port.dart';
import '../ports/out/catalog_port.dart';
import '../ports/out/game_downloader_port.dart';
import '../ports/out/game_storage_port.dart';
import '../ports/out/local_game_server_port.dart';

class PlayGameService implements PlayGamePort {
  PlayGameService({
    required this._catalogRemote,
    required this._catalogCache,
    required this._downloader,
    required this._storage,
    required this._server,
  });

  final CatalogRemotePort _catalogRemote;
  final CatalogCachePort _catalogCache;
  final GameDownloaderPort _downloader;
  final GameStoragePort _storage;
  final LocalGameServerPort _server;

  @override
  Stream<GameLaunchEvent> playGame(String gameId) {
    final controller = StreamController<GameLaunchEvent>();
    unawaited(_runPlayFlow(gameId, controller));
    return controller.stream;
  }

  Future<void> _runPlayFlow(
    String gameId,
    StreamController<GameLaunchEvent> controller,
  ) async {
    final tempPaths = <String>[];
    InstalledGame? validInstalled;

    try {
      controller.add(const GameLaunchChecking());

      final installed = await _storage.getInstalledGame(gameId);
      if (installed != null &&
          await _storage.directoryExistsAndHasIndex(installed.installPath)) {
        validInstalled = installed;
      }

      List<GameCatalogEntry>? catalog;
      try {
        catalog = await _catalogRemote.fetchCatalog();
        talker.info('[play] catálogo: $catalog');
        await _catalogCache.saveCatalog(catalog);
      } catch (e, st) {
        talker.handle(e, st, '[play] falha ao buscar catálogo remoto');
        catalog = await _catalogCache.loadCachedCatalog();
      }

      final entry = _findEntry(catalog, gameId);

      // Installed and up-to-date (or offline without catalog entry): open directly.
      if (validInstalled != null &&
          (entry == null || validInstalled.version == entry.version)) {
        final url = await _server.start(rootDir: validInstalled.installPath);
        controller.add(
          GameLaunchReady(
            GameSession(
              gameId: gameId,
              url: url,
              version: validInstalled.version,
            ),
          ),
        );
        return;
      }

      if (entry == null) {
        controller.add(
          const GameLaunchError(
            'Sem conexão com a internet e o jogo não está instalado no aparelho.',
          ),
        );
        return;
      }

      controller.add(const GameLaunchDownloading(0));
      final tempZipPath = await _downloader.downloadToTempFile(
        url: entry.url,
        onProgress: (progress) {
          if (!controller.isClosed) {
            controller.add(GameLaunchDownloading(progress));
          }
        },
      );
      tempPaths.add(tempZipPath);

      controller.add(const GameLaunchInstalling());
      final isValid = await _storage.verifyFile(
        filePath: tempZipPath,
        expectedSizeBytes: entry.sizeBytes,
        expectedSha256: entry.sha256,
      );

      if (!isValid) {
        throw StateError(
          'Falha na verificação de integridade (tamanho/SHA-256).',
        );
      }

      final tempExtractDir = await _storage.extractZipToTemp(
        zipPath: tempZipPath,
        gameId: gameId,
        version: entry.version,
      );
      tempPaths.add(tempExtractDir);

      final finalDir = await _storage.promoteTempToSupport(
        tempExtractDir: tempExtractDir,
        gameId: gameId,
        version: entry.version,
      );

      await _storage.saveInstalledGame(
        InstalledGame(
          id: gameId,
          version: entry.version,
          installPath: finalDir,
        ),
      );

      // Delete old version only after the new one is installed and registered.
      if (validInstalled != null && validInstalled.installPath != finalDir) {
        await _storage.deleteDirectory(validInstalled.installPath);
      }

      await _storage.cleanupTempPaths([tempZipPath]);

      final url = await _server.start(rootDir: finalDir);
      controller.add(
        GameLaunchReady(
          GameSession(gameId: gameId, url: url, version: entry.version),
        ),
      );
    } catch (error, st) {
      talker.handle(error, st, '[play] falha no fluxo de download/abertura');
      await _storage.cleanupTempPaths(tempPaths);

      if (validInstalled != null &&
          await _storage.directoryExistsAndHasIndex(
            validInstalled.installPath,
          )) {
        try {
          final url = await _server.start(rootDir: validInstalled.installPath);
          controller.add(
            GameLaunchReady(
              GameSession(
                gameId: gameId,
                url: url,
                version: validInstalled.version,
                isFallbackOldVersion: true,
              ),
            ),
          );
          return;
        } catch (serverError) {
          controller.add(
            GameLaunchError('Erro ao iniciar servidor local: $serverError'),
          );
          return;
        }
      }

      controller.add(
        GameLaunchError(
          'Não foi possível baixar ou abrir o jogo. Verifique sua conexão e tente novamente.\n($error)',
        ),
      );
    } finally {
      await controller.close();
    }
  }

  GameCatalogEntry? _findEntry(List<GameCatalogEntry>? catalog, String gameId) {
    if (catalog == null) return null;
    for (final entry in catalog) {
      if (entry.id == gameId) return entry;
    }
    return null;
  }

  @override
  Future<void> stopGameSession() => _server.stop();
}
