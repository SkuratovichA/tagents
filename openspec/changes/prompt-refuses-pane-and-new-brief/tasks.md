## 1. The refusal

- [ ] 1.1 `session prompt` refuses a plain string that resolves to a pane's record, with `promptPaneAgent` in both languages. Proof: unit tests in `crates/tagents-core/src/session/prompt.rs`.
- [ ] 1.2 The rule lives in one function used by `session abort` and `session prompt`. Proof: `cargo test --workspace --locked`.
- [ ] 1.3 The parity suite keeps the pass-through scenarios on an `s-` record and adds the refusals as differences from node. Proof: `tests/rust-session-parity.sh`.

## 2. `tagents --new`

- [ ] 2.1 `--brief`, `--model` and `--effort` start the chat with the first prompt, the model and the effort. Proof: `tests/launch.sh`.
- [ ] 2.2 An unreadable brief, a bad model, a bad effort and rules that ask are refused. Proof: `tests/launch.sh`.
- [ ] 2.3 The tool `tagents_new` carries the three parameters. Proof: `pnpm plugin:check` and `packages/contract/test/sources.test.ts`.

## 3. Docs

- [ ] 3.1 `skills/tagents/SKILL.md`, `docs/architecture/rust-core.md`, `CHANGELOG.md` and the version. Proof: `pnpm spec:check`.
