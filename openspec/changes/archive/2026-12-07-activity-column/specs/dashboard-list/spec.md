## ADDED Requirements

### Requirement: An MCP tool is drawn under its own name
When the first word of a row's detail is `mcp__<server>__<tool>`, the list SHALL draw `<tool>` in its place and keep the rest of the detail; the record keeps the full name. A first word that only starts with `mcp__` and has no server and tool part SHALL be drawn as stored.

#### Scenario: A finished MCP call
- **WHEN** a row's detail is `mcp__plugin_tagents_knowledge__knowledge_search ✓`
- **THEN** the row says `knowledge_search ✓`

#### Scenario: Not a tool name
- **WHEN** a row's detail is `mcp__broken ✓`
- **THEN** the row says `mcp__broken ✓`

### Requirement: The detail can be hidden
`detail` SHALL be a column of the `ctrl-w` dialog, last in it and shown by default. While it is hidden the row SHALL carry none of the detail text, the other columns SHALL be let in as if the detail needed nothing, and the name SHALL take the room.

#### Scenario: A hidden detail
- **WHEN** the user hides `detail`
- **THEN** no row shows what its chat is doing, and a long name is spelled out where the detail had cut it
