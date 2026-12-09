## 1. The list

- [x] 1.1 A project's main chat has no row in the tree; every chat under it is drawn one level up. Proof: `tests/window-rows.sh` PL1, N1, N3, N10 and MH1.
- [x] 1.2 The header's triangle takes the state colour of the main chat, and the header takes the mark `▸` when the chat's window is on screen, and is still told as a header by its text. Proof: `tests/window-rows.sh` MH1.
- [x] 1.3 The status bar counts the header of a project once. Proof: `tests/window-rows.sh` MH1, the tally with and without the project.
- [x] 1.4 A flat list and a plain session are unchanged. Proof: the whole of `tests/window-rows.sh`, `tests/ui.sh` and `tests/forks.sh` as they were.

## 2. The verbs and the menu

- [x] 2.1 Enter and the verbs on the header act on the main chat: the header carries its key, state and session id, and `act` already routes a project's header to the chat. Proof: `tests/window-rows.sh` PL1 and PL4.
- [x] 2.2 The menu of that header is the menu of a live or a closed chat with `new lead`; the header of a plain session has no `kill`. Proof: `tests/launch.sh` ML7.

## 3. Docs

- [x] 3.1 `docs/guide/dashboard.md` and `docs/guide/projects.md` show the header in place of the main row.
