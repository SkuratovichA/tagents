## Why

The dashboard has a key for every verb, and people do not remember them: the `?` window lists them all and is long. A right click on a row should show what can be done to that row, each item labelled with its key, so the shortcuts are learned by using the menu. The menu also needs a verb that starts a lead from the list, which until now only the main chat's own shell could do.

## What Changes

- A right click on a row of the list opens tmux's own menu at that row, holding only the verbs that fit the kind of row (a live chat, a closed one, a headless session, a dimmed window, the header of a session, a project with no session), grouped as the row's own verbs, the verbs that make something, and what ends a chat. Each item shows its configured key. The last item opens the `?` window.
- In the prefix+a popup, which cannot show a menu, a right click opens the `?` window instead.
- The verb `lead`, default key `ctrl-z`, asks for a title and a one-line brief and starts a lead under the main chat of the row's project, as `tagents spawn --role lead` does from that chat's shell. It is refused, saying so, when the row is in no project or the main chat is not running.
- `right-click` is a row of the `?` window and of `tagents --keys`.

## Impact

- Specs: ADDED requirements in `dashboard-keys` and `projects`.
- Code: `lib/tagents/menu.sh` (new), `dash.sh`, `keys.sh`, `actions.sh`, `projects.sh`, the entry script and its manual.
- Tests: `tests/launch.sh` (ML1-ML6), `tests/ui.sh`.
- Docs: `docs/guide/dashboard.md`, `docs/guide/keys.md`, `config.example.toml`, `schemas/config.schema.json`, `lib/tagents/README.md`.
