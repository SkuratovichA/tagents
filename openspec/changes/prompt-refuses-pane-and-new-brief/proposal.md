## Why

A chat ran `tagents-core session prompt <key> "<text>"` where `<key>` was the number of a session running in a tmux pane. The binary resolved the plain id to the pane's state record and started `claude -p --resume <sid>`, a second process on the session the pane runs: the pane stayed empty, the dashboard listed the session twice, and two processes could write one transcript. `session abort` already refuses such a record, `session prompt` did not. The caller did it because `tagents --new` cannot hand a first prompt to the chat it starts.

## What Changes

- `session prompt` given a plain string that resolves to a session a pane's record holds (the record it resolves to is a pane's, or another record with its session id is) does nothing: stdout is empty, stderr says `promptPaneAgent` and the exit code is 3. A JSON reference printed by `session open` and a plain string that resolves to a record keyed `s-<sid>` run the turn as before. The rule "a key that does not start with `s-` is a pane's" is one function, shared with `session abort` and the notify daemon.
- `tagents --new` takes `--brief FILE`, `--model ALIAS` and `--effort LEVEL`, in any order with `--detach`: the new chat starts with the first prompt `Read your brief at <absolute path> and carry it out.` and the model and effort given, as `tagents spawn` does. The file is not copied. A launch that carries one of them is refused, not asked, when the account rules answer `ask`, because the dialog runs in a popup that would lose them.
- The plugin's `tagents_new` tool gets the three parameters.

## Impact

- Specs: ADDED `Prompting refuses a session a pane holds` and MODIFIED `Exit code of a prompt` in `headless-sessions`, MODIFIED `The texts come from one catalogue` and ADDED `The refusal of a prompt to a pane is the binary's own` in `rust-session`, ADDED `A new agent can start with a brief, a model and an effort`, `The options of --new come in any order`, `A launch that cannot carry its options is refused` and `A launch with options never opens the account dialog`, and MODIFIED ``--detach` opens the window without taking the screen`, in `chat-launch`.
- Code: `crates/tagents-core/src/session` (`prompt.rs`, `abort.rs`, `reference.rs`, `read.rs`), `spec/cli/messages.json`, `packages/core/src/i18n`, `tagents`, `lib/tagents/launch.sh`, `lib/tagents/projects.sh`, `tagents.cli.json` and the generated contract and plugin files.
- Tests: unit tests in `prompt.rs`, `tests/rust-session-parity.sh`, `tests/launch.sh`, `packages/contract/test/sources.test.ts`.
- Docs: `docs/architecture/rust-core.md`, `skills/tagents/SKILL.md`, `CHANGELOG.md`; the workspace version goes up.
