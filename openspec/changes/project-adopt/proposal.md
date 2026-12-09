## Why

A project could only be made fresh: `tagents project new` refuses a name that a tmux session already has. A session that has run for weeks, with chats in it that hold a lot of context, could not become a project without a restart of everything in it.

## What Changes

- `tagents project adopt [--detach] SESSION [PANE]` makes a running tmux session the project of the same name. Its home is the directory the chat runs in when PANE is given (`claude --resume` finds a session only from the directory it ran in), else the session's saved default directory, else the session's path. With PANE, the Claude Code chat running there becomes the main chat: the project is recorded and the chat gets its tree record, and the chat is neither restarted nor typed into. Without PANE, a new main chat starts in a new window of the session.
- The refusals are the ones of `project new` that apply (the name rule, a project of that name), and these: the session is not running, is the dashboard's own, or is a project's; PANE is not a pane of the session, holds no chat the dashboard knows, or holds one that already has a place in a project.
- The right-click menu of the header of a plain session has `make project`, which opens a picker of the session's live chats by title and a line for a new main chat. It has no key.
- The plugin's MCP server gets `tagents_project_adopt`.

## Impact

- Specs: ADDED `A running session can become a project` in `projects`, `The header of a plain session offers make project` in `dashboard-keys`.
- Code: `hooks/tmux-agent-state.sh`, `lib/tagents/projects.sh` (`project_adopt`, the picker, the name and account helpers `project_new` shares), `lib/tagents/state.sh` (`tree_put`), `lib/tagents/menu.sh`, `lib/tagents/actions.sh`, `tagents`, `tagents.cli.json` and the generated contract and plugin files.
- Tests: `tests/launch.sh` AD1 to AD5, `tests/events.sh` t4b.
- Docs: `docs/guide/projects.md`, `docs/guide/dashboard.md`, `CHANGELOG.md`.
- The state hook carries the place of an adopted chat over `/clear`: the new session id in the pane gets a copy of the tree record of the id the pane ran before, only when the hook has no `TA_ROLE`, the event is a SessionStart with source `clear` and the new id has no record.
