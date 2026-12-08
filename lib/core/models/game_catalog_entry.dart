import 'package:equatable/equatable.dart';

class GameCatalogEntry  extends  Equatable{
  const GameCatalogEntry({
    required this.id,
    required this.version,
    required this.url,
    required this.sha256,
    required this.sizeBytes,
    required this.tags,
  });

  final String id;
  final int version;
  final String url;
  final String sha256;
  final int sizeBytes;
  final List<String> tags;

  factory GameCatalogEntry.fromJson(Map<String, dynamic> json) {
    return GameCatalogEntry(
      id: json['id'] as String,
      version: (json['version'] as num).toInt(),
      url: json['url'] as String,
      sha256: json['sha256'] as String,
      sizeBytes: (json['sizeBytes'] as num).toInt(),
      tags: (json['tags'] as List<dynamic>).map((e) => e as String).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'version': version,
      'url': url,
      'sha256': sha256,
      'sizeBytes': sizeBytes,
      'tags': tags,
    };
  }

  @override
  List<Object?> get props => [
    id,
    version,
    url,
    sha256,
    sizeBytes,
    tags
  ];
}
