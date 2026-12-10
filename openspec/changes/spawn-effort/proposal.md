## Why

A project's main chat or lead could not start a lead or a worker at a chosen reasoning effort. The only route was typing `/effort` into the new window, and `/effort` writes the level into the account's settings.json for every later session. `claude --effort <level>` sets it for that session only.

## What Changes

- `tagents spawn` takes `--effort <level>` (also `--effort=<level>`), one of `low`, `medium`, `high`, `xhigh`, `max`, for both roles. The new chat's Claude Code is started with `--effort <level>`, after `--model`, on a new chat only.
- Without `--effort` the command line carries none, so the account's own setting applies. There is no config key.
- Any other value is refused with exit 1 and nothing is started.
- The plugin's `tagents_spawn` tool gets an `effort` option.

## Impact

- Specs: ADDED `The effort of a spawned chat` in `projects`; MODIFIED `A chat starts a chat` and `Spawn takes its options as name=value too`.
- Code: `lib/tagents/projects.sh` (`project_spawn`, `launch_clear`), `lib/tagents/launch.sh`, `lib/tagents/accounts.sh` (`agent_cmd`), `tagents`, `tagents.cli.json` and the generated contract and plugin files.
- Tests: `tests/launch.sh` S2 effort scenarios.
- Docs: `docs/guide/projects.md`, `CHANGELOG.md`.
