import 'package:sqlite_table/sqlite_table.dart';
import 'package:test/test.dart';

TaskEntity _sampleTask({
  required String name,
  bool stopped = false,
  int intervalMicroseconds = 300000000,
  String lastSuccessTime = '2025-01-01T00:00:00.000Z',
  String? description = '刷新缓存',
  String? intervalDescription = '5m',
  List<TaskResult>? results,
}) => TaskEntity(
  name: name,
  stopped: stopped,
  intervalMicroseconds: intervalMicroseconds,
  lastSuccessTime: lastSuccessTime,
  description: description,
  intervalDescription: intervalDescription,
  results: results,
);

void main() {
  late DbHandler dbh;
  late TaskRepository repository;

  setUp(() {
    dbh = DbHandler.inMemory();
    dbh.initData(initSqls: initSqls);
    repository = TaskRepository(dbh);
  });

  tearDown(() {
    repository.dispose();
    dbh.close();
  });

  group('TaskEntity & Definition tests', () {
    test('serializes and deserializes correctly via fromMap / toMap', () {
      final task = _sampleTask(
        name: 'refresh-cache',
        results: [
          ('2025-01-01T00:00:00.000Z', 1, 'OK'),
          ('2025-01-01T00:05:00.000Z', 0, 'Timeout'),
        ],
      );

      final map = task.toMap();
      final fromMap = TaskEntity.fromMap(map);

      expect(fromMap, equals(task));
      expect(fromMap.name, equals('refresh-cache'));
      expect(fromMap.stopped, isFalse);
      expect(fromMap.intervalMicroseconds, equals(300000000));
      expect(fromMap.lastSuccessTime, equals('2025-01-01T00:00:00.000Z'));
      expect(fromMap.description, equals('刷新缓存'));
      expect(fromMap.intervalDescription, equals('5m'));
      expect(fromMap.results.length, equals(2));
      expect(fromMap.results[0], equals(('2025-01-01T00:00:00.000Z', 1, 'OK')));
      expect(fromMap.results[1], equals(('2025-01-01T00:05:00.000Z', 0, 'Timeout')));
    });

    test('toDefinition & fromDefinition work as expected', () {
      final task = _sampleTask(
        name: 'sync-data',
        results: [('2025-01-01T00:00:00.000Z', 1, 'Done')],
      );

      final def = task.toDefinition();
      expect(def['intervalMicroseconds'], equals(300000000));
      expect(def['stopped'], isFalse);
      expect(def['lastSuccessTime'], equals('2025-01-01T00:00:00.000Z'));
      expect(def['description'], equals('刷新缓存'));
      expect(def['intervalDescription'], equals('5m'));
      expect(def['results'], equals([
        ['2025-01-01T00:00:00.000Z', 1, 'Done'],
      ]));

      final restored = TaskEntity.fromDefinition('sync-data', def);
      expect(restored, equals(task));
    });

    test('fromDefinitions and extension toDefinitions convert batch properly', () {
      final inputMap = {
        'task-1': {
          'intervalMicroseconds': 60000000,
          'stopped': false,
          'lastSuccessTime': '2025-01-01T01:00:00.000Z',
          'description': 'Task 1',
          'intervalDescription': '1m',
          'results': [
            ['2025-01-01T01:00:00.000Z', 1, 'Success'],
          ],
        },
        'task-2': {
          'intervalMicroseconds': 120000000,
          'stopped': true,
          'lastSuccessTime': '',
          'description': 'Task 2',
          'intervalDescription': '2m',
          'results': [],
        },
      };

      final entities = TaskEntity.fromDefinitions(inputMap);
      expect(entities.length, equals(2));
      expect(entities[0].name, equals('task-1'));
      expect(entities[0].stopped, isFalse);
      expect(entities[1].name, equals('task-2'));
      expect(entities[1].stopped, isTrue);

      final outputMap = entities.toDefinitions();
      expect(outputMap.keys, containsAll(['task-1', 'task-2']));
      expect(outputMap['task-1']['description'], equals('Task 1'));
      expect(outputMap['task-2']['stopped'], isTrue);
    });
  });

  group('TaskRepository operations', () {
    test('persists and retrieves entity from database', () {
      final task = _sampleTask(name: 't1');
      expect(repository.save(task), equals(1));

      final retrieved = repository.findById('t1');
      expect(retrieved, isNotNull);
      expect(retrieved?.name, equals('t1'));
      expect(retrieved?.stopped, isFalse);
    });

    test('findRunning and findStopped and setStopped work correctly', () {
      repository.save(_sampleTask(name: 't1', stopped: false));
      repository.save(_sampleTask(name: 't2', stopped: true));
      repository.save(_sampleTask(name: 't3', stopped: false));

      expect(repository.findRunning().map((e) => e.name).toList(), equals(['t1', 't3']));
      expect(repository.findStopped().map((e) => e.name).toList(), equals(['t2']));

      // Toggle t1 to stopped
      expect(repository.setStopped('t1', true), equals(1));
      expect(repository.findRunning().map((e) => e.name).toList(), equals(['t3']));
      expect(repository.findStopped().map((e) => e.name).toList(), containsAll(['t1', 't2']));

      // Convert findRunning to definitions
      final runningDefs = repository.findRunning().toDefinitions();
      expect(runningDefs.keys, equals(['t3']));
    });

    test('updateLastSuccessTime updates column', () {
      repository.save(_sampleTask(name: 't1', lastSuccessTime: ''));
      expect(repository.updateLastSuccessTime('t1', '2025-05-01T12:00:00.000Z'), equals(1));

      final fetched = repository.findById('t1');
      expect(fetched?.lastSuccessTime, equals('2025-05-01T12:00:00.000Z'));
    });

    test('addResult, getResults, and removeResult (exact time match)', () {
      repository.save(_sampleTask(name: 't1'));

      expect(repository.getResults('t1'), isEmpty);

      repository.addResult('t1', ('2025-01-01T00:00:00.000Z', 1, 'R1'));
      repository.addResult('t1', ('2025-01-01T00:05:00.000Z', 0, 'R2'));

      final results = repository.getResults('t1');
      expect(results.length, equals(2));
      expect(results[0], equals(('2025-01-01T00:00:00.000Z', 1, 'R1')));
      expect(results[1], equals(('2025-01-01T00:05:00.000Z', 0, 'R2')));

      // Remove single result by time (exact match)
      expect(repository.removeResult('t1', '2025-01-01T00:00:00.000Z'), equals(1));
      final afterRemove = repository.getResults('t1');
      expect(afterRemove.length, equals(1));
      expect(afterRemove[0].$3, equals('R2'));

      // Removing non-existent time returns 0
      expect(repository.removeResult('t1', 'non-existent'), equals(0));
    });

    test('clearFailedResults deletes only failed results', () {
      final task = _sampleTask(
        name: 't1',
        results: [
          ('2025-01-01T00:00:00.000Z', 1, 'OK 1'),
          ('2025-01-01T00:01:00.000Z', 0, 'Failed 1'),
          ('2025-01-01T00:02:00.000Z', 1, 'OK 2'),
          ('2025-01-01T00:03:00.000Z', 0, 'Failed 2'),
        ],
      );
      repository.save(task);

      expect(repository.clearFailedResults('t1'), equals(1));
      final remaining = repository.getResults('t1');
      expect(remaining.length, equals(2));
      expect(remaining.every((r) => r.$2 == 1), isTrue);
      expect(remaining.map((r) => r.$3), equals(['OK 1', 'OK 2']));
    });

    test('clearResults removes all execution results', () {
      final task = _sampleTask(
        name: 't1',
        results: [('2025-01-01T00:00:00.000Z', 1, 'OK')],
      );
      repository.save(task);

      expect(repository.clearResults('t1'), equals(1));
      expect(repository.getResults('t1'), isEmpty);
    });

    test('cleanOldResults retains recent days and trims older records', () {
      final now = DateTime.utc(2025, 1, 10, 12, 0, 0);

      final task = _sampleTask(
        name: 't1',
        results: [
          // 15 days ago (should be removed when keeping 7 days)
          ('2024-12-26T12:00:00.000Z', 1, 'Day -15'),
          // 8 days ago (should be removed when keeping 7 days)
          ('2025-01-02T12:00:00.000Z', 1, 'Day -8'),
          // 6 days ago (should be kept)
          ('2025-01-04T12:00:00.000Z', 1, 'Day -6'),
          // 1 day ago (should be kept)
          ('2025-01-09T12:00:00.000Z', 1, 'Day -1'),
        ],
      );
      repository.save(task);

      // Clean with keepDays: 7
      expect(repository.cleanOldResults('t1', keepDays: 7, now: now), equals(1));
      final after7Days = repository.getResults('t1');
      expect(after7Days.length, equals(2));
      expect(after7Days.map((r) => r.$3), equals(['Day -6', 'Day -1']));

      // Clean further with keepDays: 2 (should drop Day -6)
      expect(repository.cleanOldResults('t1', keepDays: 2, now: now), equals(1));
      final after2Days = repository.getResults('t1');
      expect(after2Days.length, equals(1));
      expect(after2Days[0].$3, equals('Day -1'));
    });

    test('cleanAllOldResults trims across multiple tasks', () {
      final now = DateTime.utc(2025, 1, 10, 12, 0, 0);

      repository.save(_sampleTask(
        name: 't1',
        results: [
          ('2024-12-01T12:00:00.000Z', 1, 'Old 1'),
          ('2025-01-09T12:00:00.000Z', 1, 'Recent 1'),
        ],
      ));

      repository.save(_sampleTask(
        name: 't2',
        results: [
          ('2024-12-01T12:00:00.000Z', 0, 'Old 2'),
        ],
      ));

      expect(repository.cleanAllOldResults(keepDays: 7, now: now), equals(2));
      expect(repository.getResults('t1').length, equals(1));
      expect(repository.getResults('t1')[0].$3, equals('Recent 1'));
      expect(repository.getResults('t2'), isEmpty);
    });
  });
}
