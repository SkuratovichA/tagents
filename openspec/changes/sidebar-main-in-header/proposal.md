## Why

A project's group drew its header, then the main chat as a row under it, then the leads one level under main and their workers one more level down. The header already stands in for the main chat (enter on it opens it), so the row repeated it and cost every chat below it one level of indentation, which is width in a narrow sidebar.

## What Changes

- In the tree, a project whose main chat has a row draws no row for it. The header carries the chat: its triangle takes the colour of the chat's state, and it takes the mark `▸` when the chat's window is the one on screen. Every chat that hung under main moves up one level: leads are at depth 0 under the header, workers at depth 1.
- Enter, a click and every verb on that header act on the main chat, as they did on its row. Its right-click menu is the menu of a live chat, or of a closed one, with `new lead`; the header of any other group keeps the menu of a group, with no `kill`.
- The status bar counts the header of a project once, as the main chat it stands for.
- A flat list has no headers and is unchanged. A plain session, and a project whose main chat has no row, are drawn as before.

## Impact

- Specs: MODIFIED `A project's group`, `The tree of a project` and `The row on screen is marked` in `dashboard-list`, `What is counted` in `status-bar-tally`; ADDED `The header of a project stands for its main chat` in `dashboard-list` and `The header of a project's main chat has the menu of the chat` in `dashboard-keys`.
- Code: `lib/tagents/list.sh` (the header line, the dropped row, the depth of a child, the second awk), `lib/tagents/menu.sh` (the kinds `main` and `mainclosed`).
- Tests: `tests/window-rows.sh` PL1, N1, N3, N5b, N10 and the new MH1; `tests/launch.sh` ML7.
- Docs: `docs/guide/dashboard.md`, `docs/guide/projects.md`.
