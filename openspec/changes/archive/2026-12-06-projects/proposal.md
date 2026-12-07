## Why

A tmux session is the unit people already work in, but the list knows nothing about what a session is for: which directory it belongs to, which chat is the one that leads it, and what to bring back when it is gone. A project gives a session a name, a home directory and a main chat that survives `/clear`, a resume and a resurrect.

## What Changes

- `tagents project new [--detach] <dir> [name] [profile]`, `project forget <name>` and `project list`, with the store `projects.tsv` (`name`, `home`, `session`, `profile`, tab-separated).
- The main chat starts with `TA_ROLE=main`, `TA_PROJECT` and `TA_ADDR` in its environment; the agent-state hook files them as `tree/<session id>`, and a resume and a resurrect set them again.
- The list heads a project's group with its name, puts the main chat first marked `◆` in either order, and keeps one dim header (key `p:<name>`) for a project whose session is gone; `enter` on a header opens the main chat, the kill key on the dim header forgets the project.
- The dashboard verb `project`, default key `alt-n`, with a dialog for the directory, the name and, when the rules ask, the account.

## Impact

- Specs: new capability `projects`; ADDED requirements in `chat-launch`, `agent-state`, `dashboard-list`, `dashboard-keys`, `cli-dispatch`, `resurrect` and `closed-sessions`.
- Code: `lib/tagents/projects.sh`, `launch.sh`, `accounts.sh`, `actions.sh`, `rows.sh`, `state.sh`, `list.sh`, `keys.sh`, `dash.sh`, `resurrect.sh`, `refresh.sh`, `hooks/tmux-agent-state.sh`, the entry script.
- Tests: `tests/launch.sh` (P1-P8), `tests/events.sh` (E1-E4), `tests/window-rows.sh` (PL1-PL6), `tests/ui.sh` (U1), `tests/forks.sh`, `tests/refresh.sh`, `tests/resurrect.sh` (R1).
- Docs: `docs/guide/projects.md`, `docs/guide/dashboard.md`, `docs/guide/keys.md`, `config.example.toml`, `README.md`, `CHANGELOG.md`, `lib/tagents/README.md`, the manual in the entry script.
