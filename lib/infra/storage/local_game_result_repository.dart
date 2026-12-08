import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/models/game_result.dart';
import '../../core/ports/out/game_result_repository_port.dart';

class LocalGameResultRepository implements GameResultRepositoryPort {
  LocalGameResultRepository({Future<Directory> Function()? supportDirProvider})
    : _supportDirProvider =
          supportDirProvider ?? getApplicationSupportDirectory;

  /// Limite para o arquivo não crescer sem controle.
  static const int maxEntries = 500;

  final Future<Directory> Function() _supportDirProvider;

  Future<File> _file() async {
    final dir = await _supportDirProvider();
    return File(p.join(dir.path, 'game_results.json'));
  }

  Future<List<GameResult>> _readAll() async {
    final file = await _file();
    if (!await file.exists()) return [];
    try {
      final decoded = jsonDecode(await file.readAsString()) as List<dynamic>;
      return decoded
          .map((e) => GameResult.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> upsert(GameResult result) async {
    final all = await _readAll();
    all.removeWhere((r) => r.sessionId == result.sessionId);
    all.add(result);
    all.sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
    final trimmed = all.take(maxEntries).toList();

    final file = await _file();
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(
      jsonEncode(trimmed.map((r) => r.toJson()).toList()),
      flush: true,
    );
    await tmp.rename(file.path);
  }

  @override
  Future<List<GameResult>> list({String? gameId}) async {
    final all = await _readAll();
    all.sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
    return gameId == null ? all : all.where((r) => r.gameId == gameId).toList();
  }
}
