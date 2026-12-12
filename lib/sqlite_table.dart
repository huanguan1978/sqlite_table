/// A lightweight, synchronous single-table SQLite toolkit and repository abstraction.
library;

import 'dart:collection';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:logging/logging.dart';
import 'package:sqlite3/sqlite3.dart';

part 'src/table/table_handle.dart';
part 'src/table/table_entity.dart';
part 'src/table/table_model.dart';
part 'src/table/table_repository.dart';

part 'src/helper/table_init_sqls.dart';
part 'src/helper/kvstore_entity.dart';
part 'src/helper/kvstore_repository.dart';
part 'src/helper/talking_entity.dart';
part 'src/helper/talking_repository.dart';
part 'src/helper/uploaded_entity.dart';
part 'src/helper/uploaded_repository.dart';
part 'src/helper/mcp_entity.dart';
part 'src/helper/mcp_repository.dart';
part 'src/helper/task_entity.dart';
part 'src/helper/task_repository.dart';
part 'src/helper/uri_mime_pairs.dart';

part 'src/utils/settings.dart';
part 'src/utils/kvstore_settings_storage.dart';
part 'src/utils/http_auth.dart';
part 'src/utils/http_proxy.dart';
part 'src/utils/announcement.dart';
