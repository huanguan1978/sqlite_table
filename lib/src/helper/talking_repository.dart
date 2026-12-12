part of '../../sqlite_table.dart';

/// Categories used by [TalkingRepository.findTopLevelRecords].
enum TalkingRecordType {
  /// Completed-response roots, including roots without response data.
  dialog,

  /// All rows whose response data is null.
  preset,

  /// The union of [dialog] and [preset].
  all,
}

/// Filters conversation roots by their scheduled-task association.
enum TalkingSourceType { manual, scheduled, all }

/// An exclusive choice of time direction for a talking-record query.
class TalkingTimeFilter {
  /// Includes records at or after [cutoff].
  const TalkingTimeFilter.since(this.cutoff) : _before = false;

  /// Includes records strictly before [cutoff].
  const TalkingTimeFilter.before(this.cutoff) : _before = true;

  final DateTime cutoff;
  final bool _before;

  bool _matches(DateTime value) =>
      _before ? value.isBefore(cutoff) : !value.isBefore(cutoff);
}

/// Concrete repository for the `talking` table.
///
/// This class provides the business‑specific operations that are not part of the
/// generic CRUD interface, namely:
///   * `getChain` – retrieve the entire conversation chain starting from a root
///     request ID using a recursive CTE.
///   * `deleteChain` – cascade‑delete a conversation chain starting from a root
///     request ID, also using a recursive CTE.
///
/// All generic CRUD methods (`exists`, `findById`, `save`, `deleteById`, `findAll`)
/// are inherited from `TableRepository` and delegate to the underlying
/// `TableModel<TalkingEntity>`.
class TalkingRepository extends TableRepository<TalkingEntity> {
  /// Creates a repository bound to the given [dbh] and optional [tableName]
  /// (defaults to "_talking_").
  TalkingRepository(
    DbHandler dbh, {
    String tableName = '_talking_',
    String pkColumn = TalkingEntity.cReqId,
  }) : super(
         TableModel<TalkingEntity>(
           dbh,
           tableName: tableName,
           pkColumn: pkColumn,
           fromMap: TalkingEntity.fromMap,
           toMap: (t) => t.toMap(),
         ),
       );

  // -----------------------------------------------------------------
  // File-attachment helpers
  // -----------------------------------------------------------------
  /// Returns a lightweight list of every `_talking_` row that has at least one
  /// non-`NULL` file-attachment column (`reqFiles` or `rspFiles`).
  ///
  /// Only the three columns needed for file management are fetched; heavy
  /// payload columns (`reqDat`, `rspDat`, etc.) are never loaded.
  ///
  /// The caller is responsible for decoding each JSON string into the
  /// appropriate type (`List<Attachment>` for [TalkingEntity.cReqFiles],
  /// `UriMimePairs` for [TalkingEntity.cRspFiles]), applying any business
  /// mutations (rename, remove, …), and then re-encoding before handing the
  /// modified slims back to [saveFileSlims].
  List<TalkingFileSlim> loadFileSlims() {
    final rs = dbh.select(
      'SELECT ${TalkingEntity.cReqId},'
      ' ${TalkingEntity.cReqFiles},'
      ' ${TalkingEntity.cRspFiles}'
      ' FROM ${table.tableName}'
      ' WHERE ${TalkingEntity.cReqFiles} IS NOT NULL'
      '    OR ${TalkingEntity.cRspFiles} IS NOT NULL',
    );
    return rs
        .map(
          (row) => TalkingFileSlim(
            reqId: row[TalkingEntity.cReqId] as String,
            reqFiles: row[TalkingEntity.cReqFiles] as String?,
            rspFiles: row[TalkingEntity.cRspFiles] as String?,
          ),
        )
        .toList();
  }

