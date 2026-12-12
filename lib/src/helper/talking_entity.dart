part of '../../sqlite_table.dart';

/// A lightweight projection of the `_talking_` table containing only the
/// file-attachment columns.
///
/// Used by [TalkingRepository.loadFileSlims] and [TalkingRepository.saveFileSlims]
/// to load and persist file references without touching any heavy BLOB or
/// large-text columns (`reqDat`, `rspDat`, etc.).
///
/// Both [reqFiles] and [rspFiles] carry the raw JSON strings exactly as stored
/// in the database. Encoding, decoding, and business-logic mutations (rename,
/// remove, etc.) are intentionally left to the caller:
/// - A `null` value means the column is `NULL` in the database.
/// - When passed to [TalkingRepository.saveFileSlims], a `null` field writes
///   `NULL` back to the column.
class TalkingFileSlim {
  final String reqId;
  final String? reqFiles;
  final String? rspFiles;

  const TalkingFileSlim({required this.reqId, this.reqFiles, this.rspFiles});

  @override
  String toString() =>
      'TalkingFileSlim(reqId: $reqId, reqFiles: $reqFiles, rspFiles: $rspFiles)';
}

/// Business example: a plain data entity representing a row in the `_talking_` table.
///
/// This class contains only the data fields and the mapping logic (`fromMap`
/// and `toMap`). All database operations (CRUD, recursive chain queries, etc.)
/// are handled by the corresponding `TalkingRepository` which extends
/// `TableRepository<TalkingEntity>`.
class TalkingEntity extends TableEntity {
  // -----------------------------------------------------------------
  // Static Column Name Constants
  // -----------------------------------------------------------------
  static const cReqId = 'reqId';
  static const cReqAt = 'reqAt';
  static const cReqText = 'reqText';
  static const cReqFiles = 'reqFiles';
  static const cReqDatId = 'reqDatId';
  static const cReqDat = 'reqDat';
  static const cRspFiles = 'rspFiles';
  static const cRspDat = 'rspDat';
  static const cRspDatId = 'rspDatId';
  static const cRspAt = 'rspAt';
  static const cRspText = 'rspText';
  static const cRspTextExtra = 'rspTextExtra';
  static const cRspKind = 'rspKind';
  static const cRspError = 'rspError';
  static const cRspTask = 'rspTask';

  /// Primary key – unique HTTP request identifier.
  final String reqId;

  /// Timestamp of the request time.
  String reqAt;

  /// plain text for the request input
  String? reqText;

  /// JSON string for the request attachments, eg:[('file://...', 'text/markdonw'), ('http://...', 'image/jpeg'), ...]
  String? reqFiles;

  /// Identifier of the previous request (links to the previous response's
  /// `rspDatId`). May be `null` for the root message.
  String? reqDatId;

  /// JSON string representing the request parameters.
  String reqDat;

  /// JSON string for the response files, eg:[('file://...', 'text/markdonw'), ('http://...', 'image/jpeg'), ...]
  String? rspFiles;

  /// JSON string representing the response data (may be `null` if not yet
  /// generated).
  String? rspDat;

  /// Identifier for the stored response data (used for linking chains).
  String? rspDatId;

  /// Timestamp of the last response update.
  String? rspAt;

  /// plain text for the response output
  String? rspText;

  /// plain text for the response output (extra text)
  String? rspTextExtra;

  /// Identifier for the API connection name (localonly/directonly/trailonly/serveonly/forwardonly)
  String? rspKind;

  /// plain text for the response error message
  String? rspError;

  /// Identifier for the client scheduled task name
  String? rspTask;

  TalkingEntity({
    required this.reqId,
    required this.reqAt,
    this.reqText,
    this.reqFiles,
    this.reqDatId,
    this.rspFiles,
    required this.reqDat,
    this.rspDat,
    this.rspDatId,
    this.rspAt,
    this.rspText,
    this.rspTextExtra,
    this.rspKind,
    this.rspError,
    this.rspTask,
  });

  /// Creates a [TalkingEntity] instance from a [Map<String, dynamic>].
  /// The map is expected to contain the columns defined in the `_talking_`
  /// table. JSON columns are returned as plain strings.
  factory TalkingEntity.fromMap(Map<String, dynamic> map) => TalkingEntity(
    reqId: map[cReqId] as String,
    reqAt: map[cReqAt] as String,
    reqText: map[cReqText] as String?,
    reqFiles: map[cReqFiles] as String?,
    reqDatId: map[cReqDatId] as String?,
    rspFiles: map[cRspFiles] as String?,
    reqDat: map[cReqDat] as String,
    rspDat: map[cRspDat] as String?,
    rspDatId: map[cRspDatId] as String?,
    rspAt: map[cRspAt] as String?,
    rspText: map[cRspText] as String?,
    rspTextExtra: map[cRspTextExtra] as String?,
    rspKind: map[cRspKind] as String?,
    rspError: map[cRspError] as String?,
    rspTask: map[cRspTask] as String?,
  );

  @override
  Map<String, dynamic> toMap() => {
    cReqId: reqId,
    cReqAt: reqAt,
    cReqText: reqText,
    cReqFiles: reqFiles,
    cReqDatId: reqDatId,
    cReqDat: reqDat,
    cRspFiles: rspFiles,
    cRspDat: rspDat,
    cRspDatId: rspDatId,
    cRspAt: rspAt,
    cRspText: rspText,
    cRspTextExtra: rspTextExtra,
    cRspKind: rspKind,
    cRspError: rspError,
    cRspTask: rspTask,
  };

  @override
  String toString() =>
      'TalkingEntity(reqId: $reqId, reqAt: $reqAt, reqDatId: $reqDatId, rspDatId: $rspDatId, rspAt: $rspAt, rspKind: $rspKind)';
}
