part of '../../sqlite_table.dart';

/// Abstract repository providing generic CRUD operations delegated to [TableModel].
/// Concrete repositories should extend this class and implement any table‑specific
/// query or mutation methods. Each method delegates to its corresponding
/// [TableModel] method; follow that link for detailed behavior and examples.
///
/// Values are passed as SQL parameters, but column names and SQL fragments such
/// as [orderBy], [findIds]'s `where`, and [findWhere]'s `where` are inserted into
/// the query text. Supply only trusted SQL identifiers and expressions for
/// those arguments.
abstract class TableRepository<T extends TableEntity> {
  final TableModel<T> _table;

  TableRepository(this._table);

  /// Provides read‑only access to the underlying TableModel for subclasses.
  TableModel<T> get table => _table;

  /// Provides access to the underlying database connection handler.
  DbHandler get dbh => _table.dbh;

  // -----------------------------------------------------------------
  // Single-value cached operations
  // -----------------------------------------------------------------
  /// Checks whether any row matches [column] compared with [value].
  ///
  /// [operator] supports the comparison operators accepted by
  /// [TableModel.exists]. To match SQL `NULL`, pass `null` for [value] and set
  /// [nullCondition]; passing `null` without it throws [ArgumentError].
  /// See [TableModel.exists] for the full behavior.
  bool exists(
    String column,
    Object? value, {
    String operator = '=',
    NullCondition? nullCondition,
  }) => _table.exists(
    column,
    value,
    operator: operator,
    nullCondition: nullCondition,
  );

  /// Checks whether a row with the given primary key [pkValue] exists.
  ///
  /// Delegates to [TableModel.existsById].
  bool existsById(Object pkValue) => _table.existsById(pkValue);

  /// Finds the first entity matching [column] compared with [value].
  ///
  /// [operator] supports the comparison operators accepted by
  /// [TableModel.findOne]. To match SQL `NULL`, pass `null` for [value] and set
  /// [nullCondition]; passing `null` without it throws [ArgumentError]. Use
  /// [orderBy] to choose which matching row is returned first. See
  /// [TableModel.findOne] for the full behavior.
  T? findOne(
    String column,
    Object? value, {
    String operator = '=',
    NullCondition? nullCondition,
    String? orderBy,
  }) => _table.findOne(
    column,
    value,
    operator: operator,
    nullCondition: nullCondition,
    orderBy: orderBy,
  );

  /// Finds an entity by its primary key [pkValue], or returns `null` if absent.
  ///
  /// Delegates to [TableModel.findById].
  T? findById(Object pkValue) => _table.findById(pkValue);

  /// Deletes rows matching the given condition and returns the number deleted.
  ///
  /// A non-null [value] is compared using [operator]. To match SQL `NULL`, set
  /// [nullCondition]; it takes precedence over [value] and [operator]. If
  /// [column] is supplied without a value or null condition, an
  /// [ArgumentError] is thrown. If [column] is omitted, all rows are deleted.
  /// See [TableModel.deleteAll] for details and examples.
  int deleteAll({
    String? column,
    Object? value,
    String operator = '=',
    NullCondition? nullCondition,
  }) => _table.deleteAll(
    column: column,
    value: value,
    operator: operator,
    nullCondition: nullCondition,
  );

  /// Deletes a row by its primary key [pkValue] and returns the number deleted.
  ///
  /// Delegates to [TableModel.deleteById].
  int deleteById(Object pkValue) => _table.deleteById(pkValue);

  // -----------------------------------------------------------------
  // Persistence operations
  // -----------------------------------------------------------------
  /// Inserts or replaces [entity] (upsert with replace conflict mode).
  ///
  /// Equivalent to [upsert] with [UpsertMode.replace]. See
  /// [TableModel.insertOrReplace] for details.
  int save(T entity) => _table.insertOrReplace(entity);

  /// Inserts a new row or resolves conflicts according to [conflict].
  ///
  /// See [TableModel.upsert] for conflict behavior and details.
  int upsert(T entity, {UpsertMode conflict = UpsertMode.replace}) =>
      _table.upsert(entity, conflict: conflict);

