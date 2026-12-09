## 1. The verb

- [x] 1.1 `tagents project adopt [--detach] SESSION [PANE]` with every refusal. Proof: `tests/launch.sh` AD1.
- [x] 1.2 With PANE: the record, the tree record, no restart, the header is the chat's, spawn and tree work from it. Proof: `tests/launch.sh` AD2.
- [x] 1.3 Without PANE: a new main chat in a new window of the session. Proof: `tests/launch.sh` AD3.
- [x] 1.4 The tool `tagents_project_adopt` in `tagents.cli.json`. Proof: `pnpm plugin:check`.

## 2. The menu

- [x] 2.1 `make project` on the header of a plain session only, with no key. Proof: `tests/launch.sh` AD4.
- [x] 2.2 The picker lists the live chats with no place in a project, and a line for a new main chat. Proof: `tests/launch.sh` AD5.

## 3. The hook

- [x] 3.1 `/clear` of an adopted chat carries its tree record to the new id, and only `/clear`. Proof: `tests/events.sh` t4b and `tests/launch.sh` AD2.

## 4. Docs

- [x] 4.1 `docs/guide/projects.md`, `docs/guide/dashboard.md` and `CHANGELOG.md`.
