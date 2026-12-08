import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ipei_test_game/core/models/game_result.dart';
import 'package:ipei_test_game/core/services/record_game_result_service.dart';
import 'package:ipei_test_game/infra/storage/local_game_result_repository.dart';

Map<String, dynamic> payload({
  String sessionId = 's1',
  String status = 'completed',
  int durationMs = 503000,
  int hits = 10,
  int mistakes = 2,
}) => {
  'schemaVersion': 1,
  'sessionId': sessionId,
  'gameId': 'memoria-dos-bichinhos',
  'status': status,
  'durationMs': durationMs,
  'score': 83,
  'hits': hits,
  'mistakes': mistakes,
  'levelsCompleted': 10,
};

void main() {
  group('GameResult', () {
    test('formata o tempo como HH:MM:SS', () {
      expect(
        GameResult.formatDuration(const Duration(milliseconds: 503000)),
        '00:08:23',
      );
      expect(
        GameResult.formatDuration(const Duration(hours: 1, seconds: 5)),
        '01:00:05',
      );
    });

    test('faz o parse de um payload válido', () {
      final r = GameResult.fromGamePayload(payload());
      expect(r.isCompleted, isTrue);
      expect(r.formattedDuration, '00:08:23');
      expect(r.hits, 10);
      expect(r.mistakes, 2);
    });

    test('aceita Map<Object?, Object?> e score nulo', () {
      final raw = <Object?, Object?>{...payload(), 'score': null};
      expect(GameResult.fromGamePayload(raw).score, isNull);
    });

    test('rejeita payloads inválidos', () {
      expect(() => GameResult.fromGamePayload(null), throwsFormatException);
      expect(
        () => GameResult.fromGamePayload({...payload(), 'schemaVersion': 2}),
        throwsFormatException,
      );
      expect(
        () => GameResult.fromGamePayload({...payload(), 'status': 'x'}),
        throwsFormatException,
      );
      expect(
        () => GameResult.fromGamePayload({...payload(), 'hits': 'a'}),
        throwsFormatException,
      );
    });

    test('toJson/fromJson são simétricos', () {
      final r = GameResult.fromGamePayload(payload());
      expect(GameResult.fromJson(r.toJson()).toJson(), r.toJson());
    });
  });

  group('RecordGameResultService', () {
    late Directory dir;
    late RecordGameResultService service;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('results_test');
      service = RecordGameResultService(
        repository: LocalGameResultRepository(
          supportDirProvider: () async => dir,
        ),
      );
    });

    tearDown(() => dir.delete(recursive: true));

    test('ignora payload inválido', () async {
      expect(await service.record({'foo': 1}), isNull);
      expect(await service.history(), isEmpty);
    });

    test('mantém um registro por sessão (último vence)', () async {
      await service.record(payload(status: 'in_progress', durationMs: 1000));
      await service.record(payload(status: 'in_progress', durationMs: 5000));
      await service.record(payload());
      final all = await service.history();
      expect(all, hasLength(1));
      expect(all.single.isCompleted, isTrue);
    });

    test('sessão concluída não regride para em andamento', () async {
      await service.record(payload());
      expect(await service.record(payload(status: 'in_progress')), isNull);
      expect((await service.history()).single.isCompleted, isTrue);
    });

    test('lastCompleted ignora partidas parciais', () async {
      await service.record(payload(sessionId: 'a'));
      await service.record(payload(sessionId: 'b', status: 'in_progress'));
      final last = await service.lastCompleted('memoria-dos-bichinhos');
      expect(last?.sessionId, 'a');
    });

    test('grava eventos simultâneos sem perder nenhum', () async {
      await Future.wait([
        for (var i = 0; i < 5; i++) service.record(payload(sessionId: 's$i')),
      ]);
      expect(await service.history(), hasLength(5));
    });
  });
}
