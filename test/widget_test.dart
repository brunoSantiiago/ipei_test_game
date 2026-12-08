import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ipei_test_game/core/models/game_launch_state.dart';
import 'package:ipei_test_game/core/models/game_result.dart';
import 'package:ipei_test_game/core/ports/in/play_game_port.dart';
import 'package:ipei_test_game/core/ports/in/record_game_result_port.dart';
import 'package:ipei_test_game/ui/pages/home_page.dart';

class _FakePlayGamePort implements PlayGamePort {
  @override
  Stream<GameLaunchEvent> playGame(String gameId) => const Stream.empty();

  @override
  Future<void> stopGameSession() async {}
}

class _FakeRecordPort implements RecordGameResultPort {
  @override
  Future<GameResult?> record(Object? payload) async => null;

  @override
  Future<List<GameResult>> history({String? gameId}) async => [];

  @override
  Future<GameResult?> lastCompleted(String gameId) async => null;
}

void main() {
  testWidgets('HomePage exibe jogo e botão Jogar', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HomePage(
          playGamePort: _FakePlayGamePort(),
          recordGameResultPort: _FakeRecordPort(),
        ),
      ),
    );

    expect(find.text('Memória dos Bichinhos'), findsOneWidget);
    expect(find.text('Jogar'), findsOneWidget);
  });
}
