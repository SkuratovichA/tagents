## MODIFIED Requirements

### Requirement: Columns can be hidden with ctrl-w
`ctrl-w` SHALL open a picker with one line per column — `badge`, `ctx`, `cost`, `model`, `acct`, `loc`, `detail` — each showing `[x]` when shown and `[ ]` when hidden. `enter` SHALL toggle the column under the cursor, flip the checkmark in place and reload the list behind; the picker SHALL stay open with the cursor where it was, and `esc` closes it. Hiding a column gives its width to the detail and reorders nothing; hiding `detail` gives its room to the name.

#### Scenario: Toggle twice
- **WHEN** the user presses `enter` on `cost` in the picker twice
- **THEN** the first press hides it (its row reads `[ ] cost`) and the second shows it again

#### Scenario: Picker stays open
- **WHEN** the user presses `enter` on a column
- **THEN** the picker is still on screen with the checkmark flipped and the cursor on the same row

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
`detail` SHALL be a column of the `ctrl-w` dialog, last in it and shown by default. Hidden, it hides the whole cell: the tool or prompt text, the subagent prefix, the directory prefix and the hint of a closed row. The other columns SHALL be let in as if it needed nothing, and the name SHALL take the room, a nested row paying its extra tee out of its name.

#### Scenario: A hidden detail
- **WHEN** the user hides `detail`
- **THEN** no row shows what its chat is doing, and a long name is spelled out where the detail had cut it
