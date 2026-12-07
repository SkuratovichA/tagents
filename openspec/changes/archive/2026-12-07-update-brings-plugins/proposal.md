## Why

`tagents update` moves the managed copy and rebuilds it, and leaves the Claude Code plugins of every account at the version they were installed at. On one machine both accounts sat at plugin 0.7.6 while the repository was at 0.21.4, so skills and MCP tools shipped for weeks without reaching a session, and every rollout needed four `claude plugin` commands typed by hand per account.

## What Changes

- `tagents setup --plugins [--check] [--config-dir DIR]... [--quiet]` brings each installed plugin of the checkout's own marketplace to the version the checkout holds, in every Claude Code config directory and every scope, and installs none that is missing.
- The installer runs it on every run that installs, and a failure ends the run with status 1 after everything else is installed.
- A run with nothing to update asks `claude plugin list --json` and nothing more, because every `claude plugin update` fires the session hooks.

## Impact

- `lib/tagents/setup.sh`, `install.sh`, the help text of the script, `docs/guide/claude-code-plugin.md`, `docs/guide/getting-started.md`, `README.md`, `CHANGELOG.md`.
- `tests/setup.sh` section 18 and `tests/install.sh` section 18.
