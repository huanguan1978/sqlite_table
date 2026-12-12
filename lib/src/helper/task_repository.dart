part of '../../sqlite_table.dart';

/// Repository for managing periodic tasks in the `_task_` table.
class TaskRepository extends TableRepository<TaskEntity> {
  TaskRepository(
    DbHandler dbh, {
    String tableName = '_task_',
    String pkColumn = TaskEntity.cName,
  }) : super(
         TableModel<TaskEntity>(
           dbh,
           tableName: tableName,
           pkColumn: pkColumn,
           fromMap: TaskEntity.fromMap,
           toMap: (entity) => entity.toMap(),
         ),
       );

  /// Returns all active/running tasks (stopped == false).
  List<TaskEntity> findRunning() =>
      findAll(column: TaskEntity.cStopped, value: 0);

  /// Returns all stopped/paused tasks (stopped == true).
  List<TaskEntity> findStopped() =>
      findAll(column: TaskEntity.cStopped, value: 1);

  /// Updates the stopped state of a task by [name].
  int setStopped(String name, bool stopped) => dbh.execute(
    'UPDATE ${table.tableName} SET ${TaskEntity.cStopped} = ? WHERE ${TaskEntity.cName} = ?',
    [stopped ? 1 : 0, name],
  );

  /// Updates the timestamp of the last successful execution for task [name].
  int updateLastSuccessTime(String name, String time) => dbh.execute(
    'UPDATE ${table.tableName} SET ${TaskEntity.cLastSuccessTime} = ? WHERE ${TaskEntity.cName} = ?',
    [time, name],
  );

  /// Retrieves all execution results for a task by [name].
  List<TaskResult> getResults(String name) {
    final task = findById(name);
    if (task == null) return const [];
    return List.unmodifiable(task.results);
  }

  /// Appends a new execution [result] to the task's history.
  int addResult(String name, TaskResult result) {
    final task = findById(name);
    if (task == null) return 0;
    final updated = [...task.results, result];
    return _updateResults(name, updated);
  }

  /// Removes an execution result matching the exact [time] string.
  int removeResult(String name, String time) {
    final task = findById(name);
    if (task == null) return 0;
    final updated = task.results.where((r) => r.$1 != time).toList();
    if (updated.length == task.results.length) return 0;
    return _updateResults(name, updated);
  }

  /// Clears all execution results for task [name].
  int clearResults(String name) => dbh.execute(
    'UPDATE ${table.tableName} SET ${TaskEntity.cResults} = NULL WHERE ${TaskEntity.cName} = ?',
    [name],
  );

  /// Clears all failed execution results (`success == 0`) for task [name].
  int clearFailedResults(String name) {
    final task = findById(name);
    if (task == null) return 0;
    final updated = task.results.where((r) => r.$2 != 0).toList();
    if (updated.length == task.results.length) return 0;
    return _updateResults(name, updated);
  }

  /// Trims execution results older than [keepDays] days for task [name].
  ///
  /// Defaults to retaining 7 days of results.
  int cleanOldResults(String name, {int keepDays = 7, DateTime? now}) {
    final task = findById(name);
    if (task == null) return 0;
    final cutoff = (now ?? DateTime.now().toUtc()).subtract(
      Duration(days: keepDays),
    );
    final updated = task.results.where((r) {
      final dt = DateTime.tryParse(r.$1);
      if (dt == null) return true;
      return dt.isAfter(cutoff) || dt.isAtSameMomentAs(cutoff);
    }).toList();
    if (updated.length == task.results.length) return 0;
    return _updateResults(name, updated);
  }

  /// Trims execution results older than [keepDays] days across all tasks.
  int cleanAllOldResults({int keepDays = 7, DateTime? now}) {
    final tasks = findAll();
    var affected = 0;
    for (final task in tasks) {
      if (task.results.isNotEmpty) {
        affected += cleanOldResults(task.name, keepDays: keepDays, now: now);
      }
    }
    return affected;
  }

  int _updateResults(String name, List<TaskResult> results) {
    final payload = results.isEmpty
        ? null
        : jsonEncode(results.map((r) => [r.$1, r.$2, r.$3]).toList());
    return dbh.execute(
      'UPDATE ${table.tableName} SET ${TaskEntity.cResults} = ? WHERE ${TaskEntity.cName} = ?',
      [payload, name],
    );
  }
}