  /// Persists the file-attachment columns for each entry in [slims] within a
  /// single transaction.
  ///
  /// For every [TalkingFileSlim] in the list:
  /// - A non-`null` [TalkingFileSlim.reqFiles] / [TalkingFileSlim.rspFiles]
  ///   writes the JSON string to the corresponding column.
  /// - A `null` value writes SQL `NULL` to the column.
  ///
  /// Only rows whose `reqId` already exists in the table are affected; unknown
  /// primary keys are silently skipped by the `UPDATE` statement.
  ///
  /// Returns the total number of rows actually updated across all entries.
  /// Returns `0` immediately when [slims] is empty.
  int saveFileSlims(List<TalkingFileSlim> slims) {
    if (slims.isEmpty) return 0;
    final stmt = dbh.prepare(
      'UPDATE ${table.tableName}'
      ' SET ${TalkingEntity.cReqFiles} = ?,'
      '     ${TalkingEntity.cRspFiles} = ?'
      ' WHERE ${TalkingEntity.cReqId} = ?',
    );
    try {
      dbh.execute('BEGIN');
      for (final slim in slims) {
        stmt.execute([slim.reqFiles, slim.rspFiles, slim.reqId]);
      }
      dbh.execute('COMMIT');
    } catch (_) {
      dbh.execute('ROLLBACK');
      rethrow;
    } finally {
      stmt.close();
    }
    return dbh.updatedRows;
  }

  // -----------------------------------------------------------------
  // Business‑specific queries
  // -----------------------------------------------------------------
  /// Finds conversation roots, parameter presets, or their union.
  ///
  /// A conversation root has a non-null `rspAt` and a null or empty
  /// `reqDatId`; a preset has a null `rspDat`. These categories may overlap.
  /// [sourceType] applies only to conversation roots, not presets.
  ///
  /// Results are ordered by the stored `reqAt` text in descending order, which
  /// may differ from chronological order when time-zone formats are mixed.
  /// When [timeFilter] is supplied, timestamps are parsed as ISO 8601:
  /// timestamps without an offset use the current device's local time zone,
  /// while timestamps with an offset represent their stated instant. Invalid
  /// timestamps throw [FormatException]. Filtering occurs before [limit].
  ///
  /// To delete chains whose first request is older than seven 24-hour periods:
  ///
  /// ```dart
  /// final cutoff = DateTime.now().subtract(const Duration(days: 7));
  /// final expired = talkingRepository.findTopLevelRecords(
  ///   recordType: TalkingRecordType.dialog,
  ///   timeFilter: TalkingTimeFilter.before(cutoff),
  /// );
  /// talkingRepository.deleteChains(expired.map((record) => record.reqId));
  /// ```
  ///
  /// If overlapping records must be protected as presets, exclude records
  /// whose `rspDat` is null before passing their IDs to [deleteChains].
  List<TalkingEntity> findTopLevelRecords({
    TalkingRecordType recordType = TalkingRecordType.all,
    TalkingSourceType sourceType = TalkingSourceType.all,
    TalkingTimeFilter? timeFilter,
    int? limit,
  }) {
    if (limit != null && limit < 0) {
      throw ArgumentError.value(limit, 'limit', 'Must not be negative');
    }

    final root =
        '${TalkingEntity.cRspAt} IS NOT NULL AND '
        "(${TalkingEntity.cReqDatId} = '' OR ${TalkingEntity.cReqDatId} IS NULL)";
    final source = switch (sourceType) {
      TalkingSourceType.manual => '${TalkingEntity.cRspTask} IS NULL',
      TalkingSourceType.scheduled => '${TalkingEntity.cRspTask} IS NOT NULL',
      TalkingSourceType.all => null,
    };
    final dialog = source == null ? '($root)' : '($root AND $source)';
    final preset = '${TalkingEntity.cRspDat} IS NULL';
    final where = switch (recordType) {
      TalkingRecordType.dialog => dialog,
      TalkingRecordType.preset => preset,
      TalkingRecordType.all => '($dialog OR $preset)',
    };
    final records = findWhere(
      where: where,
      args: [],
      orderBy: '${TalkingEntity.cReqAt} DESC',
      limit: timeFilter == null ? limit : null,
    );
    if (timeFilter == null) return records;

    final filtered = records.where(
      (record) => timeFilter._matches(DateTime.parse(record.reqAt)),
    );
    return (limit == null ? filtered : filtered.take(limit)).toList();
  }