  /// Inserts [entity] and returns [returning] columns as a map.
  ///
  /// A null or empty [returning] selects all columns. Names are trimmed and
  /// blank entries discarded; if none remain, all columns are selected.
  /// Otherwise, only the specified columns are returned. For rows with large
  /// text or BLOBs, select only the columns needed. See
  /// [TableModel.insertReturning] for details and examples.
  ///
  /// If no returned data is needed, use [save] or [upsert] instead; they
  /// return the affected-row count and default to [UpsertMode.replace].
  /// Pass [UpsertMode.abort] to [upsert] to match this method's default.
  Map<String, dynamic>? insertReturning(
    T entity, {
    UpsertMode conflict = UpsertMode.abort,
    List<String>? returning,
  }) => _table.insertReturning(
    entity,
    conflict: conflict,
    returning: returning,
  );

  /// Inserts [entity] and returns its primary-key value.
  ///
  /// Delegates to [TableModel.insertId]. If the key is not needed, use [save]
  /// or [upsert] instead; see [insertReturning] for their conflict defaults.
  Object? insertId(T entity, {UpsertMode conflict = UpsertMode.abort}) =>
      _table.insertId(entity, conflict: conflict);

  // -----------------------------------------------------------------
  // Collection & Query operations
  // -----------------------------------------------------------------
  /// Retrieves records with optional filtering, sorting, and pagination.
  ///
  /// When [column] and [nullCondition] are supplied, the null condition takes
  /// precedence over [value] and [operator]. Otherwise, a non-null [value] is
  /// compared using [operator]. If [value] is `null` and [nullCondition] is
  /// omitted, no filter is applied (even when [column] is supplied). See
  /// [TableModel.findAll] for the full behavior.
  List<T> findAll({
    String? column,
    Object? value,
    String operator = '=',
    NullCondition? nullCondition,
    String? orderBy,
    int? limit,
    int? offset,
  }) => _table.findAll(
    column: column,
    value: value,
    operator: operator,
    nullCondition: nullCondition,
    orderBy: orderBy,
    limit: limit,
    offset: offset,
  );

  /// Finds all rows where [column] matches any of the supplied [values].
  ///
  /// Returns an empty list when [values] is empty. See [TableModel.findIn] for
  /// ordering and query details.
  List<T> findIn(String column, List<dynamic> values, {String? orderBy}) =>
      _table.findIn(column, values, orderBy: orderBy);

  /// Deletes rows where [column] matches any of the supplied [values] and
  /// returns the number deleted.
  ///
  /// Returns `0` when [values] is empty. See [TableModel.deleteIn] for details.
  int deleteIn(String column, List<dynamic> values) =>
      _table.deleteIn(column, values);

  /// Retrieves entities matching a custom SQL [where] expression.
  ///
  /// Use `?` placeholders in [where] and provide their values in [args]. The
  /// expression itself is inserted into the SQL query, so it must be trusted.
  /// See [TableModel.findWhere] for ordering, pagination, and other details.
  List<T> findWhere({
    required String where,
    required List<dynamic> args,
    String? orderBy,
    int? limit,
    int? offset,
  }) => _table.findWhere(
    where: where,
    args: args,
    orderBy: orderBy,
    limit: limit,
    offset: offset,
  );

  /// Retrieves primary keys matching a custom SQL [where] expression.
  ///
  /// Use `?` placeholders in [where] and provide their values in [args]. The
  /// expression itself is inserted into the SQL query, so it must be trusted.
  /// This is useful when selecting IDs without deserializing full entities.
  /// See [TableModel.findIds] for ordering, pagination, and other details.
  List<dynamic> findIds({
    required String where,
    required List<dynamic> args,
    String? orderBy,
    int? limit,
    int? offset,
  }) => _table.findIds(
    where: where,
    args: args,
    orderBy: orderBy,
    limit: limit,
    offset: offset,
  );

  // -----------------------------------------------------------------
  // Lifecycle
  // -----------------------------------------------------------------
  /// Disposes the cached statements owned by the underlying [TableModel].
  ///
  /// Delegates to [TableModel.dispose].
  void dispose() => _table.dispose();
}
