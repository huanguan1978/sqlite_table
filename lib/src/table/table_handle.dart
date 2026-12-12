part of '../../sqlite_table.dart';

/// A lightweight, synchronous database connection handler managing SQLite connections.
///
/// Encapsulates connection lifecycle, Write-Ahead Logging (WAL) optimizations,
/// statement execution, queries, prepared statements, and atomic transactions.
///
/// ### Note: `logger` & `sqlite3` / Flutter SDK Compatibility
///
/// - `sqlite_table` is a pure Dart package and works with `sqlite3 >= 3.9.1` in
///   pure Dart environments (e.g., server-side or CLI applications).
/// - The `logger` (SQL tracing) feature relies on the `sqlite3_trace_v2` API,
///   which requires Dart's `sqlite3` package `>= 3.9.1` (`hooks >= 2.2.0` ->
///   `record_use >= 1.0.0` -> `meta >= 1.19.0`).
/// - **Flutter projects**: The Flutter SDK must pin `meta >= 1.19.0` (you can
///   verify this in your SDK's `packages/flutter/pubspec.yaml` or via
///   `flutter pub get`). If your Flutter SDK pins `meta < 1.19.0` (for example,
///   Flutter 3.38.10 pins `meta` to `1.17.0`), it will conflict with
///   `record_use >= 1.0.0`, preventing `hooks >= 2.2.0` and `sqlite3 >= 3.9.1`
///   from resolving.
/// - As a temporary workaround when hitting this Flutter SDK conflict:
///   1. **Disable the `logger` feature** (omit `logger` / keep it `null`).
///   2. Add `dependency_overrides: sqlite3: 3.5.2` in the host Flutter
///      project's `pubspec.yaml`.
///
/// ### Example:
/// ```dart
/// import 'package:dbtable/dbtable.dart';
///
/// // 1. Open a SQLite database with recommended initialization settings
/// final dbh = DbHandler.open(
///   'path/to/database.db',
///   initSqls: initSqls,
///   onMaintain: (rawDb) {
///     // Run schema migrations or adjustments
///   },
/// );
///
/// // 2. Execute DDL or update statements
/// dbh.execute('CREATE TABLE IF NOT EXISTS users (id TEXT PRIMARY KEY, name TEXT)');
/// dbh.execute('INSERT INTO users (id, name) VALUES (?, ?)', ['u1', 'Alice']);
///
/// // 3. Query records
/// final rows = dbh.select('SELECT * FROM users WHERE id = ?', ['u1']);
/// for (final row in rows) {
///   print(row['name']);
/// }
///
/// // 4. Execute inside an atomic transaction
/// dbh.transaction(() {
///   dbh.execute('UPDATE users SET name = ? WHERE id = ?', ['Bob', 'u1']);
/// });
///
/// // 5. Close the database handle
/// dbh.close();
/// ```
class DbHandler {
  final Database _rawDb;
  bool _isClosed = false;
  void Function()? _onCloseTrace;

  /// Private constructor wrapping a native SQLite [Database].
  DbHandler._(
    this._rawDb, {
    Logger? logger,
    Duration? slowThreshold = const Duration(milliseconds: 100),
    Level sqlLogLevel = Level.FINE,
    Level slowLogLevel = Level.WARNING,
  }) {
    if (logger != null) {
      _installTrace(
        logger,
        slowThreshold: slowThreshold,
        sqlLogLevel: sqlLogLevel,
        slowLogLevel: slowLogLevel,
      );
    }
  }

  /// Number of rows affected by the last write operation.
  int get updatedRows => _rawDb.updatedRows;

  /// Rowid produced by the most recent successful INSERT on this connection.
  ///
  /// This is a SQLite rowid, not necessarily a table's application-level
  /// primary key.
  int get lastInsertRowId => _rawDb.lastInsertRowId;

  /// Whether the handler has been closed.
  bool get isClosed => _isClosed;

  /// Direct access to the underlying raw [Database] instance.
  Database get rawDb => _rawDb;

  // ---------------------------------------------------------------------
  // Factory constructors – they now ONLY create/open a database connection.
  // ---------------------------------------------------------------------

  /// Opens a SQLite database file synchronously.
  /// Throws if the underlying `sqlite3.open` fails.
  factory DbHandler.open(
    String filePath, {
    Logger? logger,
    Duration? slowThreshold = const Duration(milliseconds: 100),
    Level sqlLogLevel = Level.FINE,
    Level slowLogLevel = Level.WARNING,
  }) {
    final rawDb = sqlite3.open(filePath);
    return DbHandler._(
      rawDb,
      logger: logger,
      slowThreshold: slowThreshold,
      sqlLogLevel: sqlLogLevel,
      slowLogLevel: slowLogLevel,
    );
  }

  /// Opens an in‑memory SQLite database instance.
  factory DbHandler.inMemory({
    Logger? logger,
    Duration? slowThreshold = const Duration(milliseconds: 100),
    Level sqlLogLevel = Level.FINE,
    Level slowLogLevel = Level.WARNING,
  }) {
    final rawDb = sqlite3.openInMemory();
    return DbHandler._(
      rawDb,
      logger: logger,
      slowThreshold: slowThreshold,
      sqlLogLevel: sqlLogLevel,
      slowLogLevel: slowLogLevel,
    );
  }

  /// Reuses an already opened SQLite [Database] instance.
  /// Caller retains ownership of the external connection.
  factory DbHandler.reuse(
    Database db, {
    Logger? logger,
    Duration? slowThreshold = const Duration(milliseconds: 100),
    Level sqlLogLevel = Level.FINE,
    Level slowLogLevel = Level.WARNING,
  }) => DbHandler._(
    db,
    logger: logger,
    slowThreshold: slowThreshold,
    sqlLogLevel: sqlLogLevel,
    slowLogLevel: slowLogLevel,
  );

