part of '../../sqlite_table.dart';

/// A 3-element tuple representing a task execution result:
/// - `$1`: execution timestamp (ISO8601 string, e.g. "2025-01-01T00:00:00.000Z")
/// - `$2`: success status (1 for success, 0 for failure)
/// - `$3`: text information (status message or error details)
typedef TaskResult = (String time, int success, String message);

/// Data entity representing a periodic task configuration in the `_task_` table.
class TaskEntity extends TableEntity {
  // -----------------------------------------------------------------
  // Static Column Name Constants
  // -----------------------------------------------------------------
  static const cKind = 'kind';
  static const cName = 'name';
  static const cStopped = 'stopped';
  static const cIntervalMicroseconds = 'intervalMicroseconds';
  static const cLastSuccessTime = 'lastSuccessTime';
  static const cIntervalDescription = 'intervalDescription';
  static const cDescription = 'description';
  static const cResults = 'results';

  /// Identifier for the API connection name (localonly/directonly/trailonly/serveonly/forwardonly)
  final String kind;

  /// Primary key and unique task identifier.
  final String name;

  /// Whether the task is stopped/paused.
  bool stopped;

  /// Execution interval in microseconds. Default is 300,000,000 (5 minutes).
  int intervalMicroseconds;

  /// Timestamp of the last successful execution.
  String lastSuccessTime;

  /// Optional human-readable interval description (e.g. '5m', '1h').
  String? intervalDescription;

  /// Optional description of the task.
  String? description;

  /// History of execution results represented as 3-element tuples.
  List<TaskResult> results;

  TaskEntity({
    required this.name,
    this.kind = '',
    this.stopped = false,
    this.intervalMicroseconds = 300000000,
    this.lastSuccessTime = '',
    this.intervalDescription,
    this.description,
    List<TaskResult>? results,
  }) : results = results == null ? [] : List.of(results);

  /// Deserializes a [Map<String, dynamic>] from a SQLite row into a [TaskEntity].
  factory TaskEntity.fromMap(Map<String, dynamic> map) {
    final rawStopped = map[cStopped];
    final stopped = switch (rawStopped) {
      bool b => b,
      num n => n != 0,
      String s => s.toLowerCase() == 'true' || s == '1',
      _ => false,
    };

    final rawInterval = map[cIntervalMicroseconds];
    final intervalMicroseconds = switch (rawInterval) {
      num n => n.toInt(),
      String s => int.tryParse(s) ?? 300000000,
      _ => 300000000,
    };

    final rawResults = map[cResults];
    final results = _parseResults(rawResults);

    return TaskEntity(
      kind: (map[cKind] as String?) ?? '',
      name: map[cName] as String,
      stopped: stopped,
      intervalMicroseconds: intervalMicroseconds,
      lastSuccessTime: (map[cLastSuccessTime] as String?) ?? '',
      intervalDescription: map[cIntervalDescription] as String?,
      description: map[cDescription] as String?,
      results: results,
    );
  }

  /// Deserializes a task definition from a map entry (e.g. task name as key and values map).
  factory TaskEntity.fromDefinition(String name, Map<String, dynamic> map) {
    final rawStopped = map[cStopped];
    final stopped = switch (rawStopped) {
      bool b => b,
      num n => n != 0,
      String s => s.toLowerCase() == 'true' || s == '1',
      _ => false,
    };

    final rawInterval = map[cIntervalMicroseconds];
    final intervalMicroseconds = switch (rawInterval) {
      num n => n.toInt(),
      String s => int.tryParse(s) ?? 300000000,
      _ => 300000000,
    };

    final kind = (map[cKind] as String?) ?? '';
    final rawResults = map[cResults];
    final results = _parseResults(rawResults);

    return TaskEntity(
      name: name,
      kind: kind,
      stopped: stopped,
      intervalMicroseconds: intervalMicroseconds,
      lastSuccessTime: (map[cLastSuccessTime] as String?) ?? '',
      intervalDescription: map[cIntervalDescription] as String?,
      description: map[cDescription] as String?,
      results: results,
    );
  }

  /// Deserializes a map of task definitions `{taskId: {...}}` into a list of [TaskEntity].
  static List<TaskEntity> fromDefinitions(Map<String, dynamic> definitions) {
    return definitions.entries.map((entry) {
      final val = entry.value;
      final map = val is Map
          ? val.map((k, v) => MapEntry(k.toString(), v))
          : <String, dynamic>{};
      return TaskEntity.fromDefinition(entry.key, map);
    }).toList();
  }

