/// Sub-library entrypoint re-exporting the underlying `sqlite3` package.
///
/// ## Design Rationale
/// The primary entrypoint (`package:sqlite_table/sqlite_table.dart`) intentionally
/// avoids exporting any symbols from the underlying `sqlite3` package. This prevents
/// global namespace pollution and eliminates identifier collisions with Flutter
/// widgets—most notably `sqlite3.Row` conflicting with Flutter's fundamental
/// layout widget [Row].
///
/// By providing this dedicated sub-library entrypoint, applications using
/// `sqlite_table` can access raw SQLite primitives on demand without needing
/// to declare a direct dependency on `sqlite3` in their own `pubspec.yaml`.
///
/// ## Typical Use Cases
/// - Direct execution of raw SQL queries or maintenance tasks via raw database handles.
/// - Iterating over raw [Row] instances in a [ResultSet] when custom serialization is required.
/// - Interacting with low-level SQLite native features or statements (`PreparedStatement`).
///
/// ## Usage Example
/// Import this sub-library with a namespace prefix to ensure complete symbol isolation:
/// ```dart
/// import 'package:sqlite_table/sqlite3.dart' as sqlite3;
/// import 'package:sqlite_table/sqlite_table.dart';
///
/// void performRawQuery(DbHandler handler) {
///   final sqlite3.Database db = handler.rawDb;
///   final sqlite3.ResultSet results = db.select('SELECT id, name FROM users');
///
///   for (final sqlite3.Row row in results) {
///     print('User ID: ${row['id']}, Name: ${row['name']}');
///   }
/// }
/// ```
library;

export 'package:sqlite3/sqlite3.dart';
