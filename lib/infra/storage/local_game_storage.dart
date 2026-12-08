import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/models/installed_game.dart';
import '../../core/ports/out/game_storage_port.dart';

class LocalGameStorage implements GameStoragePort {
  LocalGameStorage({
    Future<Directory> Function()? supportDirProvider,
    Future<Directory> Function()? tempDirProvider,
  }) : _supportDirProvider =
           supportDirProvider ?? getApplicationSupportDirectory,
       _tempDirProvider = tempDirProvider ?? getTemporaryDirectory;

  final Future<Directory> Function() _supportDirProvider;
  final Future<Directory> Function() _tempDirProvider;

  Future<File> _registryFile() async {
    final dir = await _supportDirProvider();
    return File(p.join(dir.path, 'installed_games.json'));
  }

  Future<Map<String, InstalledGame>> _readRegistry() async {
    final file = await _registryFile();
    if (!await file.exists()) return {};
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map(
        (key, value) => MapEntry(
          key,
          InstalledGame.fromJson(value as Map<String, dynamic>),
        ),
      );
    } catch (_) {
      return {};
    }
  }

  Future<void> _writeRegistry(Map<String, InstalledGame> registry) async {
    final file = await _registryFile();
    await file.parent.create(recursive: true);
    final encoded = jsonEncode(
      registry.map((key, value) => MapEntry(key, value.toJson())),
    );
    await file.writeAsString(encoded, flush: true);
  }

  @override
  Future<InstalledGame?> getInstalledGame(String gameId) async {
    final registry = await _readRegistry();
    return registry[gameId];
  }

  @override
  Future<void> saveInstalledGame(InstalledGame game) async {
    final registry = await _readRegistry();
    registry[game.id] = game;
    await _writeRegistry(registry);
  }

  @override
  Future<bool> directoryExistsAndHasIndex(String dirPath) async {
    final dir = Directory(dirPath);
    if (!await dir.exists()) return false;
    final indexFile = File(p.join(dirPath, 'index.html'));
    return indexFile.exists();
  }

  @override
  Future<bool> verifyFile({
    required String filePath,
    required int expectedSizeBytes,
    required String expectedSha256,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) return false;
    final length = await file.length();
    if (length != expectedSizeBytes) return false;

    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString().toLowerCase() == expectedSha256.toLowerCase();
  }

  @override
  Future<String> extractZipToTemp({
    required String zipPath,
    required String gameId,
    required int version,
  }) async {
    final tempDir = await _tempDirProvider();
    final extractDir = Directory(
      p.join(
        tempDir.path,
        'extract_${gameId}_v${version}_${DateTime.now().microsecondsSinceEpoch}',
      ),
    );
    await extractDir.create(recursive: true);
    final canonicalRoot = p.canonicalize(extractDir.path);

    try {
      final bytes = await File(zipPath).readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes, verify: true);

      for (final entry in archive) {
        final entryName = entry.name.replaceAll('\\', '/');
        if (entryName.isEmpty) continue;

        if (p.posix.isAbsolute(entryName) ||
            entryName.split('/').contains('..')) {
          throw FormatException(
            'Caminho inválido no zip (zip slip): $entryName',
          );
        }

        final destPath = p.canonicalize(p.join(canonicalRoot, entryName));
        if (!p.isWithin(canonicalRoot, destPath)) {
          throw FormatException(
            'Caminho fora do destino (zip slip): $entryName',
          );
        }

        if (entry.isFile) {
          final outFile = File(destPath);
          await outFile.parent.create(recursive: true);
          await outFile.writeAsBytes(entry.content as List<int>, flush: true);
        } else {
          await Directory(destPath).create(recursive: true);
        }
      }

      final indexFile = File(p.join(canonicalRoot, 'index.html'));
      if (!await indexFile.exists()) {
        throw const FormatException(
          'index.html não encontrado na raiz do zip.',
        );
      }

      return canonicalRoot;
    } catch (_) {
      if (await extractDir.exists()) {
        await extractDir.delete(recursive: true);
      }
      rethrow;
    }
  }

  @override
  Future<String> promoteTempToSupport({
    required String tempExtractDir,
    required String gameId,
    required int version,
  }) async {
    final supportDir = await _supportDirProvider();
    final gameParentDir = Directory(p.join(supportDir.path, 'games', gameId));
    await gameParentDir.create(recursive: true);

    final finalDir = Directory(p.join(gameParentDir.path, 'v$version'));
    if (await finalDir.exists()) {
      await finalDir.delete(recursive: true);
    }

    final sourceDir = Directory(tempExtractDir);
    try {
      await sourceDir.rename(finalDir.path);
    } on FileSystemException {
      // Fallback when temp and support directories are on different filesystems.
      await _copyDirectory(sourceDir, finalDir);
      await sourceDir.delete(recursive: true);
    }

    return finalDir.path;
  }

  Future<void> _copyDirectory(Directory source, Directory destination) async {
    await destination.create(recursive: true);
    await for (final entity in source.list(recursive: false)) {
      final targetPath = p.join(destination.path, p.basename(entity.path));
      if (entity is Directory) {
        await _copyDirectory(entity, Directory(targetPath));
      } else if (entity is File) {
        await entity.copy(targetPath);
      }
    }
  }

  @override
  Future<void> deleteDirectory(String dirPath) async {
    final dir = Directory(dirPath);
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }

  @override
  Future<void> cleanupTempPaths(List<String> paths) async {
    for (final path in paths) {
      final type = await FileSystemEntity.type(path);
      if (type == FileSystemEntityType.file) {
        await File(path).delete();
      } else if (type == FileSystemEntityType.directory) {
        await Directory(path).delete(recursive: true);
      }
    }
  }
}
