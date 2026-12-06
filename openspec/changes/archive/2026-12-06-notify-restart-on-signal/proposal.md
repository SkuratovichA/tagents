## Why

The notify LaunchAgent restarts only a job that exits non-zero (`KeepAlive { SuccessfulExit: false }`). The daemon stopped cleanly on a signal and exited 0, so one stray SIGTERM ended the service for good and nothing said so: notifications were dead for five weeks and `tagents notify status` said only "loaded, not running".

## What Changes

- `run` exits 143 (128 + SIGTERM, for SIGTERM, SIGINT and SIGHUP alike) when a signal stops it, including a signal that lands during a start that fails. launchd restarts such a stop, at most every 5 minutes.
- A deliberate exit stays 0: another service holds the lock, backend `none`, an unsupported OS.
- `launchctl bootout` and `tagents notify uninstall` unload the job, so they are not restarted whatever the exit code is.

## Impact

- Specs: `notify-service` (the requirement `Exit codes of run` and the scenario `stop on SIGTERM`).
- Code: `crates/tagents-core/src/notify/service.rs`; the node wrapper `packages/notify/src/run-binary.ts` already passes the child's code through.
- Tests: `crates/tagents-core/src/notify/service/tests/serve.rs`, `start.rs`, `crates/tagents-core/tests/notify_service.rs`.
- Docs: `CHANGELOG.md`, `packages/notify/README.md`, `docs/architecture/rust-core.md`.
