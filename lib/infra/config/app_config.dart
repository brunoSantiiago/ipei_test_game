import 'package:flutter_dotenv/flutter_dotenv.dart';

class AppConfig {
  const AppConfig({required this.catalogUrl});

  final String catalogUrl;

  factory AppConfig.fromEnv() {
    final url = dotenv.env['CATALOG_URL']?.trim();
    if (url == null || url.isEmpty) {
      return const AppConfig(catalogUrl: 'http://10.0.2.2:8000/catalog.json');
    }
    return AppConfig(catalogUrl: url);
  }
}
