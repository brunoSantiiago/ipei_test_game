import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'package:talker_flutter/talker_flutter.dart';

import '../../core/logging/app_logger.dart';
import '../../core/models/game_result.dart';
import '../widgets/game_result_dialog.dart';

class GameWebViewPage extends StatefulWidget {
  const GameWebViewPage({
    super.key,
    required this.url,
    required this.onComplete,
    required this.onResult,
    this.isFallbackOldVersion = false,
  });

  final String url;
  final Future<void> Function() onComplete;

  final Future<GameResult?> Function(Object? payload) onResult;
  final bool isFallbackOldVersion;

  @override
  State<GameWebViewPage> createState() => _GameWebViewPageState();
}

class _GameWebViewPageState extends State<GameWebViewPage> {
  InAppWebViewController? _webViewController;
  bool _closing = false;
  bool _resultDialogOpen = false;
  bool _completedSeen = false;
  Completer<void>? _awaitingResult;

  Future<void> _handleGameResult(List<dynamic> args) async {
    final payload = args.isEmpty ? null : args.first;
    talker.info('[gameResult] payload recebido do jogo: $payload');
    final result = await widget.onResult(payload);
    if (result == null) {
      talker.warning('[gameResult] payload inválido/obsoleto, ignorado.');
      return;
    }
    talker.info('[gameResult] registrado: ${result.toJson()}');
    if (!result.isCompleted) {
      talker.debug('[gameResult] status in_progress: dialog não é exibido.');
      return;
    }
    _completedSeen = true;
    final waiting = _awaitingResult;
    if (waiting != null && !waiting.isCompleted) waiting.complete();
    if (!mounted || _closing || _resultDialogOpen) return;

    _resultDialogOpen = true;
    final exit = await showGameResultDialog(context, result);
    _resultDialogOpen = false;
    if (exit == true) await _handleExit();
  }

  /// Pede ao jogo para finalizar. O jogo responde enviando o resultado
  /// (`completed`), que abre o dialog. Se o jogo já terminou ou não responder
  /// em 2 s, sai direto.
  Future<void> _requestFinish() async {
    if (_closing || _awaitingResult != null) return;
    if (_completedSeen) return _handleExit();

    final waiting = _awaitingResult = Completer<void>();
    try {
      await _webViewController?.evaluateJavascript(
        source: 'window.playzuloFinish && window.playzuloFinish();',
      );
      await waiting.future.timeout(const Duration(seconds: 2));
    } on TimeoutException {
      _awaitingResult = null;
      await _handleExit();
      return;
    } finally {
      _awaitingResult = null;
    }
  }

  Future<void> _handleExit() async {
    if (_closing) return;
    _closing = true;
    await _webViewController?.stopLoading();
    await _webViewController?.loadUrl(
      urlRequest: URLRequest(url: WebUri('about:blank')),
    );
    await widget.onComplete();
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  void dispose() {
    if (!_closing) {
      widget.onComplete();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleExit();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('Memória dos Bichinhos'),
          actions: [
            IconButton(
              tooltip: 'Logs',
              icon: const Icon(Icons.bug_report),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => TalkerScreen(talker: talker)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton.icon(
                onPressed: _requestFinish,
                icon: const Icon(Icons.check),
                label: const Text('Concluir'),
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            if (widget.isFallbackOldVersion)
              MaterialBanner(
                content: const Text(
                  'Sem atualização disponível no momento. Abrindo a versão salva no aparelho.',
                ),
                actions: [
                  TextButton(
                    onPressed: () =>
                        ScaffoldMessenger.of(context)
                            .hideCurrentMaterialBanner(),
                    child: const Text('OK'),
                  ),
                ],
              ),
            Expanded(
              child: InAppWebView(
                initialUrlRequest: URLRequest(url: WebUri(widget.url)),
                initialSettings: InAppWebViewSettings(
                  javaScriptEnabled: true,
                  mediaPlaybackRequiresUserGesture: false,
                  allowsInlineMediaPlayback: true,
                  useShouldOverrideUrlLoading: false,
                ),
                onConsoleMessage: (_, msg) =>
                    talker.debug('[webview console] ${msg.message}'),
                onWebViewCreated: (controller) {
                  _webViewController = controller;
                  // Registrar antes de a página carregar.
                  controller.addJavaScriptHandler(
                    handlerName: 'gameResult',
                    callback: _handleGameResult,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
