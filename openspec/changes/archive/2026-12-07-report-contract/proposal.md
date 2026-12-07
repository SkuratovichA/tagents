## Why

A live run showed the plumbing of projects works and a chat does not know its place: the main chat was told nothing about its role, so it answered its worker's report with "tell me the task". After a `/clear` a lead or a worker cannot learn where its brief is, a chat that wants to know what its children do has to message each one, and nothing says so when the account would hold a child's report.

## What Changes

- The session-start hook of the plugin prints one more paragraph when `TA_ROLE` is `main`, `lead` or `worker`: the role, the project, the address, the parent, the brief and, for main and lead, the skill that teaches the job.
- A second skill, `project-chats`, teaches a main chat or a lead to hand work to chats, to wait, to check a report and to close.
- `tagents tree` lists the chats below the caller with state, seconds, session, title and what each is doing.
- `tagents spawn` prints a warning on standard error when the account's `crossSessionInbound` is `hold` or `refuse`.
- A lead's brief copy names `tagents tree`.

## Impact

- Specs: ADDED requirements in `projects`, `cli-dispatch` and `claude-code-plugin`; one MODIFIED requirement in `claude-code-plugin` (the plugin no longer ships one skill).
- Code: `lib/tagents/projects.sh`, `lib/tagents/state.sh`, the entry script, `hooks/plugin/session-start.sh`, `skills/project-chats/`.
- Tests: `tests/launch.sh` (T1-T8, W1-W3, F1), `tests/tags.sh` (P1-P7).
- Docs: `docs/guide/projects.md`, the manual in the entry script, `CHANGELOG.md`.
