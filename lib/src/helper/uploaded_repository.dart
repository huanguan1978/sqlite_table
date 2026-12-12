part of '../../sqlite_table.dart';

/// Repository for locally tracked files uploaded to a remote File API.
class UploadedRepository extends TableRepository<UploadedEntity> {
  UploadedRepository(
    DbHandler dbh, {
    String tableName = '_uploaded_',
    String pkColumn = UploadedEntity.cName,
  }) : super(
         TableModel<UploadedEntity>(
           dbh,
           tableName: tableName,
           pkColumn: pkColumn,
           fromMap: UploadedEntity.fromMap,
           toMap: (entity) => entity.toMap(),
         ),
       );

  /// Returns records whose remote expiration time is at or before [before].
  List<UploadedEntity> findExpired({DateTime? before}) {
    final cutoff = (before ?? DateTime.now().toUtc()).toIso8601String();
    return findAll(
      column: UploadedEntity.cExpirationTime,
      value: cutoff,
      operator: '<=',
      orderBy: '${UploadedEntity.cExpirationTime} ASC',
    );
  }

  /// Deletes records whose remote expiration time is at or before [before].
  int deleteExpired({DateTime? before}) {
    final cutoff = (before ?? DateTime.now().toUtc()).toIso8601String();
    return deleteAll(
      column: UploadedEntity.cExpirationTime,
      value: cutoff,
      operator: '<=',
    );
  }

  /// Returns records that failed processing or contain an error status.
  List<UploadedEntity> findErrors() {
    final rows = dbh.select(
      '''
      SELECT * FROM ${table.tableName}
      WHERE ${UploadedEntity.cState} = ?
        OR (${UploadedEntity.cError} IS NOT NULL AND ${UploadedEntity.cError} != '')
      ORDER BY ${UploadedEntity.cUpdateTime} ASC
      ''',
      ['FAILED'],
    );
    return rows.map(UploadedEntity.fromMap).toList();
  }

  /// Deletes records that failed processing or contain an error status.
  int deleteErrors() => dbh.execute(
    '''
    DELETE FROM ${table.tableName}
     WHERE ${UploadedEntity.cState} = ?
       OR (${UploadedEntity.cError} IS NOT NULL AND ${UploadedEntity.cError} != '')
    ''',
    ['FAILED'],
  );
}