  /// Retrieves the full conversation chain starting from [firstReqId].
  ///
  /// The query uses a recursive CTE to walk the chain where each record's
  /// `reqDatId` matches the previous record's `rspDatId`. The results are ordered
  /// by the sequence number to reflect the chronological order of the dialogue.
  List<TalkingEntity> getChain(String firstReqId) {
    final ResultSet rs = dbh.select(
      '''
      WITH RECURSIVE talking_chain AS (
        -- Anchor: select the root record
        SELECT reqId, reqAt, reqText, reqFiles, reqDatId, reqDat, rspFiles, rspDat, rspDatId, rspAt, rspKind, rspError, rspTask, rspText, rspTextExtra, 1 AS seq
        FROM ${table.tableName}
        WHERE reqId = ?
        UNION ALL
        -- Recursive step: follow the chain via reqDatId = rspDatId
        SELECT s.reqId, s.reqAt, s.reqText, s.reqFiles, s.reqDatId, s.reqDat, s.rspFiles, s.rspDat, s.rspDatId, s.rspAt, s.rspKind, s.rspText, s.rspError, s.rspTask, s.rspTextExtra, 
               c.seq + 1 AS seq
        FROM ${table.tableName} s
        INNER JOIN talking_chain c ON s.reqDatId = c.rspDatId
        WHERE s.reqDatId IS NOT NULL AND s.reqDatId != ''
      )
      SELECT reqId, reqAt, reqText, json(reqFiles) AS reqFiles, reqDatId,
             json(reqDat) AS reqDat, json(rspFiles) AS rspFiles,
             json(rspDat) AS rspDat, rspDatId, rspAt, rspKind,
             rspText, rspError, rspTask, rspTextExtra 
      FROM talking_chain
      ORDER BY seq ASC, rspAt ASC;
    ''',
      [firstReqId],
    );

    return rs.map(TalkingEntity.fromMap).toList();
  }

  /// Deletes the entire conversation chain that originates from [rootReqId].
  ///
  /// The CTE builds the same chain as `getChain` and then removes all rows
  /// whose `reqId` appears in the chain.
  void deleteChain(String rootReqId) {
    dbh.execute(
      '''
      WITH RECURSIVE talking_chain AS (
        SELECT reqId, rspDatId FROM ${table.tableName} WHERE reqId = ?
        UNION ALL
        SELECT s.reqId, s.rspDatId
        FROM ${table.tableName} s
        INNER JOIN talking_chain c ON s.reqDatId = c.rspDatId
        WHERE s.reqDatId IS NOT NULL AND s.reqDatId != ''
      )
      DELETE FROM ${table.tableName}
      WHERE reqId IN (SELECT reqId FROM talking_chain);
    ''',
      [rootReqId],
    );
  }

  /// Atomically deletes the chains rooted at [rootReqIds].
  ///
  /// IDs are trusted and are not checked for root or preset status. Each ID
  /// has the same semantics as [deleteChain], including nonexistent IDs and
  /// newer follow-up records. To protect overlapping presets, callers must
  /// exclude records whose `rspDat` is null before supplying their IDs.
  /// A savepoint permits use within an existing transaction. Failures are
  /// propagated after rolling back the batch.
  void deleteChains(Iterable<String> rootReqIds) {
    dbh.execute('SAVEPOINT talking_delete_chains');
    try {
      for (final rootReqId in rootReqIds) {
        deleteChain(rootReqId);
      }
      dbh.execute('RELEASE SAVEPOINT talking_delete_chains');
    } catch (_) {
      dbh.execute('ROLLBACK TO SAVEPOINT talking_delete_chains');
      dbh.execute('RELEASE SAVEPOINT talking_delete_chains');
      rethrow;
    }
  }
}
