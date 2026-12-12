part of '../../sqlite_table.dart';

/// recommendedInitSqls
final List<String> initSqls = [
  // Enable Write‑Ahead Logging for better concurrency
  'PRAGMA journal_mode = WAL;',
  // Balance performance and safety
  'PRAGMA synchronous = NORMAL;',
  // Wait up to 5 seconds when the database is locked
  'PRAGMA busy_timeout = 5000;',
  // Enforce foreign‑key constraints
  'PRAGMA foreign_keys = ON;',

  // Your own CREATE statements
  '''
  CREATE TABLE IF NOT EXISTS _kvstore_ (
    key   TEXT PRIMARY KEY,
    value BLOB
  );
  ''',
  '''
  CREATE TABLE IF NOT EXISTS _talking_ (
    reqId    TEXT  PRIMARY KEY,
    reqAt    TEXT  NOT NULL  DEFAULT (STRFTIME('%Y-%m-%dT%H:%M:%fZ', 'now')),
    reqText  TEXT  NULL,
    reqFiles BLOB  NULL, 
    reqDatId TEXT  NULL,
    reqDat   BLOB  NOT NULL,
    rspDat   BLOB  NULL,
    rspText  TEXT  NULL, 
    rspTextExtra TEXT NULL,   
    rspFiles BLOB  NULL, 
    rspDatId TEXT  NULL,
    rspAt    TEXT  NULL,
    rspKind  TEXT  NULL,
    rspError TEXT  NULL,
    rspTask  TEXT  NULL
  );
  ''',
  'CREATE INDEX IF NOT EXISTS idx_talking_reqAt    ON _talking_(reqAt);',
  'CREATE INDEX IF NOT EXISTS idx_talking_reqDatId ON _talking_(reqDatId);',
  'CREATE INDEX IF NOT EXISTS idx_talking_rspDatId ON _talking_(rspDatId);',
  '''
  CREATE TABLE IF NOT EXISTS _uploaded_ (
    name            TEXT PRIMARY KEY,
    displayName     TEXT NULL,
    mimeType        TEXT NOT NULL,
    sizeBytes       INT  NULL,
    createTime      TEXT NOT NULL,
    updateTime      TEXT NOT NULL,    
    expirationTime  TEXT NOT NULL,
    sha256Hash      TEXT NULL,
    uri             TEXT NOT NULL,
    downloadUri     TEXT NULL,
    state           TEXT NOT NULL,
    source          TEXT NULL,
    error           TEXT NULL,
    videoMetadata   TEXT NULL,
    localUri        TEXT NOT NULL,
    localKind       TEXT NOT NULL
  );
  ''',
  'CREATE INDEX IF NOT EXISTS idx_uploaded_expirationTime   ON _uploaded_(expirationTime);',
  'CREATE INDEX IF NOT EXISTS idx_uploaded_state            ON _uploaded_(state);',
  'CREATE INDEX IF NOT EXISTS idx_uploaded_localKind        ON _uploaded_(localKind);',
  '''
  CREATE TABLE IF NOT EXISTS _mcpc_ (
    name            TEXT PRIMARY KEY,
    url             TEXT NOT NULL,
    authn           TEXT NULL,
    enabled         BOOL NOT NULL DEFAULT FALSE,
    prefix          TEXT NULL,
    allowedMode     TEXT NULL,
    allowedTools    TEXT NULL,
    headers         BLOB NULL
  );
  ''',
  '''
  CREATE TABLE IF NOT EXISTS _task_ (
    kind            TEXT NOT NULL DEFAULT '',
    name            TEXT PRIMARY KEY,
    stopped         BOOL NOT NULL DEFAULT FALSE,
    intervalMicroseconds  INT NOT NULL DEFAULT 300000000,
    lastSuccessTime TEXT NOT NULL DEFAULT '',
    intervalDescription TEXT NULL,
    description     TEXT NULL,
    results         BLOB NULL   
  );
  ''',
];

final List<String> upgSqls = [''];
