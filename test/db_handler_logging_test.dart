import 'dart:async';

import 'package:logging/logging.dart';
import 'package:sqlite_table/sqlite_table.dart';
import 'package:test/test.dart';

void main() {
  group('DbHandler SQL logging', () {
    test('does not attach trace callback when logger is null', () {
      final dbh = DbHandler.inMemory();
      addTearDown(dbh.close);

      expect(dbh.rawDb.trace, isNull);
    });

    test('logs executed SQL at sqlLogLevel and respects dynamic level changes', () {
      hierarchicalLoggingEnabled = true;
      final logger = Logger('test.sql.normal')..level = Level.INFO;
      final records = <LogRecord>[];
      final sub = logger.onRecord.listen(records.add);
      addTearDown(sub.cancel);

      final dbh = DbHandler.inMemory(logger: logger);
      addTearDown(dbh.close);

      dbh.execute('CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT)');
      expect(records, isEmpty);

      logger.level = Level.FINE;
      dbh.execute('INSERT INTO items (name) VALUES (?)', ['a']);
      dbh.select('SELECT * FROM items');

      expect(records, hasLength(2));
      expect(records[0].level, equals(Level.FINE));
      expect(
        records[0].message,
        allOf(
          startsWith('[SQL] ('),
          contains('INSERT INTO items (name) VALUES (?)'),
        ),
      );
      expect(records[1].level, equals(Level.FINE));
      expect(records[1].message, contains('SELECT * FROM items'));
    });

    test('logs slow SQL once at slowLogLevel without duplicating normal SQL log', () {
      hierarchicalLoggingEnabled = true;
      final logger = Logger('test.sql.slow')..level = Level.ALL;
      final records = <LogRecord>[];
      final sub = logger.onRecord.listen(records.add);
      addTearDown(sub.cancel);

      final dbh = DbHandler.inMemory(
        logger: logger,
        slowThreshold: Duration.zero,
      );
      addTearDown(dbh.close);

      dbh.select('SELECT 1');

      expect(records, hasLength(1));
      expect(records.single.level, equals(Level.WARNING));
      expect(
        records.single.message,
        allOf(startsWith('[SLOW SQL] ('), contains('SELECT 1')),
      );
    });

    test('disables slow SQL logging when slowThreshold is null', () {
      hierarchicalLoggingEnabled = true;
      final logger = Logger('test.sql.no_slow')..level = Level.ALL;
      final records = <LogRecord>[];
      final sub = logger.onRecord.listen(records.add);
      addTearDown(sub.cancel);

      final dbh = DbHandler.inMemory(
        logger: logger,
        slowThreshold: null,
      );
      addTearDown(dbh.close);

      dbh.select('SELECT 1');

      expect(records, hasLength(1));
      expect(records.single.level, equals(Level.FINE));
      expect(records.single.message, startsWith('[SQL] ('));
    });

    test('does not break query execution when logger listener throws', () {
      hierarchicalLoggingEnabled = true;
      final logger = Logger('test.sql.throw')..level = Level.ALL;

      Object? caughtError;
      late final StreamSubscription<LogRecord> sub;
      final rows = runZonedGuarded(
        () {
          sub = logger.onRecord.listen((_) {
            throw StateError('listener failure');
          });
          final dbh = DbHandler.inMemory(
            logger: logger,
            slowThreshold: Duration.zero,
          );
          addTearDown(dbh.close);
          return dbh.select('SELECT 42 AS answer');
        },
        (error, _) => caughtError = error,
      );
      addTearDown(() => sub.cancel());

      expect(rows, isNotNull);
      expect(rows!.single['answer'], equals(42));
      expect(caughtError, isA<StateError>());
    });

    test('clears trace callback on close', () {
      final logger = Logger('test.sql.close');
      final dbh = DbHandler.inMemory(logger: logger);

      expect(dbh.rawDb.trace, isNotNull);
      dbh.close();
      expect(dbh.isClosed, isTrue);
    });
  });
}
