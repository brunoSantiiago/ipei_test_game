import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_static/shelf_static.dart';

import '../../core/ports/out/local_game_server_port.dart';

class ShelfLocalGameServer implements LocalGameServerPort {
  ShelfLocalGameServer({this.port = 8787});

  final int port;
  HttpServer? _server;

  @override
  Future<String> start({required String rootDir}) async {
    await stop();

    final staticHandler = createStaticHandler(
      rootDir,
      defaultDocument: 'index.html',
    );

    final handler = const Pipeline()
        .addMiddleware(_noStoreHeaders())
        .addHandler(staticHandler);

    _server = await shelf_io.serve(handler, InternetAddress.loopbackIPv4, port);

    return 'http://127.0.0.1:${_server!.port}';
  }

  Middleware _noStoreHeaders() {
    return (Handler innerHandler) {
      return (Request request) async {
        final response = await innerHandler(request);
        return response.change(
          headers: {...response.headers, 'Cache-Control': 'no-store'},
        );
      };
    };
  }

  @override
  Future<void> stop() async {
    final server = _server;
    _server = null;
    if (server != null) {
      await server.close(force: true);
    }
  }
}
