## Why

A working row says `Read ✓` between two tool calls, which is most of a turn: the finished call drops its argument. Someone who runs a dozen chats reads the list to see what each one is doing, and a bare tool name, an absolute path cut off at its file name or an `mcp__server__tool` name cut at the server does not tell them.

## What Changes

- A `PostToolUse` stores `<Tool> ✓ <argument>`, the argument `PreToolUse` shows, and exactly `<Tool> ✓` when the call had none. The hook's notion of a finished call follows: the mark right after the first word.
- A path argument (`file_path`, `path`) is stored relative to the chat's working directory, else with `~` for the home directory, else whole.
- The list draws an MCP tool under its own name: `mcp__server__tool` is drawn `tool`. The record keeps the full name.
- `detail` is a column of the `ctrl-w` dialog, shown by default; hidden, its room goes to the name.

## Impact

- Specs: MODIFIED `Detail text of each event` in `agent-state`; ADDED requirements in `agent-state` and `dashboard-list`.
- Code: `hooks/tmux-agent-state.sh`, `lib/tagents/list.sh`, `lib/tagents/columns.sh`.
- Tests: `tests/events.sh` (A1-A7), `tests/ui.sh` (L1-L4).
- Docs: `docs/guide/dashboard.md`, `CHANGELOG.md`.
