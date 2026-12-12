part of '../../sqlite_table.dart';

/// [SettingsStorage] adapter backed by SQLite [KVStoreRepository].
///
/// Enables [SettingsRepository] and typed configuration/settings models to persist
/// directly into the SQLite database.
class KVStoreSettingsStorage implements SettingsStorage {
  final KVStoreRepository _store;

  KVStoreSettingsStorage(this._store);

  @override
  bool containsKey(String key) => _store.has(key);

  @override
  String? loadString(String key) {
    final value = _store.get(key);
    return value is String ? value : null;
  }

  @override
  Future<bool> saveString(String key, String value) {
    return Future.value(_store.set(key, value) > 0);
  }

  @override
  Future<bool> remove(String key) {
    return Future.value(_store.deleteById(key) > 0);
  }
}
