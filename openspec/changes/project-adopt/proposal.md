## Why

A project could only be made fresh: `tagents project new` refuses a name that a tmux session already has. A session that has run for weeks, with chats in it that hold a lot of context, could not become a project without a restart of everything in it.

## What Changes

- `tagents project adopt [--detach] SESSION [PANE]` makes a running tmux session the project of the same name. Its home is the session's saved default directory, else the session's path. With PANE, the Claude Code chat running there becomes the main chat: the project is recorded and the chat gets its tree record, and the chat is neither restarted nor typed into. Without PANE, a new main chat starts in a new window of the session.
- The refusals are the ones of `project new` that apply (the name rule, a project of that name), and these: the session is not running, is the dashboard's own, or is a project's; PANE is not a pane of the session, holds no chat the dashboard knows, or holds one that already has a place in a project.
- The right-click menu of the header of a plain session has `make project`, which opens a picker of the session's live chats by title and a line for a new main chat. It has no key.
- The plugin's MCP server gets `tagents_project_adopt`.

## Impact

- Specs: ADDED `A running session can become a project` in `projects`, `The header of a plain session offers make project` in `dashboard-keys`.
- Code: `lib/tagents/projects.sh` (`project_adopt`, the picker, the name and account helpers `project_new` shares), `lib/tagents/state.sh` (`tree_put`), `lib/tagents/menu.sh`, `lib/tagents/actions.sh`, `tagents`, `tagents.cli.json` and the generated contract and plugin files.
- Tests: `tests/launch.sh` AD1 to AD5.
- Docs: `docs/guide/projects.md`, `docs/guide/dashboard.md`, `CHANGELOG.md`.
- Known gap: a chat adopted with PANE has no `TA_ROLE` in its environment, so the state hook files no tree record for the session id that `/clear` gives it; a resume of the adopted session keeps its role, because the tree record is read back for the restart.
