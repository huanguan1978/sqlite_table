part of '../../sqlite_table.dart';

/// Repository for managing MCP server configurations in the `_mcpc_` table.
class McpRepository extends TableRepository<McpEntity> {
  McpRepository(
    DbHandler dbh, {
    String tableName = '_mcpc_',
    String pkColumn = McpEntity.cName,
  }) : super(
         TableModel<McpEntity>(
           dbh,
           tableName: tableName,
           pkColumn: pkColumn,
           fromMap: McpEntity.fromMap,
           toMap: (entity) => entity.toMap(),
         ),
       );

  /// Returns all enabled MCP configurations.
  List<McpEntity> findEnabled() =>
      findAll(column: McpEntity.cEnabled, value: 1);

  /// Updates the enabled state of an MCP configuration by [name].
  int setEnabled(String name, bool enabled) => dbh.execute(
    'UPDATE ${table.tableName} SET ${McpEntity.cEnabled} = ? WHERE ${McpEntity.cName} = ?',
    [enabled ? 1 : 0, name],
  );
}
