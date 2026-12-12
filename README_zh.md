# sqlite_table

[English](README.md) | 简体中文

`sqlite_table` 是一个基于 [`sqlite3`](https://pub.dev/packages/sqlite3) 的轻量级、同步数据持久化工具包。

它面向 Dart、Flutter 以及以 Dart 贯通前后端的应用，将数据持久化组织为两条可复用路线：

- 键值存储：快速保存配置、授权、代理和公告等独立状态
- 多字段表存储：通过 `Entity / Model / Repository` 组织业务表

使用 SQLite 后端时，两条路线都可以利用 prepared statement 和底层 SQL 能力；使用同一个 `DbHandler` 时，还可以共享连接和事务。这个包不是重型 ORM：`TableModel` 与 `TableRepository` 提供通用数据操作 API，开发者可以按需在具体 Repository 中编写自己的业务 API。

## 设计初衷

当一个 Dart 系统需要处理配置、本地状态、授权、日志、附件和任务数据时，重复出现的是：

- 怎样避免每张表重复编写相同的 CRUD
- 怎样减少样板代码，同时不牺牲底层 SQL 的灵活性
- 怎样让数据对象、数据库映射和业务规则各自保持简单
- 怎样让数据处理顺序明确、可靠且容易维护

`sqlite_table` 是在真实系统开发过程中，从这些反复出现的需求中逐步提炼出的通用方案。它不是为了展示分层而预先设计的概念模型，而是从授权、配置、代理、公告、任务、附件和请求记录等实际业务中抽取出来的稳定模式。

这套模式也应用在作者的 Gai 应用中。Gai 前后端均采用 Dart，并使用类似的数据层处理本地配置、提示词、生成内容、计划任务和请求日志。Gai 只是这套通用架构的实际应用之一，具体介绍可参考 [Gai Documentation](https://webpath.iche2.com/gaidoc/en/)。

## 设计路线与术语

为便于不同语言的读者讨论同一概念，**本包文档以英文术语作为统一命名**，并提供中文对照。以下是本包的文档约定，并非都属于行业标准术语。

### NoSQL 风格：键值存储

| 中文术语 | 英文统一术语 | 作用与示例 |
|---|---|---|
| 键值数据类型 | Key-value data type | 描述要按键保存的数据，如 `LocaleSettings` |
| 键值编解码器 | Key-value codec | 在数据类型与 JSON 之间转换，如 `LocaleSettingsCodec` |
| 键值存储库 | Key-value repository | 按键管理数据的存取，如 `KVStoreRepository`、`LocaleSettingsRepository` |

### SQL 风格：多字段表存储（Multi-column table storage）

| 中文术语 | 英文统一术语 | 作用与示例 |
|---|---|---|
| 数据实体 | Data entity | 表示表中的一行数据，负责对象与列的映射，如 `UserEntity` |
| 数据存储库 | Data repository | 组织表的数据访问，如 `UserRepository` |

### 两条路线共用的术语

| 中文术语 | 英文统一术语 | 含义 |
|---|---|---|
| 存储库 | Repository | 组织数据访问的代码组件，可按需添加业务方法；它不是数据库本身 |
| 通用数据操作 API | General-purpose data operation API | 包中封装的常用数据操作，如 `save`、`findById` |
| 业务 API | Business API | 开发者根据业务需求定义的方法，如 `findAdults` |

上述类名是示例，开发者可以根据自己的需求命名。`KVStoreRepository` 是内置的通用键值存储库；`LocaleSettingsRepository` 则是下文通过 `SettingsRepository` 和编解码器创建的类型化存储库。两种路线在使用 SQLite 后端时都以表存储数据，可以共用一个数据库；区别在于数据的组织和访问方式。

## 为什么强调同步 API

`sqlite3` 的核心 API 是同步的。对于本地数据库操作，不需要为了简单读取或写入，在调用链中传播 `Future` 和 `await`；调用者可直接获得查询结果或受影响的行数。

同步 API 让数据处理按照自上而下的顺序执行，读写、业务处理和事务提交的先后关系清楚可见，也更容易观察和排查：

```dart
dbh.transaction(() {
  dbh.execute('UPDATE users SET age = ? WHERE id = ?', [21, 'u1']);
  dbh.execute('DELETE FROM users WHERE id = ?', ['obsolete']);
});
```

要让这套处理方式同时保持良好性能，开发时还可以重点关注：

- 根据查询需求设计数据结构和索引
- 将大量写入放入批处理或事务
- 只读取当前业务需要的记录和字段
- 对大对象采用按 ID 或分页加载

这些选择都保留在可读的 Repository 和 SQL 流程中，便于开发者根据实际业务调整。

## 安装

```bash
dart pub add sqlite_table
```

## 30 秒快速开始

```dart
import 'package:sqlite_table/sqlite_table.dart';

void main() {
  final dbh = DbHandler.inMemory();
  dbh.initData(initSqls: initSqls);

  final store = KVStoreRepository(dbh);
  store.set('app:version', '1.0.0');
  print(store.get('app:version'));

  store.dispose();
  dbh.close();
}
```

`initSqls` 提供仓库内置组件所需的推荐 PRAGMA 和表结构。生产项目也可以只传入自己的建表、索引和迁移 SQL。

需要持久化到磁盘时，将 `inMemory` 替换为 `open`：

```dart
final dbh = DbHandler.open('path/to/app.sqlite');
```

连接初始化、PRAGMA 和自建表结构将在后面的章节介绍。

## 键值存储

`KVStoreRepository` 提供 NoSQL 风格的键值 API：

```dart
final store = KVStoreRepository(dbh);

store.set('user:1001', {'name': 'Alice', 'role': 'admin'});

final user = store.get('user:1001');
final exists = store.has('user:1001');
store.del('user:1001');
```

基本操作：

- `set(key, value)`：插入或替换
- `get(key)`：读取并 JSON 解码
- `getAs<T>(key, mapper)`：转换为类型化对象
- `has(key)`：判断键是否存在
- `del(key)`：删除键

`key` 是 SQLite 主键并使用 B-Tree 存储。`keys()` 可以直接遍历主键；`globKeys('user:*')` 还可利用固定前缀进行高性能范围查询。

需要更灵活的匹配时，可使用 `likeKeys` 或 `regexKeys`：

```dart
final userKeys = store.globKeys('user:*');
final imageKeys = store.likeKeys('%.image%');
final numbered = store.regexKeys(r'^user:\d+$');
```

### 学习内置键值存储库（Repository）

包中提供的 `TrialAuthRepository`、`ProAuthRepository`、`HttpProxyRepository` 和 `AnnouncementRepository` 都是面向客户端应用场景的实用封装。它们共享可复用的设置存储设计，并展示了如何基于键值存储组织不同业务。

例如：

- `TrialAuthRepository` 将试用授权保存为一个类型化设置
- `ProAuthRepository` 管理付费授权状态
- `HttpProxyRepository` 管理代理地址、启停状态和多节点隔离
- `AnnouncementRepository` 管理公告内容、公告 ID 和免打扰周期

这些组件既可以直接使用，也适合作为自定义键值存储库的设计参考。使用 SQLite 后端时，从存储库到后端的组合关系为：`具体 Repository → SettingsRepository<T> → KVStoreSettingsStorage → KVStoreRepository`。其中，`SettingsRepository<T>` 通过 `SettingsStorage` 接口使用存储后端。

学习时可以关注：

- 如何划分业务 key
- 如何通过 `id` 隔离用户、设备或任务
- 如何通过 `prefix` 隔离产品模块和运行环境
- 如何用 `SettingsCodec<T>` 封装序列化
- 如何将登录、启用、更新、免打扰等业务动作放入 Repository

如果项目已经使用 SQLite 持久化业务数据，也可以继续复用同一份数据库完成键值存储。这样可以减少额外引入一个 NoSQL 风格的第三方包，同时降低新依赖的学习和维护成本。初始化、备份、事务、迁移和数据清理也能采用统一的 SQLite 工具与流程，减少跨平台适配时需要维护的存储实现，提高代码的可维护性和可移植性。

## 定义自己的类型化键值存储库（Repository）

下面先沿着最短路径，使用现有 SQLite 后端建立一个语言设置 Repository。

### 1. 定义键值数据类型和编解码器

```dart
import 'dart:convert';

class LocaleSettings {
  const LocaleSettings({
    required this.compactMode,
    required this.languageCode,
  });

  final bool compactMode;
  final String languageCode;
}

class LocaleSettingsCodec extends SettingsCodec<LocaleSettings> {
  @override
  LocaleSettings fromJson(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return LocaleSettings(
      compactMode: map['compactMode'] as bool? ?? false,
      languageCode: map['languageCode'] as String? ?? 'zh-CN',
    );
  }

  @override
  String toJson(LocaleSettings value) {
    return jsonEncode({
      'compactMode': value.compactMode,
      'languageCode': value.languageCode,
    });
  }

  @override
  LocaleSettings get defaultValue => const LocaleSettings(
    compactMode: false,
    languageCode: 'zh-CN',
  );
}
```

### 2. 创建自定义键值存储库（Repository）

`SettingsRepository` 需要两个实现 `EventKey` 和 `ListenerKey` 的类型参数。初始阶段只需将它们作为类型占位声明；无需注册、注入或使用监听器：

```dart
class LocaleEventKey implements EventKey {
  const LocaleEventKey(this.id);

  @override
  final String id;
}

class LocaleListenerKey implements ListenerKey {
  const LocaleListenerKey(this.id);

  @override
  final String id;
}
```

随后建立具体 Repository：

```dart
class LocaleSettingsRepository extends SettingsRepository<
  LocaleSettings,
  LocaleEventKey,
  LocaleListenerKey
> {
  LocaleSettingsRepository(SettingsStorage storage)
      : super(
          storage: storage,
          codec: LocaleSettingsCodec(),
          key: 'locale_settings',
        );
}
```

### 3. 使用 SQLite 键值后端

```dart
final kv = KVStoreRepository(dbh);
final storage = KVStoreSettingsStorage(kv);
final repository = LocaleSettingsRepository(storage);

await repository.saveSettings(
  const LocaleSettings(
    compactMode: true,
    languageCode: 'zh-CN',
  ),
);

final settings = repository.loadSettings();
```

至此，一个类型化键值 Repository 已经可用。字段类型、默认值、序列化方式和业务 key 都集中在自己的代码中，不需要在调用处重复处理 JSON。

### 使用其他存储后端（可选）

`SettingsRepository` 只依赖 `SettingsStorage` 接口，因此 SQLite 不是唯一选择：

```text
SettingsRepository<T> → SettingsStorage
                          ├─ KVStoreSettingsStorage
                          ├─ shared_preferences 适配器
                          └─ 文件或其他自定义后端
```

Flutter 客户端也可以为常用的 `shared_preferences` 包实现适配器。只要后端实现相同接口，具体业务 Repository 无需随存储方式改变。

> `SettingsStorage` 的写入接口使用 `Future<bool>`，以兼容同步和异步后端。使用 `KVStoreSettingsStorage` 时，底层仍由同步 SQLite 操作完成。

### 通知监听器（可选）

`SettingsRepository` 面向“外部主动调用 Repository”的使用方向。每个具体 Repository 可以拥有自己的业务动作、数据状态和通知类型，而不需要引入跨 Repository 的全局事件系统：

```text
UI / 用户操作
      ↓
具体 Repository 的业务方法
      ↓
校验、合并并持久化
      ↓
该 Repository 的业务通知
      ↓
UI、日志、统计或其他组件
```

这种设计把用户动作放在具体 Repository 中，而不是扩大通用层：

- 输入由 UI、HTTP 回调或其他模块调用 Repository 的公开方法触发
- 每个 Repository 只处理自己的动作，例如 `change`、`login`、`mute`
- Repository 负责合并、校验和持久化，通用层不需要理解领域规则
- 保存成功后，Repository 再决定是否通知其他组件

例如，`LocaleSettingsRepository` 只发布语言设置事件，`HttpAuthRepository` 发布登录与退出事件，`AnnouncementRepository` 发布更新与免打扰事件。它们可以共享存储或数据库，但通知类型、监听者和业务动作彼此独立。

在前面的 `LocaleSettingsRepository` 中增加一个业务方法：

```dart
class LocaleSettingsRepository extends SettingsRepository<
  LocaleSettings,
  LocaleEventKey,
  LocaleListenerKey
> {
  LocaleSettingsRepository(SettingsStorage storage)
      : super(
          storage: storage,
          codec: LocaleSettingsCodec(),
          key: 'locale_settings',
        );

  static const changed = LocaleEventKey('changed');

  Future<bool> change(LocaleSettings settings) async {
    final saved = await saveSettings(settings);
    if (saved) {
      dispatch(changed, settings);
    }
    return saved;
  }
}
```

其他组件先注册监听器，再通过 Repository 修改数据：

```dart
final disposeLocaleUi = repository.listeners.add(
  LocaleSettingsRepository.changed,
  const LocaleListenerKey('_01_locale_ui'),
  (settings) {
    updateLocaleUi(settings);
  },
);

final saved = await repository.change(
  const LocaleSettings(
    compactMode: true,
    languageCode: 'zh-CN',
  ),
);
```

不传入 `listeners` 时，`SettingsRepository` 会使用默认的 `NamedListeners`；不注册监听器也不会影响设置的保存和读取。

这样，调用 `repository.change(...)` 修改设置后，已注册的组件会立即收到新值。当组件不再需要监听时，调用 `disposeLocaleUi()` 即可停止接收通知。

这里的边界是：Repository 不需要知道动作来自按钮、快捷键还是网络回调；监听者也不需要知道数据如何合并和保存。因此新增动作或监听者时，只需修改对应 Repository 和注册方，不必改动通用层或其他 Repository。

`Listeners` 不是底层存储的自动观察器，不会捕获其他代码对 `SettingsStorage` 或 `KVStoreRepository` 的直接修改。需要触发通知时，应通过具体 Repository 的业务方法进入，使校验、保存和通知保持在同一条业务路径中。

## 多字段表存储的核心架构

```text
具体 Repository → TableRepository<T> → TableModel<T> → DbHandler → sqlite3
```

`TableEntity` 位于数据对象这一侧，负责将一行记录转换为 `Map`。各层职责如下：

| 组件 | 职责 |
|---|---|
| `TableEntity` | 数据结构和列映射 |
| `TableModel<T>` | 将数据库、表名、主键和实体映射组成单表模型 |
| `TableRepository<T>` | 提供通用 CRUD 和业务扩展点 |
| 具体 Repository | 提供领域查询和业务规则 |
| `DbHandler` | 执行 SQL、管理事务和数据库连接 |

这是一套渐进式结构：基础操作由通用层提供，业务意义由具体 Repository 补充。应用不必先实现所有层次。

## 建立自己的多字段表

下面从一个最小 `users` 表开始，展示如何使用完整的数据表模式。

### 1. 定义数据实体（Entity）

```dart
class UserEntity extends TableEntity {
  static const cId = 'id';
  static const cName = 'name';
  static const cAge = 'age';

  UserEntity({
    required this.id,
    required this.name,
    required this.age,
  });

  final String id;
  final String name;
  final int age;

  factory UserEntity.fromMap(Map<String, dynamic> map) => UserEntity(
    id: map[cId] as String,
    name: map[cName] as String,
    age: (map[cAge] as num).toInt(),
  );

  @override
  Map<String, dynamic> toMap() => {
    cId: id,
    cName: name,
    cAge: age,
  };
}
```

将数据库列名定义为 `static const`，可以获得 IDE 补全和重构支持，并避免在不同 SQL 与映射代码中重复拼写字符串。

### 2. 创建表

```dart
const createUsersSql = '''
CREATE TABLE IF NOT EXISTS users (
  id   TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  age  INTEGER NOT NULL
);
''';

dbh.initData(initSqls: [createUsersSql]);
```

生产项目应将建表与后续迁移 SQL 纳入统一的版本管理流程。

### 3. 创建数据存储库（Repository）

```dart
class UserRepository extends TableRepository<UserEntity> {
  UserRepository(DbHandler dbh)
      : super(
          TableModel<UserEntity>(
            dbh,
            tableName: 'users',
            pkColumn: UserEntity.cId,
            fromMap: UserEntity.fromMap,
            toMap: (entity) => entity.toMap(),
          ),
        );
}
```

此时已经可以使用通用 CRUD：

```dart
final userRepository = UserRepository(dbh);

userRepository.save(
  UserEntity(id: 'u1', name: 'Alice', age: 20),
);

final alice = userRepository.findById('u1');
final exists = userRepository.exists(UserEntity.cName, 'Alice');

final adults = userRepository.findAll(
  column: UserEntity.cAge,
  value: 18,
  operator: '>=',
  orderBy: '${UserEntity.cAge} ASC',
  limit: 20,
);
```

至此，具体 Repository 可以直接调用的单表能力包括：

| 类型 | 方法 |
|---|---|
| 判断 | `exists`、`existsById` |
| 单条查询 | `findOne`、`findById` |
| 列表查询 | `findAll`、`findIn`、`findWhere` |
| 主键筛选 | `findIds` |
| 保存 | `save`、`upsert`、`insertId`、`insertReturning` |
| 删除 | `deleteAll`、`deleteById`、`deleteIn` |
| 资源管理 | `dispose` |

查询条件、NULL、分页、冲突策略和大对象按需加载等进阶用法见“查询与性能”。

### 4. 添加业务 API

业务语义应留在具体 Repository 中，而不是继续扩展通用基类：

```dart
class UserRepository extends TableRepository<UserEntity> {
  UserRepository(DbHandler dbh)
      : super(
          TableModel<UserEntity>(
            dbh,
            tableName: 'users',
            pkColumn: UserEntity.cId,
            fromMap: UserEntity.fromMap,
            toMap: (entity) => entity.toMap(),
          ),
        );

  List<UserEntity> findAdults({int? limit}) {
    return findAll(
      column: UserEntity.cAge,
      value: 18,
      operator: '>=',
      orderBy: '${UserEntity.cAge} ASC',
      limit: limit,
    );
  }
}
```

调用方只需要表达业务意图：

```dart
final adults = userRepository.findAdults(limit: 100);
```

## 学习内置数据存储库（Repository）

当记录具有明确字段、字段关系或独立生命周期时，可以建立多字段表。以下内置 Repository 来自真实业务，既可复用，也可作为建立自有数据表的参考。

| 参考 Repository | 可以学习 |
|---|---|
| `TalkingRepository` | 多字段映射、对话链查询、链式删除，以及递归 CTE 和轻量字段更新如何保留在具体 Repository |
| `UploadedRepository` | 状态与时间字段如何转化为过期查询、错误查询和清理动作 |
| `TaskRepository` | 运行状态、字段级更新、JSON 历史数据和周期清理如何组合 |

### 内置实现的复用与参考

如果内置表结构与业务刚好相近，可以直接复用；如果业务字段、状态或生命周期不同，更推荐将相关 `Entity`、建表 SQL 和 Repository 源码复制到自己的项目中，再按实际需求修改。它们是已经验证的设计参考，不要求所有开发者围绕作者的业务模型进行定制或提交回官方仓库。

## 数据存储库（Repository）应该包含什么

Repository 让调用方直接使用通用数据操作 API，并可按需添加表达业务意图的方法，避免调用方重复处理字段和 SQL。

### 最小推荐路径

1. 先使用前面列出的基础 CRUD。
2. 有具体业务需求时，再添加查询或操作方法，例如 `findAdults()`、状态切换和清理方法。
3. 不要为了结构完整而预先创建尚未使用的方法。

### 什么时候进入进阶用法

当业务需要无法通过基础 CRUD 清晰表达的操作时，再把它们加入具体 Repository，例如：

- 多字段组合查询或递归查询
- 特定字段的批量更新
- 链式数据或关联数据清理
- JSON 历史记录的追加和裁剪
- 跨 Repository 的事务协作

这些内容仍属于具体业务，不必修改 `TableModel` 或 `TableRepository`。这样可以保持公共层稳定，让 Repository 随业务自然演进。

一个简单判断标准是：

- 只依赖单表结构和通用条件：优先使用内置 CRUD
- 已经具有业务名称和领域规则：放入具体 Repository
- 通用数据操作 API 不能清晰满足需求：可在具体 Repository 中使用 `DbHandler`

## 查询与性能

高频调用的固定查询会复用 prepared statement 缓存，改变的只是绑定参数，例如 `exists`、`findOne`、`existsById`、`findById`、`deleteById` 和 `upsert`。因此应尽量通过这些通用方法完成常规单表操作，而不是每次手写同一结构的 SQL。

`findAll`、`findIn`、`findWhere` 等动态查询会按调用条件生成 SQL，适合更灵活的筛选。较复杂的查询应先确认索引和结果规模，避免只因为 API 调用简单就一次读取大量数据。

### Upsert 冲突策略

```dart
userRepository.upsert(
  entity,
  conflict: UpsertMode.replace,
);
```

可选：

- `UpsertMode.replace`
- `UpsertMode.ignore`
- `UpsertMode.abort`

### NULL 查询

不要将 `NULL` 当作普通参数值直接比较。下面假设目标表包含 `deleted_at` 字段：

```dart
final active = userRepository.findAll(
  column: 'deleted_at',
  value: null,
  nullCondition: NullCondition.isNull,
);
```

也可以使用：

```dart
NullCondition.isNotNull
```

### 大对象与按需加载

如果表中包含图片、大段 JSON 或文本，避免先加载所有完整实体。可以：

1. 使用 `findIds` 筛选主键
2. 再通过 `findById` 或 `findIn` 分批读取
3. 或像 `TalkingRepository.loadFileSlims()` 一样只读取必要列

例如：

```dart
final ids = userRepository.findIds(
  where: '${UserEntity.cAge} >= ?',
  args: [18],
  orderBy: '${UserEntity.cName} ASC',
  limit: 100,
);
```

### 保存时是否需要返回数据

根据是否需要取回数据，以及期望的冲突处理方式，选择方法：

| 需求 | 方法 | 返回值 | 默认冲突策略 |
|---|---|---|---|
| 保存，不取回字段 | `save` | 受影响行数 | `replace` |
| 保存，并指定冲突策略 | `upsert` | 受影响行数 | `replace` |
| 插入并取回主键 | `insertId` | 主键值 | `abort` |
| 插入并取回字段 | `insertReturning` | 字段 Map | `abort` |

例如，不需要返回字段时，如果接受替换冲突记录，使用 `save`；需要其他冲突策略时，使用 `upsert`：

```dart
final affected = userRepository.save(
  UserEntity(id: 'u2', name: 'Bob', age: 25),
);

final ignoredOrInserted = userRepository.upsert(
  UserEntity(id: 'u3', name: 'Carol', age: 30),
  conflict: UpsertMode.ignore,
);
```

`replace` 使用 SQLite 的 `INSERT OR REPLACE`：发生唯一约束冲突时会删除冲突行并插入新行，而不是普通的更新。如果不希望替换，可指定 `UpsertMode.abort` 或 `UpsertMode.ignore`。

需要在插入时取回数据时：

```dart
// 只取回主键值；此处为字符串，也可以是数据库生成的整数 ID。
final id = userRepository.insertId(
  UserEntity(id: 'u4', name: 'Dave', age: 28),
);

// returning 省略、为 null 或空列表时返回所有列，可转换为实体。
final row = userRepository.insertReturning(
  UserEntity(id: 'u6', name: 'Frank', age: 32),
);
final savedUser = row == null ? null : UserEntity.fromMap(row);

// 表含有大文本或 BLOB 时，按需指定列，避免取回不需要的数据。
final fields = userRepository.insertReturning(
  UserEntity(id: 'u7', name: 'Grace', age: 29),
  returning: [UserEntity.cId, UserEntity.cName],
);
```

`insertId` 和 `insertReturning` 可通过 `conflict` 指定策略；使用 `UpsertMode.ignore` 且因冲突未插入时，返回 `null`。`insertReturning` 返回 `Map<String, dynamic>?`：当结果包含 `fromMap` 所需的全部列时，优先转换为实体，便于类型检查、IDE 补全和使用实体方法；只返回部分列时则直接使用 Map。

`returning` 中的列名会去除首尾空白，空白项会被丢弃；如果没有剩余列名，则返回所有列。对于自动分配的 `INTEGER PRIMARY KEY`，在 `toMap()` 中省略主键列或将其设为 `null`，即可取回生成的 ID；文本主键则取回实际插入的值。`insertReturning` 使用 SQLite 的 `RETURNING`，不缓存语句；返回列名会直接写入 SQL，应只传入可信列名。

### 参数绑定与 SQL 注入防护

所有来自用户、请求或外部系统的数据值，都应通过占位符 `?` 和参数列表传入，而不是拼接进 SQL：

```dart
userRepository.findWhere(
  where: '${UserEntity.cName} = ?',
  args: [name],
);
```

这条规则不只适用于写操作，查询、写入和删除都应遵循同样方式。字段值通过参数传递，列名则来自实体常量：

```dart
userRepository.findAll(
  column: UserEntity.cName,
  value: userInputName,
);
```

推荐正向用法很简单：

1. 表名、列名、排序和 `where` 结构由代码固定，优先使用 `Entity` 的列名常量。
2. 用户输入或外部数据只放在 `value` 或 `args` 中。
3. 如果需要复杂条件，仍使用 `?` 占位符并通过参数列表传入。

例如不要这样写：

```dart
userRepository.findWhere(
  where: "name = '$userInputName'",
  args: [],
);
```

把数据直接拼入 SQL 会形成 SQL 注入风险。新手优先使用 `exists`、`findOne`、`findAll` 和 `findWhere` 的参数形式；只有确实支持用户选择排序字段等情况时，才需要在业务代码中限制这些可选结构。

## 何时使用底层 SQL

建议优先组合已有的通用数据操作 API 完成单表操作：

```text
具体 Repository 的业务方法
              ↓
TableRepository / TableModel 通用数据操作 API
              ↓
确实无法清晰表达时，再使用 DbHandler
```

这些 API 是在实际项目操作中沉淀出来的常用集合，已经覆盖大部分单表查询、保存、删除和冲突处理需求，也能让字段映射、参数绑定和资源管理保持一致。

只有需要复杂 SQL、特殊数据库函数或字段级批量更新时，才使用 `DbHandler`：

```dart
dbh.execute(
  'UPDATE users SET age = ? WHERE id = ?',
  [21, 'u1'],
);

final rows = dbh.select(
  'SELECT id, name FROM users WHERE age >= ?',
  [18],
);
```

重复执行同一 SQL 结构时，可以使用 prepared statement：

```dart
final statement = dbh.prepare(
  'SELECT * FROM users WHERE id = ?',
);

try {
  final rows = statement.select(['u1']);
  // 处理结果
} finally {
  statement.close();
}
```

`DbHandler.rawDb` 是更底层的 `sqlite3.Database` 访问入口，只用于 `DbHandler` 已有 API 无法表达的特殊场景。

## 事务

当多个写入操作必须同时成功或同时失败时，使用事务保证数据处理的完整性：

```dart
dbh.transaction(() {
  userRepository.save(
    UserEntity(id: 'u2', name: 'Bob', age: 25),
  );

  dbh.execute(
    'INSERT INTO audit_log (action, entity_id) VALUES (?, ?)',
    ['user_created', 'u2'],
  );
});
```

如果回调正常结束，事务提交；如果回调抛出异常，事务回滚并继续抛出异常。

事务可以跨越 Repository 和底层 SQL，但参与操作必须使用同一个数据库连接。

## Repository 与连接的资源管理

Repository 可能持有缓存的 prepared statement。数据访问完成后应释放资源：

```dart
userRepository.dispose();
dbh.close();
```

多个 Repository 可以共享同一个 `DbHandler`。这种情况下，应先释放所有 Repository，再关闭数据库连接：

```dart
userRepository.dispose();
store.dispose();
dbh.close();
```

不要在任意一个 Repository 使用完后关闭其他组件仍在使用的共享连接。

## 适用场景

`sqlite_table` 适合需要轻量、透明数据访问层的场景：

- Dart/Flutter 客户端的配置、授权、任务和日志
- Dart 服务端或桌面应用中的本地 SQLite 数据
- 希望调用简单 API，又能在必要时编写 Repository 和 SQL 的项目
- 需要明确数据处理顺序、事务和查询性能的应用
- 采用单表数据模型，或少量关联查询即可满足业务需求的系统

这些场景中，常规操作可以先使用封装好的 API；涉及业务规则、复杂查询或多个写入步骤时，再在具体 Repository 和事务中明确表达。

## 安全与数据生命周期

数据持久化首先负责可靠地保存、读取和组织数据。数据是否敏感、保留多长时间以及哪些字段需要处理，应由应用根据业务要求主动设计。建议在保存请求日志、授权或用户数据前明确：

- Token、密码和敏感内容是否需要加密
- 是否在写入前脱敏
- 数据保留期限
- 定期清理策略
- 附件与数据库记录的同步删除
- 多用户数据的 key、表或数据库隔离
- 备份与恢复方式

例如，`TalkingRepository` 可以组织和查询请求记录；开发者则需要在业务层决定保存内容、加密或脱敏方式，以及过期数据的清理规则。

## 常见问题

### 为什么不是完整 ORM？

这个包的目标是减少通用单表样板代码，同时保持 SQL、事务和数据结构透明。业务关系越复杂，显式 Repository 通常越容易理解和维护。

### 如何选择键值存储和多字段表存储？

键值模型的设计起点是 Dart 中常见的 `Map<String, dynamic>` 和 JSON 数据结构：只要值可以进行 JSON 序列化，就能通过一个 key 保存和读取。

因此，适合键值模型的情况包括：

- 配置、授权状态等可以作为一个完整 JSON 值处理的数据
- 主要按 key 读取
- 不需要按 JSON 内部字段建立索引或复杂查询

适合多字段表的情况：

- 不同字段具有独立查询意义
- 需要多个索引或排序条件
- 存在复杂关系或链式数据
- 数据体积大，需要只读取部分字段

## 从符合业务需求的路线开始

根据当前最常见的读取方式选择即可：

- **NoSQL 风格（键值存储）**：通过一个名称读取整份数据时使用，适合主题、语言、授权状态、代理配置和偶尔读取的接口缓存等场景。可以从 `KVStoreRepository` 或内置设置类 Repository 开始。
- **SQL 风格（多字段表存储）**：需要按字段查询、排序或更新时使用，适合用户属性、任务状态、文件过期时间，以及历史、失败记录和时间范围查询等场景。可以从 `TableEntity`、`TableModel` 和自己的业务 Repository 开始。

使用 SQLite 后端时，两种风格可以使用同一个数据库；使用同一个 `DbHandler` 时，还可以共享连接和事务，不需要引入两套数据库。

先实现当前需求即可；当业务需要变化时，再调整数据模型或扩展 Repository。

## AI Agent 集成

确定了要处理的数据后，你也可以使用随包提供的 AI Agent Skill `sqlite-table-storage`，让 Agent 协助你选择存储路线、确认数据结构，并生成所需代码。

你可以提供已经确定的 JSON 结构或建表 SQL，也可以先描述需求，让 Agent 协助梳理。**存储路线和数据结构由你最终确认**；生成后，Agent 还会介绍存储库已有的通用数据操作 API。

想进一步了解开发者与 Agent 如何分工、数据结构如何确认，以及两条路线的实现与验证细节，可以阅读[中文版 Skill 文档](skills/sqlite-table-storage/SKILL_zh.md)。

### 为 VS Code Copilot 安装

在依赖了 `sqlite_table` 的 Dart 或 Flutter 项目根目录运行：

```bash
dart pub get
dart run skills@ get -p sqlite_table --agent copilot
```

在出现的选择列表中选择：

```text
sqlite-table-storage
```

安装完成后，Skill 会放入项目的 `.github/skills/` 目录。仅添加依赖或运行 `dart pub get` 不会自动安装 Skill。

可以新建一个 Copilot Chat 会话，然后描述你的需求，例如：

> 使用 `sqlite-table-storage` 帮我设计语言设置的存储方式。先和我确认数据结构，再生成代码。

Agent 也可能根据任务自动选择合适的 Skill；是否自动调用取决于所使用的工具和会话。

### 其他 AI 编程助手

`skills` 工具还支持其他 AI 编程助手。例如，为 Antigravity 安装：

```bash
dart run skills@ get -p sqlite_table --agent antigravity
```

不同助手使用的项目级 Skill 目录可能不同。可以通过以下命令查看当前工具版本支持的选项：

```bash
dart run skills@ get --help
```

更多安装选项请参考 [`skills` 工具文档](https://pub.dev/packages/skills)。
