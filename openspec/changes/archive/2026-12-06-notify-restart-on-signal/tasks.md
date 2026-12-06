## 1. A stop by a signal exits 143

- [x] 1.1 `STOPPED_BY_SIGNAL` in `crates/tagents-core/src/notify/service.rs` is the exit of `end` for a signal and of `fail` when a stop was requested; `leave` stays 0.
- [x] 1.2 The tests of a stop expect 143 and the lock-held and backend-none tests stay 0; one test pins the contrast (`a_stop_by_a_signal_is_not_a_zero_exit_and_a_deliberate_leave_is`).
- [x] 1.3 `packages/notify/README.md`, `docs/architecture/rust-core.md`, the comments of `launchd.ts` and `launchd.test.ts`, `CHANGELOG.md` and the workspace version (0.9.2) say what is built.
