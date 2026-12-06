## MODIFIED Requirements

### Requirement: The okb plugin registers the knowledge MCP server
The manifest of the `okb` plugin SHALL register an MCP server `knowledge`, started as the command `sh` with the argument `${CLAUDE_PLUGIN_ROOT}/scripts/okb-mcp`. Its tools are the four of the `knowledge` capability. A server of the same kind registered by hand with `claude mcp add` SHALL be removed, or the tools appear twice. The `tagents` plugin registers the other server, `tagents`.

#### Scenario: Registered by the manifest
- **WHEN** the plugin is installed and a session starts
- **THEN** a `knowledge` MCP server is started with `sh ${CLAUDE_PLUGIN_ROOT}/scripts/okb-mcp`

#### Scenario: Registered twice
- **WHEN** a hand-made registration of the same server exists as well
- **THEN** its tools appear twice

### Requirement: The server entry falls back to a server of its own
The script `plugins/okb/scripts/okb-mcp` SHALL join the session to the shared server of the `knowledge` capability. When `okb join` exits 0 on empty input it SHALL replace itself with `okb join`. After any other code it SHALL go on to `okb serve` and, when that prints an existing socket and `nc` is available, replace itself with `nc -U` on it, and else run `okb mcp`.

#### Scenario: The native program is installed
- **WHEN** `okb join` exits 0 on empty input
- **THEN** the process the session started is `okb join`, nothing is written to standard error, and no `nc` runs

#### Scenario: Shared server available
- **WHEN** `join` exits 69 or 2, `okb serve` prints an existing socket and `nc` is on `PATH`
- **THEN** the process the session started is `nc -U` on that socket, and nothing is written to standard error

#### Scenario: No shared server
- **WHEN** `join` exits 69 or 2 and `serve` fails or there is no `nc`
- **THEN** the session gets `okb mcp`, and nothing is written to standard error

### Requirement: The launcher lives in the plugin
The launcher the `okb` manifest starts SHALL be the script `scripts/okb-mcp` inside `plugins/okb`, so that it is shipped with that plugin, and the plugin SHALL have no `bin/` folder. The digest of the plugin SHALL cover the launcher.

#### Scenario: The manifest names the launcher
- **WHEN** `plugins/okb/.claude-plugin/plugin.json` is read
- **THEN** the `knowledge` server runs `sh ${CLAUDE_PLUGIN_ROOT}/scripts/okb-mcp` and the file exists (`packages/contract` tests)

#### Scenario: The validator reads the plugin
- **WHEN** `claude plugin validate plugins/okb --strict` runs
- **THEN** it exits 0, because no file sits in a `bin/` folder


### Requirement: okb is a plugin of its own and tagents depends on it
The marketplace SHALL list a second plugin `okb`, whose manifest is `plugins/okb/.claude-plugin/plugin.json` and which registers the MCP server `knowledge` through `plugins/okb/scripts/okb-mcp`. The `tagents` plugin SHALL declare `"dependencies": ["okb"]` with no version range and register the MCP server `tagents` only. `claude plugin validate --strict` SHALL accept both manifests. 

#### Scenario: One install brings both
- **WHEN** `claude plugin install tagents@tagents` runs
- **THEN** the `okb` plugin is installed as well and the tools `mcp__plugin_okb_knowledge__knowledge_search`, `knowledge_get`, `knowledge_list` and `knowledge_usage` exist (CI `claude plugin validate`, `tests/knowledge-launcher.sh`)

#### Scenario: The okb plugin alone
- **WHEN** only `okb@tagents` is installed
- **THEN** the knowledge tools work and no tagents tool exists
