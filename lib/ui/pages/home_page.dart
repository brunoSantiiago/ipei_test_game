import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/models/game_launch_state.dart';
import '../../core/models/game_result.dart';
import '../../core/ports/in/play_game_port.dart';
import '../../core/ports/in/record_game_result_port.dart';
import 'game_webview_page.dart';

const String _pocGameId = 'memoria-dos-bichinhos';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.playGamePort,
    required this.recordGameResultPort,
  });

  final PlayGamePort playGamePort;
  final RecordGameResultPort recordGameResultPort;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  StreamSubscription<GameLaunchEvent>? _subscription;
  bool _isLoading = false;
  double? _downloadProgress;
  String? _statusText;
  String? _errorMessage;
  GameResult? _lastResult;

  @override
  void initState() {
    super.initState();
    _loadLastResult();
  }

  Future<void> _loadLastResult() async {
    final last = await widget.recordGameResultPort.lastCompleted(_pocGameId);
    if (mounted) setState(() => _lastResult = last);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  void _startGame() {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
      _downloadProgress = null;
      _statusText = 'Verificando jogo...';
      _errorMessage = null;
    });

    _subscription?.cancel();
    _subscription = widget.playGamePort
        .playGame(_pocGameId)
        .listen(
          (event) async {
            if (!mounted) return;
            switch (event) {
              case GameLaunchChecking():
                setState(() {
                  _statusText = 'Verificando catálogo...';
                });
              case GameLaunchDownloading(:final progress):
                setState(() {
                  _downloadProgress = progress;
                  final pct = progress != null
                      ? ' ${(progress * 100).round()}%'
                      : '';
                  _statusText = 'Baixando jogo...$pct';
                });
              case GameLaunchInstalling():
                setState(() {
                  _downloadProgress = null;
                  _statusText = 'Verificando e instalando...';
                });
              case GameLaunchReady(:final session):
                setState(() {
                  _isLoading = false;
                  _downloadProgress = null;
                  _statusText = null;
                });
                await Navigator.of(context).push(
                  MaterialPageRoute<bool>(
                    builder: (_) => GameWebViewPage(
                      url: session.url,
                      isFallbackOldVersion: session.isFallbackOldVersion,
                      onComplete: widget.playGamePort.stopGameSession,
                      onResult: widget.recordGameResultPort.record,
                    ),
                  ),
                );
                await _loadLastResult();
              case GameLaunchError(:final message):
                setState(() {
                  _isLoading = false;
                  _downloadProgress = null;
                  _statusText = null;
                  _errorMessage = message;
                });
            }
          },
          onError: (Object error) {
            if (!mounted) return;
            setState(() {
              _isLoading = false;
              _downloadProgress = null;
              _statusText = null;
              _errorMessage = 'Erro inesperado: $error';
            });
          },
        );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Playzulo PoC')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.pets, size: 48),
                  const SizedBox(height: 12),
                  Text(
                    'Memória dos Bichinhos',
                    style: Theme.of(context).textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  if (_isLoading) ...[
                    LinearProgressIndicator(value: _downloadProgress),
                    const SizedBox(height: 12),
                    Text(_statusText ?? 'Carregando...'),
                  ] else
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _startGame,
                        icon: const Icon(Icons.play_arrow),
                        label: Text(
                          _errorMessage != null ? 'Tentar novamente' : 'Jogar',
                        ),
                      ),
                    ),
                  if (_lastResult case final last?) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Último resultado: ${last.formattedDuration} · '
                      '${last.hits} acertos · ${last.mistakes} erros',
                      key: const Key('last-result'),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _errorMessage!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
