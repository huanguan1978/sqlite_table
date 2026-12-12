part of '../../sqlite_table.dart';

/// Data entity representing a single key-value record in the `_kvstore_` table.
///
/// Holds a unique [key] and an arbitrary JSON-compatible [value].
class KVStoreEntity extends TableEntity {
  // -----------------------------------------------------------------
  // Static Column Name Constants
  // -----------------------------------------------------------------
  static const cKey = 'key';
  static const cValue = 'value';

  /// Primary key identifier for the stored entry.
  final String key;

  /// Parsed JSON data (e.g. Map, List, String, num, bool, null).
  final dynamic value;

  /// Creates a [KVStoreEntity] instance.
  KVStoreEntity({required this.key, required this.value});

  /// Deserializes a [Map<String, dynamic>] into a [KVStoreEntity].
  factory KVStoreEntity.fromMap(Map<String, dynamic> map) => KVStoreEntity(
    key: map[cKey] as String,
    value: map[cValue] != null ? jsonDecode(map[cValue] as String) : null,
  );

  @override
  Map<String, dynamic> toMap() => {cKey: key, cValue: jsonEncode(value)};

  @override
  String toString() => 'KVStoreEntity(key: $key, value: $value)';
}
