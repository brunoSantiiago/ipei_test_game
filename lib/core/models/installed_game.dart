class InstalledGame {
  const InstalledGame({
    required this.id,
    required this.version,
    required this.installPath,
  });

  final String id;
  final int version;
  final String installPath;

  factory InstalledGame.fromJson(Map<String, dynamic> json) {
    return InstalledGame(
      id: json['id'] as String,
      version: (json['version'] as num).toInt(),
      installPath: json['installPath'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return {'id': id, 'version': version, 'installPath': installPath};
  }
}
