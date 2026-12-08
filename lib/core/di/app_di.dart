import 'package:http/http.dart' as http;

import '../../infra/config/app_config.dart';
import '../../infra/http/http_catalog_remote.dart';
import '../../infra/http/http_game_downloader.dart';
import '../../infra/server/shelf_local_game_server.dart';
import '../../infra/storage/local_catalog_cache.dart';
import '../../infra/storage/local_game_storage.dart';
import '../../infra/storage/local_game_result_repository.dart';
import '../ports/in/play_game_port.dart';
import '../ports/in/record_game_result_port.dart';
import '../services/record_game_result_service.dart';
import '../services/play_game_service.dart';

class AppDi {
  AppDi._({
    required this.playGamePort,
    required this.recordGameResultPort,
    required http.Client client,
  }) : _httpClient = client;

  final PlayGamePort playGamePort;
  final RecordGameResultPort recordGameResultPort;
  final http.Client _httpClient;

  factory AppDi.create() {
    final config = AppConfig.fromEnv();
    final client = http.Client();

    final playGameService = PlayGameService(
      catalogRemote: HttpCatalogRemote(
        client: client,
        catalogUrl: config.catalogUrl,
      ),
      catalogCache: LocalCatalogCache(),
      downloader: HttpGameDownloader(client: client),
      storage: LocalGameStorage(),
      server: ShelfLocalGameServer(port: 8787),
    );

    final recordGameResultService = RecordGameResultService(
      repository: LocalGameResultRepository(),
    );

    return AppDi._(
      playGamePort: playGameService,
      recordGameResultPort: recordGameResultService,
      client: client,
    );
  }

  void dispose() {
    _httpClient.close();
  }
}