  void _installTrace(
    Logger logger, {
    required Duration? slowThreshold,
    required Level sqlLogLevel,
    required Level slowLogLevel,
  }) {
    /*
    final pendingSql = <int, String?>{};
    try {
      _rawDb.trace = SqliteTraceCallback(
        (SqliteTrace event) {
          try {
            switch (event) {
              case SqliteTraceStatement(:final sql, :final statementAddress):
                if (pendingSql.length > 1024) {
                  pendingSql.clear();
                }
                pendingSql[statementAddress] = sql;
              case SqliteTraceProfile(:final duration, :final statementAddress):
                final sql = pendingSql.remove(statementAddress);
                final isSlow =
                    slowThreshold != null && duration >= slowThreshold;
                if (isSlow) {
                  if (logger.isLoggable(slowLogLevel)) {
                    logger.log(
                      slowLogLevel,
                      '[SLOW SQL] (${_formatDuration(duration)}) ${sql ?? '<internal>'}',
                    );
                  }
                } else if (logger.isLoggable(sqlLogLevel)) {
                  logger.log(
                    sqlLogLevel,
                    '[SQL] (${_formatDuration(duration)}) ${sql ?? '<internal>'}',
                  );
                }
              case SqliteTraceRow():
                break;
            }
          } catch (_) {
            // Prevent listener exceptions from propagating through SQLite FFI frames.
          }
          return 0;
        },
        statement: true,
        profile: true,
        row: false,
      );
    } on UnsupportedError catch (e, st) {
      if (logger.isLoggable(Level.WARNING)) {
        logger.warning(
          'SQL tracing is not supported by the current sqlite3 library.',
          e,
          st,
        );
      }
      return;
    }
    _onCloseTrace = () {
      pendingSql.clear();
      _rawDb.trace = null;
    };
    */
  }

  // ignore: unused_element
  static String _formatDuration(Duration duration) {
    if (duration.inMilliseconds >= 1) {
      return '${(duration.inMicroseconds / 1000).toStringAsFixed(2)}ms';
    }
    return '${duration.inMicroseconds}µs';
  }

  // ---------------------------------------------------------------------
  // Initialization & maintenance helpers.
  // ---------------------------------------------------------------------

  /// Executes optional initialization SQL statements.
  ///
  /// * PRAGMA statements are executed **outside** an explicit transaction,
  ///   because many PRAGMAs cannot be run inside a transaction.
  /// * Non‑PRAGMA statements are executed within a transaction that commits on
  ///   success or rolls back on failure.
  /// Returns a Record `(bool success, String message)`. When `success` is `false`
  /// the `message` contains the error description.
  (bool, String) initData({List<String>? initSqls}) {
    try {
      // 1️⃣ Execute PRAGMA statements outside a transaction.
      if (initSqls != null) {
        for (final sql in initSqls) {
          if (sql.trimLeft().toUpperCase().startsWith('PRAGMA')) {
            _rawDb.execute(sql);
          }
        }
      }
      // 2️⃣ Execute remaining statements inside a transaction.
      _rawDb.execute('BEGIN');
      if (initSqls != null) {
        for (final sql in initSqls) {
          if (!sql.trimLeft().toUpperCase().startsWith('PRAGMA')) {
            _rawDb.execute(sql);
          }
        }
      }
      _rawDb.execute('COMMIT');
      return (true, '');
    } catch (e) {
      try {
        _rawDb.execute('ROLLBACK');
      } catch (_) {}
      return (false, e.toString());
    }
  }

  /// Executes an optional maintenance callback on the underlying database.
  /// This method is essentially an alias for the previous `onMaintain`.
  /// It does **not** manage transactions – callers should wrap their logic
  /// in a transaction themselves if desired.
  /// Returns a Record `(bool success, String message)`.
  (bool, String) maintainData((bool, String) Function(Database) onMaintain) =>
      onMaintain(_rawDb);

  // ---------------------------------------------------------------------
  // Core CRUD helpers (unchanged).
  // ---------------------------------------------------------------------

  /// Executes an arbitrary SQL statement with optional [parameters].
  /// Returns the number of affected rows.
  int execute(String sql, [List<Object?> parameters = const []]) {
    _rawDb.execute(sql, parameters);
    return _rawDb.updatedRows;
  }

  /// Executes a SELECT query with optional [parameters] and returns a [ResultSet].
  ResultSet select(String sql, [List<Object?> parameters = const []]) {
    return _rawDb.select(sql, parameters);
  }

  /// Prepares a reusable [PreparedStatement] for optimized repeated execution.
  PreparedStatement prepare(String sql, {bool persistent = false}) {
    return _rawDb.prepare(sql, persistent: persistent);
  }

  /// Executes an [action] callback inside an atomic transaction.
  /// Automatically commits on success and rolls back on exception.
  R transaction<R>(R Function() action) {
    _rawDb.execute('BEGIN');
    try {
      final result = action();
      _rawDb.execute('COMMIT');
      return result;
    } catch (_) {
      try {
        _rawDb.execute('ROLLBACK');
      } catch (_) {}
      rethrow;
    }
  }

  /// Closes the underlying database connection and releases native resources.
  void close() {
    if (!_isClosed) {
      _onCloseTrace?.call();
      _onCloseTrace = null;
      _rawDb.close();
      _isClosed = true;
    }
  }
}
