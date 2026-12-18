## 1. The refusal

- [x] 1.1 `session prompt` refuses a plain string that resolves to a pane's record, with `promptPaneAgent` in both languages. Proof: unit tests in `crates/tagents-core/src/session/prompt.rs`.
- [x] 1.2 The rule lives in one function used by `session abort` and `session prompt`. Proof: `cargo test --workspace --locked`.
- [x] 1.3 The parity suite keeps the pass-through scenarios on an `s-` record and adds the refusals as differences from node. Proof: `tests/rust-session-parity.sh`.

## 2. `tagents --new`

- [x] 2.1 `--brief`, `--model` and `--effort` start the chat with the first prompt, the model and the effort. Proof: `tests/launch.sh`.
- [x] 2.2 An unreadable brief, a bad model, a bad effort and rules that ask are refused. Proof: `tests/launch.sh`.
- [x] 2.3 The tool `tagents_new` carries the three parameters. Proof: `pnpm plugin:check` and `packages/contract/test/sources.test.ts`.

## 3. Docs

- [x] 3.1 `skills/tagents/SKILL.md`, `docs/architecture/rust-core.md`, `CHANGELOG.md` and the version. Proof: `pnpm spec:check`.

## 4. Review round

- [x] 4.1 `session prompt` refuses a plain string whose session a pane's record holds in any record, not only the first one the reader returns. Proof: unit tests with two records in both orders in `prompt.rs`, and `prompt-session-of-a-pane-with-a-second-record-is-refused` in `tests/rust-session-parity.sh`.
- [x] 4.2 One definition of the pane rule, `notify::state::in_pane`, used by `counts_session`, `session abort`, `session prompt` and `session/reference.rs`. Proof: `cargo test --workspace --locked` and `tests/rust-notify-parity.sh`.
- [x] 4.3 One check of the brief file, `check_brief`, for `tagents --new` and `tagents spawn`. Proof: `tests/launch.sh`.
- [x] 4.4 The refusal of a launch with options under rules that ask is written to stderr and shown as a notice. Proof: `tests/launch.sh`.
- [x] 4.5 Tests in section N1 of `tests/launch.sh`: the three `ask` cases without `--detach`, a brief with an odd name, `--detach` after the positionals and an explicit PROFILE `ask`.
- [x] 4.6 The deltas state the options in any order, `--detach` anywhere for `--new`, the refusals and the exit code of a refused prompt. Proof: `pnpm spec:check`.
