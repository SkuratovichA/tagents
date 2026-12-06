## Why

A project has a main chat and nothing else: the person is the only one who can start a second chat in its session, and nothing records which chat started which. A main chat that can start leads, and a lead that can start workers, turns one session into a tree the list can draw and `close` can take apart.

## What Changes

- `tagents spawn --role lead|worker --title <text> --brief <file> [--dir <dir>] [--model <alias>]` opens a detached window in the project's session and prints the address, the pane and where it is. A main chat may start a lead or a worker, a lead a worker, nobody else.
- `tagents close <address> [--force]` ends a chat and every running chat under it, deepest first.
- A chat started this way has `TA_PARENT` and `TA_TITLE` in its environment, its brief is copied under the state directory with a footer, and its first prompt tells it to read that copy. A restart and a resurrect set the same values again.
- The tree file has a fifth field, the title.
- The list draws a lead under main with `◇` and a worker under its lead, named by the title unless a label was typed; a chat whose parent is not running moves up one level.
- `[projects] worker_model` (`sonnet`) is the model a worker starts on.

## Impact

- Specs: ADDED requirements in `projects`, `chat-launch`, `agent-state`, `dashboard-list`, `configuration` and `cli-dispatch`.
- Code: `lib/tagents/projects.sh`, `launch.sh`, `accounts.sh`, `state.sh`, `list.sh`, the entry script, `hooks/tmux-agent-state.sh`.
- Tests: `tests/launch.sh` (S1-S7), `tests/events.sh` (E5, E6), `tests/window-rows.sh` (N1-N6), `tests/forks.sh`, `tests/config.sh`, `tests/resurrect.sh` (R2).
- Docs: `docs/guide/projects.md`, `config.example.toml`, `CHANGELOG.md`, the manual in the entry script.
