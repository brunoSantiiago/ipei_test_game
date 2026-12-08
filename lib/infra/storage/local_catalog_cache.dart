import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/models/game_catalog_entry.dart';
import '../../core/ports/out/catalog_port.dart';

class LocalCatalogCache implements CatalogCachePort {
  LocalCatalogCache({Future<Directory> Function()? supportDirProvider})
    : _supportDirProvider =
          supportDirProvider ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _supportDirProvider;

  Future<File> _cacheFile() async {
    final dir = await _supportDirProvider();
    return File(p.join(dir.path, 'catalog_cache.json'));
  }

  @override
  Future<List<GameCatalogEntry>?> loadCachedCatalog() async {
    final file = await _cacheFile();
    if (!await file.exists()) return null;
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((e) => GameCatalogEntry.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveCatalog(List<GameCatalogEntry> entries) async {
    final file = await _cacheFile();
    await file.parent.create(recursive: true);
    final payload = jsonEncode(entries.map((e) => e.toJson()).toList());
    await file.writeAsString(payload, flush: true);
  }
}
