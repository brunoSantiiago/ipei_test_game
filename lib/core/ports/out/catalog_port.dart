import '../../models/game_catalog_entry.dart';

abstract interface class CatalogRemotePort {
  Future<List<GameCatalogEntry>> fetchCatalog();
}

abstract interface class CatalogCachePort {
  Future<List<GameCatalogEntry>?> loadCachedCatalog();

  Future<void> saveCatalog(List<GameCatalogEntry> entries);
}
