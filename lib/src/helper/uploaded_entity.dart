part of '../../sqlite_table.dart';

/// Data entity representing a file uploaded to a remote File API.
///
/// The remote file fields follow the Gemini File resource shape. [localUri]
/// and [localKind] are local metadata used to identify the source file and its
/// intended upload purpose.
class UploadedEntity extends TableEntity {
  // -----------------------------------------------------------------
  // Static Column Name Constants
  // -----------------------------------------------------------------
  static const cName = 'name';
  static const cDisplayName = 'displayName';
  static const cMimeType = 'mimeType';
  static const cSizeBytes = 'sizeBytes';
  static const cCreateTime = 'createTime';
  static const cUpdateTime = 'updateTime';
  static const cExpirationTime = 'expirationTime';
  static const cSha256Hash = 'sha256Hash';
  static const cUri = 'uri';
  static const cDownloadUri = 'downloadUri';
  static const cState = 'state';
  static const cSource = 'source';
  static const cError = 'error';
  static const cVideoMetadata = 'videoMetadata';
  static const cLocalUri = 'localUri';
  static const cLocalKind = 'localKind';

  /// Immutable remote File API resource name and primary key.
  final String name;

  /// Human-readable file name.
  String? displayName;

  /// MIME type of the uploaded file.
  String mimeType;

  /// File size in bytes.
  int? sizeBytes;

  /// Time when the remote file was created.
  String createTime;

  /// Time when the remote file was last updated.
  String updateTime;

  /// Time when the remote file expires.
  String expirationTime;

  /// Base64-encoded SHA-256 hash of the file content.
  String? sha256Hash;

  /// URI of the remote file resource.
  String uri;

  /// URI used to download the remote file.
  String? downloadUri;

  /// Current processing state of the remote file.
  ///
  /// Typical values are `STATE_UNSPECIFIED`, `PROCESSING`, `ACTIVE`, and
  /// `FAILED`.
  String state;

  /// Source of the remote file, such as uploaded or generated.
  String? source;

  /// JSON-encoded processing error details, if any.
  ///
  /// The JSON object follows the Gemini `Status` shape, including `code`,
  /// `message`, and optional `details` fields.
  String? error;

  /// JSON-encoded video metadata, if the file is a video.
  ///
  /// The metadata may contain `videoDuration`, represented as a duration
  /// string such as `3.5s`.
  String? videoMetadata;

  /// Full URI of the original local file.
  String localUri;

  /// Local purpose of the upload, such as trialonly or selfonly.
  String localKind;

  UploadedEntity({
    required this.name,
    this.displayName,
    required this.mimeType,
    this.sizeBytes,
    required this.createTime,
    required this.updateTime,
    required this.expirationTime,
    this.sha256Hash,
    required this.uri,
    this.downloadUri,
    required this.state,
    this.source,
    this.error,
    this.videoMetadata,
    required this.localUri,
    required this.localKind,
  });

  factory UploadedEntity.fromMap(Map<String, dynamic> map) => UploadedEntity(
    name: map[cName] as String,
    displayName: map[cDisplayName] as String?,
    mimeType: map[cMimeType] as String,
    sizeBytes: (map[cSizeBytes] as num?)?.toInt(),
    createTime: map[cCreateTime] as String,
    updateTime: map[cUpdateTime] as String,
    expirationTime: map[cExpirationTime] as String,
    sha256Hash: map[cSha256Hash] as String?,
    uri: map[cUri] as String,
    downloadUri: map[cDownloadUri] as String?,
    state: map[cState] as String,
    source: map[cSource] as String?,
    error: map[cError] as String?,
    videoMetadata: map[cVideoMetadata] as String?,
    localUri: map[cLocalUri] as String,
    localKind: map[cLocalKind] as String,
  );

  /// Converts the Gemini File API JSON map into an [UploadedEntity].
  ///
  /// This adapter is intended only for data produced by the Gemini File API,
  /// where nested objects like `error` and `videoMetadata` are represented as
  /// Maps in the JSON payload, while the SQLite table stores them as flattened
  /// string fields.
  factory UploadedEntity.fromMapUseGeminiFile(Map<String, dynamic> map) {
    final rawSizeBytes = map[cSizeBytes];
    final rawError = map[cError];
    final rawVideoMetadata = map[cVideoMetadata];

    return UploadedEntity(
      name: map[cName] as String,
      displayName: map[cDisplayName] as String?,
      mimeType: map[cMimeType] as String,
      sizeBytes: rawSizeBytes is String
          ? int.tryParse(rawSizeBytes)
          : (rawSizeBytes as num?)?.toInt(),
      createTime: map[cCreateTime] as String,
      updateTime: map[cUpdateTime] as String,
      expirationTime: map[cExpirationTime] as String,
      sha256Hash: map[cSha256Hash] as String?,
      uri: map[cUri] as String,
      downloadUri: map[cDownloadUri] as String?,
      state: map[cState] as String,
      source: map[cSource] as String?,
      error: rawError is Map ? rawError.toString() : rawError as String?,
      videoMetadata: rawVideoMetadata is Map
          ? rawVideoMetadata.toString()
          : rawVideoMetadata as String?,
      localUri: map[cLocalUri] as String? ?? '',
      localKind: map[cLocalKind] as String? ?? '',
    );
  }

  @override
  Map<String, dynamic> toMap() => {
    cName: name,
    cDisplayName: displayName,
    cMimeType: mimeType,
    cSizeBytes: sizeBytes,
    cCreateTime: createTime,
    cUpdateTime: updateTime,
    cExpirationTime: expirationTime,
    cSha256Hash: sha256Hash,
    cUri: uri,
    cDownloadUri: downloadUri,
    cState: state,
    cSource: source,
    cError: error,
    cVideoMetadata: videoMetadata,
    cLocalUri: localUri,
    cLocalKind: localKind,
  };

  /// Converts an [UploadedEntity] into the Gemini File API JSON map shape.
  ///
  /// This adapter is intended only for data produced by or consumed by the
  /// Gemini File API. The SQLite table stores `error` and `videoMetadata` as
  /// flattened strings, but the remote API exposes them as nested Maps.
  Map<String, dynamic> toMapUseGeminiFile() => {
    cName: name,
    if (displayName != null) cDisplayName: displayName,
    cMimeType: mimeType,
    if (sizeBytes != null) cSizeBytes: sizeBytes.toString(),
    cCreateTime: createTime,
    cUpdateTime: updateTime,
    cExpirationTime: expirationTime,
    if (sha256Hash != null) cSha256Hash: sha256Hash,
    cUri: uri,
    if (downloadUri != null) cDownloadUri: downloadUri,
    cState: state,
    if (source != null) cSource: source,
    if (error != null) cError: error,
    if (videoMetadata != null) cVideoMetadata: videoMetadata,
    cLocalUri: localUri,
    cLocalKind: localKind,
  };

  @override
  String toString() =>
      'UploadedEntity(name: $name, state: $state, localKind: $localKind)';
}
