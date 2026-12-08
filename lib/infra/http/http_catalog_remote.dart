import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/models/game_catalog_entry.dart';
import '../../core/ports/out/catalog_port.dart';

class HttpCatalogRemote implements CatalogRemotePort {
  HttpCatalogRemote({required this.catalogUrl, required this._client});

  final http.Client _client;
  final String catalogUrl;

  @override
  Future<List<GameCatalogEntry>> fetchCatalog() async {
    final response = await _client
        .get(Uri.parse(catalogUrl))
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode} ao buscar catálogo.');
    }
    final decoded = jsonDecode(response.body) as List<dynamic>;
    return decoded
        .map((item) => GameCatalogEntry.fromJson(item as Map<String, dynamic>))
        .toList();
  }
}
