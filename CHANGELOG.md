# Changelog

All notable changes to tagents are listed here. The format follows [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/).

A version here is a release of `tagents-core`: the tag `v<version>`, where the version is the workspace version in `Cargo.toml` ([How a release is made](docs/architecture/rust-core.md#how-a-release-is-made)). The plugin's version in `.claude-plugin/plugin.json` moves with the generated contract and is not a release. An installed copy follows `main`, so it can be ahead of the last release; `[Unreleased]` lists what `main` holds beyond it. What tagents does is specified in `openspec/specs/`, not here.

## [Unreleased]

### Added

- `tagents spawn --effort LEVEL` (and the `effort` option of `tagents_spawn`) starts the new chat at that reasoning effort, one of `low`, `medium`, `high`, `xhigh` and `max`, for that session only; without it the account's own setting applies, and another value is refused.
- `tagents --new` takes `--brief FILE`, `--model ALIAS` and `--effort LEVEL` (and `tagents_new` the `brief`, `model` and `effort` options): the new chat starts with the first prompt `Read your brief at <path> and carry it out.` (the file is read where it is, not copied) on that model and effort, as `tagents spawn` does, and `--detach` is now taken anywhere among the arguments, not only first. A launch that carries one of them is refused with exit 2, naming the profiles, when the account rules would ask which account, because the dialog would lose them.
- `tagents project adopt [--detach] SESSION [PANE]` makes a running tmux session a project of the same name without restarting it: with a pane, the chat running there becomes the main chat, and without one a new main chat starts in a new window of the session; the right-click menu of the header of a plain session has `make project` for it, with no key, and the plugin's MCP server has `tagents_project_adopt`; the state hook carries an adopted chat's place over `/clear`.
- The dashboard's search finds a session by the number of a pull request it mentioned: the state hook files the numbers of the pull requests that a prompt, a Bash command, the end of a turn or a `gh pr create` names in `prs/<session id>` (at most 20, dropped on /clear), the list hides them behind the row as `pr#640 PR#640`, and the preview shows them on a `prs:` line.
- `tagents update` brings the Claude Code plugins to the versions of the managed copy: the installer runs `tagents setup --plugins` on every run that installs, which reads the marketplace of the checkout and, in every config directory, updates each `tagents` and `okb` entry (in each scope it is installed in) whose version differs from the copy's, and installs none that is missing; an entry newer than the copy, one of scope `managed` and one whose project folder is gone are left alone. A run with nothing to update asks only `claude plugin list --json`. `tagents setup --plugins --check` says which entry is behind.
- The plugin's MCP server makes a project and runs its chats: `tagents_project_new`, `tagents_project_list` and `tagents_project_forget` for the projects, `tagents_spawn`, `tagents_tree` and `tagents_close` for the chats of one, and the `tagents` skill says when to use them; `tagents spawn` also takes its options as `--role=lead`.
- A working row in the list says what its chat did last: a finished call keeps its file or command (`Read ✓ app/reports/api.py`), a path is relative to the chat's directory or starts with `~`, an MCP tool shows under its own name, and `detail` is a column the `ctrl-w` dialog can hide.
- A chat of a project is told its role, project, address, parent and brief at every session start and taught the job by the skill `project-chats`; `tagents tree` lists the chats below the caller with their state, seconds, session, title and what each is doing; `tagents spawn` warns on standard error when the account holds or refuses messages from other sessions (`crossSessionInbound`), and a lead's brief names `tagents tree`.
- A chat of a project can start chats of its own: `tagents spawn --role lead|worker --title <text> --brief <file>` from the main chat or a lead, and `tagents close <address>` ends a chat and everything under it. The list draws a lead under main with `◇` and a worker under its lead, named by the title; a restart or a reboot keeps the place. `[projects] worker_model` (`sonnet`) is the model a worker starts on.
- A project is a tmux session with a name, a home directory and a main chat: `tagents project new <dir> [name] [profile]` or `+` (the `project` key) makes one, its group is headed by the name with the main chat first and marked `◆`, the main chat survives `/clear`, a resume and a resurrect, and a project whose session is gone keeps one dim header that `enter` brings back.
- A session carries up to 10 tags, set with `tagents --tags-add`, `--tags-set` and `--tags` (the plugin's `tagents_tags_add`, `tagents_tags_set` and `tagents_tags` tools), found by typing one into the dashboard's search, shown in the preview and dropped by `/clear`; the plugin's `SessionStart` hook tells a session its id and that it can tag itself ([#92](https://github.com/SkuratovichA/tagents/pull/92)).
- `ctrl-d` (the `dir` key) saves a default directory for the session under the cursor, and `ctrl-n` and `ctrl-p` on any row of that session start the agent exactly there, with no lift to the repository root. The header shows the saved path in the normal colour. Nothing saved, or the directory gone from disk, and they work as before; `--new`, `--window`, `ctrl-a`, the MCP tools and a resumed chat do not read it ([#70](https://github.com/SkuratovichA/tagents/pull/70)).
- The list marks the row of the window on screen with a `▸` and draws it bold, and `ctrl-o` (the `order` key) puts the rows of a group in the order of their tmux window numbers, or back to your last message ([#69](https://github.com/SkuratovichA/tagents/pull/69)).
- `tagents --version` (and `-V`) prints the workspace version and the short commit of the copy ([#54](https://github.com/SkuratovichA/tagents/pull/54)).
- `tagents-core knowledge mcp`, `knowledge serve` and `knowledge join` are the knowledge MCP server, its shared daemon and the relay a session runs in front of it, in the Rust binary: the same six tools, index and usage store as the node server, with a session that costs a relay and not a node process; a differential suite compares every answer with the node server's, and the other `knowledge` verbs stay with the node CLI ([#60](https://github.com/SkuratovichA/tagents/pull/60)).
- A session's knowledge server is the Rust binary when it is installed: `knowledge-mcp` probes `tagents-knowledge join` and becomes it, so the session joins one shared daemon with no node and no `nc` (this needs the plugin updated to 0.16.1, which carries the new launcher), and the node server stays as the way out when there is no binary or it fails ([#62](https://github.com/SkuratovichA/tagents/pull/62)).
- `tusage` is a report in a terminal: `--by` tables of dollars nested by account, project, session, day, week, month, hour, agent, model and workflow, `--account` and `--project` filters, sessions shown by the name they have in tagents, one session by day with `--session <name> --by day,model`, tables that fit the terminal width, and a summary with dollars and the week by account ([#52](https://github.com/SkuratovichA/tagents/pull/52)).
- `tagents setup` registers the state hook and the status line in `settings.json`, and the installer runs it ([#36](https://github.com/SkuratovichA/tagents/pull/36)).
- `tagents-core mcp`, the plugin's MCP server, runs in the prebuilt Rust binary when the installer has put one on the machine ([#38](https://github.com/SkuratovichA/tagents/pull/38)).
- The site's icons and link preview draw the pixel sprite of its hero ([#41](https://github.com/SkuratovichA/tagents/pull/41)).
- The notification service runs in the prebuilt Rust binary under the LaunchAgent when the installer has put one on the machine, and node stays the fallback ([#49](https://github.com/SkuratovichA/tagents/pull/49)).
- `tagents-core plugin add` and `plugin remove` run in the prebuilt Rust binary when the installer has put one on the machine, and every call it cannot prove identical to node's goes to node ([#50](https://github.com/SkuratovichA/tagents/pull/50)).
- `tagents-core plugin new` and `doctor` run in the prebuilt Rust binary when the installer has put one on the machine, and node stays the fallback ([#53](https://github.com/SkuratovichA/tagents/pull/53)).
- `tagents-core session open`, `session list` and `session last` run in the prebuilt Rust binary when the installer has put one on the machine, and node stays the fallback ([#58](https://github.com/SkuratovichA/tagents/pull/58)).
- `tagents-core session prompt` runs in the prebuilt Rust binary when the installer has put one on the machine, and node stays the fallback ([#61](https://github.com/SkuratovichA/tagents/pull/61)).
- `tagents-core session abort` runs in the prebuilt Rust binary when the installer has put one on the machine, and node stays the fallback ([#63](https://github.com/SkuratovichA/tagents/pull/63)).
- `tagents-core` answers every call of `session`, `sessions`, `doctor`, `plugin add`, `plugin remove`, `plugin new` and `notify run` itself and starts the node CLI only for `plugin list`, a bare `plugin` and words it does not serve: a reference it cannot hold is `no session matches`, a TOML refusal keeps node's frame with the Rust parser's words, a failed notify start is logged and exits 1, and `tagents-core`, `help`, `--help` and `-h` print the usage line ([#67](https://github.com/SkuratovichA/tagents/pull/67)).

### Removed

- Node gives up the verbs the Rust binary serves: `packages/mcp`, `session`, `sessions`, `doctor`, `plugin add|remove|new` of `packages/core`, `serve` and `mcp` of `tagents-knowledge` and the notification service of `packages/notify` are deleted, and the node CLI answers each of them with one line that names `tagents update` and `cargo build --release -p tagents-core`, and exit 69. A machine needs the `tagents-core` binary for them. The parity suites read node's side from the tag `v0.6.7`, and the vector generators are gone ([#28](https://github.com/SkuratovichA/tagents/issues/28)).
- `TAGENTS_NO_NATIVE` is read only by the installer, and no wrapper reads it when it runs.
- YAML config files are no longer read, and the `config convert` verb is gone with them: `config.toml`, `config.<host>.toml` and `plugins/<name>.toml` are the only config files, so a machine that has only `config.yaml` has no configuration until it is converted by hand ([#37](https://github.com/SkuratovichA/tagents/pull/37)).
- The state word beside a row's glyph (`BLOCKED`, `IDLE`, `working`, `new`, `closed`) is gone: a row shows its state by the glyph and its colour alone, and the width the word took goes to the name and the detail ([#91](https://github.com/SkuratovichA/tagents/pull/91)).

### Changed

- The installer never removes the installed `tagents-core` for want of a newer one: with no prebuilt for the new version the binary stays and one line says so, and with no binary a warning names what will not work. Only `TAGENTS_NO_NATIVE=1` removes a prebuilt binary.
- The knowledge launcher goes on to the binary's `serve` and `mcp` after a failed probe and no longer sets `TAGENTS_NO_NATIVE`. A LaunchAgent that still runs `node packages/notify/dist/main.js run` starts the binary as its child.

### Fixed

- `tagents-core session prompt` refuses a plain id that names a session running in a tmux pane (its key, or the session id of any record a pane holds): it starts nothing, prints that the session is typed into in its pane and exits 3, where it started a second `claude --resume` on the session the pane runs. A reference printed by `session open` and the id of a session with no pane run as before.
- The notify service is restarted by launchd after a stray signal: `tagents-core notify run` now exits 143 when SIGTERM, SIGINT or SIGHUP stops it, where it exited 0 and the LaunchAgent (`KeepAlive { SuccessfulExit: false }`) never restarted it, so one stray SIGTERM left desktop notices dead with no sign but "loaded, not running". A service that deliberately does not run (another service holds the lock, backend `none`, an unsupported OS) still exits 0 and is not restarted, and `tagents notify uninstall` still stops it for good.
- The `okb` plugin passes `claude plugin validate --strict` again: its launcher moved out of its `bin` folder into `scripts`, because the validator refuses a plugin with files in `bin`.
- The list's `▸` and cursor follow a window switch in the viewport at once: `--follow` repaints the list from the rows the dashboard drew last, where it used to wait for a full reload (up to the refresher's second look and two-second throttle) and then run a second `--list` for the cursor, and a list built between the switch and `--follow` marks the new window ([#97](https://github.com/SkuratovichA/tagents/pull/97)).
- A freshly started cockpit marks the row of the window its viewport shows at once, where the mark used to wait for the first window or session switch ([#93](https://github.com/SkuratovichA/tagents/pull/93)).
- A row that a background subagent's permission prompt turned to `⚠` goes back to its idle or working state as soon as that subagent goes on, instead of keeping the warning until the main conversation's next event; with several subagents in flight it waits for all of them ([#95](https://github.com/SkuratovichA/tagents/pull/95)).
- The installer's default build trusts the operating system's CA store when the node on `PATH` can, so `tagents update` no longer fails with `UNABLE_TO_GET_ISSUER_CERT_LOCALLY` behind a TLS proxy that re-signs traffic ([#87](https://github.com/SkuratovichA/tagents/pull/87)).
- `tusage` prices Claude Opus 5.5, Sonnet 5.5, Haiku 5.5 and Fable/Mythos 5.2 at their published rates; they had fallen onto the 5 rows their ids start with, which overstated Opus 5.5 and Sonnet 5.5 and left Haiku 5.5 unpriced ([#76](https://github.com/SkuratovichA/tagents/pull/76)).
- A transcript moved to another project directory while the index updates no longer empties the offsets table, so the next update no longer counts every transcript a second time ([#71](https://github.com/SkuratovichA/tagents/pull/71)).
- After `/compact` the dashboard's context column shows what the compaction left, and the next answer raises it ([#68](https://github.com/SkuratovichA/tagents/pull/68)).
- The installer no longer prints curl's `404` above its own `no prebuilt tagents-core` line; any other download failure still shows curl's message ([#54](https://github.com/SkuratovichA/tagents/pull/54)).
- On tmux below 3.8 the cursor no longer jumps around the cockpit's viewport at every frame of an agent; tmux 3.8 or newer keeps it steady ([#55](https://github.com/SkuratovichA/tagents/pull/55)).
- The Rust MCP server writes the integer keys of a program's JSON output first and in ascending order, as `JSON.stringify` and the node server do.
- A knowledge MCP server whose input ends exits with 0, where node ended it with exit 13 and a warning about an unsettled await. A shared daemon started with an `--idle` longer than a timer counts (2147484 seconds or more) no longer leaves after a millisecond: the node one clamps it to the longest timer, 2^31 - 1 ms (about 24.8 days), and the Rust one waits the whole time.
- An edit of the file a symlinked `plugins/notify.toml` points at takes effect at the next event in the options directory every time, where on macOS it sometimes took effect at once, and the node and Rust services follow the same rule ([#49](https://github.com/SkuratovichA/tagents/pull/49)).
- `plugin add` and `plugin remove` keep a symlinked `config.toml` a symlink and edit the file it points at, where they replaced the link with a regular file ([#50](https://github.com/SkuratovichA/tagents/pull/50)).
- `plugin add` and `plugin remove` stop with the error when `config.toml` cannot be read for any reason but being absent, where they treated it as empty and wrote a config over what could not be read ([#50](https://github.com/SkuratovichA/tagents/pull/50)).
- A knowledge document with CRLF line endings keeps its last front-matter value as written, where the carriage return of the line break stayed on it: the title of such a file no longer ends with `\r` in the index and in the search results ([#51](https://github.com/SkuratovichA/tagents/pull/51)).
- The output of the Claude child of a headless session is decoded as a stream, so a character whose bytes arrive in two reads is one character in the outcome's text and detail, where it was two replacement characters ([#58](https://github.com/SkuratovichA/tagents/pull/58)).
- A name given with `tagents --label <pane id>` lands on the agent's session, so the row and the `ctrl-r` dialog show it where they stayed on the older name or the pane title, and clearing a name goes back to the title where a label left under the pane came back ([#66](https://github.com/SkuratovichA/tagents/pull/66)).

## [0.1.0] - 2026-10-29

The first release. It ships the prebuilt `tagents-core` for `aarch64-apple-darwin`, `x86_64-apple-darwin` and `x86_64-unknown-linux-musl`, each with a SHA-256 sum that `install.sh` checks.

### Added

- `install.sh` keeps one managed copy on `main`, and `tagents update` moves it ([#9](https://github.com/SkuratovichA/tagents/pull/9)).
- A cockpit layout for the dashboard: the list stays put and a viewport shows the selected window ([#19](https://github.com/SkuratovichA/tagents/pull/19)).
- A row is a tmux window and a group is a tmux session; every session is a group, `ctrl-a` opens a shell in it and `ctrl-x` closes any window, plain ones included ([#11](https://github.com/SkuratovichA/tagents/pull/11), [#13](https://github.com/SkuratovichA/tagents/pull/13), [#16](https://github.com/SkuratovichA/tagents/pull/16)).
- Reading and writing Open Knowledge Format (OKF v0.2) bundles, and a usage store that counts reads, reported by `usage` and `knowledge_usage` ([#12](https://github.com/SkuratovichA/tagents/pull/12), [#15](https://github.com/SkuratovichA/tagents/pull/15)).
- Config in `config.toml`, with a converter from the older file and a JSON Schema ([#31](https://github.com/SkuratovichA/tagents/pull/31)).
- A Rust front door for `tagents-core` that serves `sessions` and hands every other word to the node CLI ([#32](https://github.com/SkuratovichA/tagents/pull/32)).
- Claude Code plugin tools for notifications, Claude sessions and tmux windows, generated from the CLI specs ([#30](https://github.com/SkuratovichA/tagents/pull/30)).
- The prebuilt `tagents-core` reaches a managed install, with its checksum and archive checked before it is used ([#34](https://github.com/SkuratovichA/tagents/pull/34)).
- A one-page site at `/` and the documentation under `/docs/`, published as one Pages deployment ([#29](https://github.com/SkuratovichA/tagents/pull/29), [#33](https://github.com/SkuratovichA/tagents/pull/33)).
- The MIT license text ([#26](https://github.com/SkuratovichA/tagents/pull/26)).

### Changed

- The cockpit is the only dashboard layout; `ctrl-g` goes to the agent, `$` says when usage is off, and the columns fit what is in them ([#25](https://github.com/SkuratovichA/tagents/pull/25)).
- The README is shorter, with demos, and the documentation has a site of its own ([#21](https://github.com/SkuratovichA/tagents/pull/21)).
- The README says what tagents is for and describes the Claude Code plugin ([#20](https://github.com/SkuratovichA/tagents/pull/20)).

### Fixed

- The per-machine config overlay is found under every name the machine has ([#1](https://github.com/SkuratovichA/tagents/pull/1)).
- `tusage` reports the newest main-chain context, so it drops after a compaction ([#3](https://github.com/SkuratovichA/tagents/pull/3)).
- The previous version's tmux verbs answer 0 instead of "returned 2" ([#14](https://github.com/SkuratovichA/tagents/pull/14)).
- The timeline takes its width from the controlling terminal, and an unhooked session can be saved ([#22](https://github.com/SkuratovichA/tagents/pull/22)).
- The cockpit's viewport client gets a terminal descriptor of its own ([#23](https://github.com/SkuratovichA/tagents/pull/23)).
- An empty week in `tusage` is no division by zero, and a catch-up is fast, reports how far it got and never leaves its lock ([#24](https://github.com/SkuratovichA/tagents/pull/24)).
- Node is pinned in the node commands, the sidebar list starts in the home directory, and an update is handed over to the new installer ([#18](https://github.com/SkuratovichA/tagents/pull/18)).

[Unreleased]: https://github.com/SkuratovichA/tagents/compare/v0.1.0...main
[0.1.0]: https://github.com/SkuratovichA/tagents/releases/tag/v0.1.0
