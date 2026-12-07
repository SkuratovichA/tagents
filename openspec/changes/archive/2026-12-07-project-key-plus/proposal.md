## Why

The verb `project` was the only one whose default needed Alt, and a Mac's terminal sends Option as a character unless it is set to send it as Alt: Option and `n` type a tilde accent there, Command and `n` belong to the terminal, and every `ctrl-` letter the list can receive is already a verb. So the dashboard named a key its owner could not press.

## What Changes

- The verb `project` defaults to `+`, a single character that is the same key on a Latin and a Cyrillic layout, like `$` and `?`.
- No default is an `alt-` key, and a check holds that.

## Impact

- `lib/tagents/keys.sh`, the help text of the script, `config.example.toml`, the guides and the generated manual.
- A config that sets `keys.project` keeps its key. A user who typed `+` into the search can no longer do so, as with `$` and `?`.