  /// Serializes this entity into a SQLite-compatible map.
  @override
  Map<String, dynamic> toMap() => {
    cKind: kind,
    cName: name,
    cStopped: stopped ? 1 : 0,
    cIntervalMicroseconds: intervalMicroseconds,
    cLastSuccessTime: lastSuccessTime,
    cIntervalDescription: intervalDescription,
    cDescription: description,
    cResults: results.isEmpty
        ? null
        : jsonEncode(results.map((r) => [r.$1, r.$2, r.$3]).toList()),
  };

  /// Serializes this entity to a task definition values map.
  Map<String, dynamic> toDefinition({bool includeResults = true}) => {
    cIntervalMicroseconds: intervalMicroseconds,
    cStopped: stopped,
    cLastSuccessTime: lastSuccessTime,
    if (description != null) cDescription: description,
    if (intervalDescription != null) cIntervalDescription: intervalDescription,
    if (includeResults)
      cResults: results.map((r) => [r.$1, r.$2, r.$3]).toList(),
  };

  /// Filters results to keep only those within [keepDays] days.
  List<TaskResult> filterResultsWithinDays({int keepDays = 7, DateTime? now}) {
    final cutoff = (now ?? DateTime.now().toUtc()).subtract(
      Duration(days: keepDays),
    );
    return results.where((r) {
      final dt = DateTime.tryParse(r.$1);
      if (dt == null) return true;
      return dt.isAfter(cutoff) || dt.isAtSameMomentAs(cutoff);
    }).toList();
  }

  /// Creates a copy with the given fields replaced.
  TaskEntity copyWith({
    String? kind,
    String? name,
    bool? stopped,
    int? intervalMicroseconds,
    String? lastSuccessTime,
    String? intervalDescription,
    String? description,
    List<TaskResult>? results,
  }) => TaskEntity(
    kind: kind ?? this.kind,
    name: name ?? this.name,
    stopped: stopped ?? this.stopped,
    intervalMicroseconds: intervalMicroseconds ?? this.intervalMicroseconds,
    lastSuccessTime: lastSuccessTime ?? this.lastSuccessTime,
    intervalDescription: intervalDescription ?? this.intervalDescription,
    description: description ?? this.description,
    results: results ?? this.results,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TaskEntity &&
          runtimeType == other.runtimeType &&
          kind == other.kind &&
          name == other.name &&
          stopped == other.stopped &&
          intervalMicroseconds == other.intervalMicroseconds &&
          lastSuccessTime == other.lastSuccessTime &&
          intervalDescription == other.intervalDescription &&
          description == other.description &&
          _resultsEquals(results, other.results);

  @override
  int get hashCode => Object.hash(
    kind,
    name,
    stopped,
    intervalMicroseconds,
    lastSuccessTime,
    intervalDescription,
    description,
    Object.hashAll(results.map((r) => Object.hash(r.$1, r.$2, r.$3))),
  );

  @override
  String toString() =>
      'TaskEntity(kind: $kind, name: $name, stopped: $stopped, intervalMicroseconds: $intervalMicroseconds, lastSuccessTime: $lastSuccessTime, resultsCount: ${results.length})';

  static List<TaskResult> _parseResults(dynamic raw) {
    if (raw == null) return [];
    dynamic decoded = raw;
    if (raw is List<int>) {
      try {
        decoded = jsonDecode(utf8.decode(raw));
      } catch (_) {
        return [];
      }
    } else if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return [];
      try {
        decoded = jsonDecode(trimmed);
      } catch (_) {
        return [];
      }
    }

    if (decoded is! List) return [];

    final list = <TaskResult>[];
    for (final item in decoded) {
      if (item is List && item.length >= 3) {
        final time = item[0].toString();
        final rawSuccess = item[1];
        final success = switch (rawSuccess) {
          num n => n.toInt(),
          bool b => b ? 1 : 0,
          String s => s == '1' || s.toLowerCase() == 'true' ? 1 : 0,
          _ => 0,
        };
        final message = item[2].toString();
        list.add((time, success, message));
      }
    }
    return list;
  }

  static bool _resultsEquals(List<TaskResult> a, List<TaskResult> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].$1 != b[i].$1 || a[i].$2 != b[i].$2 || a[i].$3 != b[i].$3) {
        return false;
      }
    }
    return true;
  }
}

/// Extension on [Iterable<TaskEntity>] providing convenient conversion to
/// task definition maps `{taskId: {...}}`.
extension TaskEntityIterableX on Iterable<TaskEntity> {
  /// Converts this collection of task entities to a map of task definitions.
  Map<String, dynamic> toDefinitions({bool includeResults = true}) {
    return {
      for (final entity in this)
        entity.name: entity.toDefinition(includeResults: includeResults),
    };
  }
}
