# claude-code-plugin Specification

## Purpose
The tagents repository is also a Claude Code plugin and its own marketplace, giving a Claude Code session the tagents skill and MCP server, and, as a plugin of its own, `okb`, with the knowledge MCP server. This capability covers the plugin's manifest and marketplace entry, the skill, the MCP registration, the one hook the plugin registers (`SessionStart`) and the status line it cannot set, and how tagents itself is installed.

## Requirements

### Requirement: The repository is a plugin and its own marketplace
The repository SHALL be installable as the Claude Code plugin `tagents`, from a marketplace named `tagents` defined in `.claude-plugin/marketplace.json` that lists exactly one plugin, `tagents`, whose source is the repository root. The plugin manifest `.claude-plugin/plugin.json` names the plugin `tagents` and carries a description, the MIT licence, the repository URL and the MCP server registration. Its `version` and `metadata.digest` belong to the `plugin-contract` capability.

#### Scenario: One plugin in the marketplace
- **WHEN** the marketplace file is read
- **THEN** it holds one plugin entry named `tagents` with the source `./`

### Requirement: Installing the plugin
With Claude Code 2.1.275 or later the plugin SHALL be installable with `/plugin install tagents --marketplace <owner>/tagents`; with an earlier version the marketplace SHALL first be added with `/plugin marketplace add <owner>/tagents` and the plugin then installed with `/plugin install tagents@tagents`.

#### Scenario: A current Claude Code
- **WHEN** the one-line install is run
- **THEN** the skill and the MCP server described below become available to sessions

### Requirement: The plugin gives a session the tagents skill
The plugin SHALL ship the skill `tagents` in `skills/tagents/SKILL.md`. Its description SHALL say when to load it: driving tagents from a session or a script, and writing code or a plugin against `@tagents/core`, `@tagents/knowledge`, `@tagents/notify` or `@tagents/telegram`. Its body is a hand-written index that sends the reader to the generated reference for the surface in question.

#### Scenario: When it applies
- **WHEN** a session opens, prompts, lists or aborts headless sessions, finds a past session, searches the knowledge documents with `okb`, reads cost with `tusage`, or calls a flag of the dashboard or of `tnotes`
- **THEN** the skill's description matches the task

#### Scenario: Which reference
- **WHEN** a session needs to open, prompt, list or abort a headless session, or manage plugins
- **THEN** the skill points it to `tagents-core` and `references/cli.md`

#### Scenario: Other surfaces
- **WHEN** a session needs MCP tools, cost accounting, dashboard or notes flags, or the TypeScript API
- **THEN** the skill points to `references/mcp.md`, `references/scripts.md` or the `*.api.md` of the package respectively

#### Scenario: The contract as data
- **WHEN** a script wants to check a verb or a tool schema
- **THEN** the skill names `contract.json` in the plugin root as the same contract as data

### Requirement: What the skill says holds everywhere
The skill SHALL state four things: a verb the `tagents` script has no flag for is handed to `tagents-core` unchanged; a JSON verb prints one pretty-printed document on stdout, except `session prompt --events`, which prints one compact JSON line per event and then the outcome; exit codes carry the outcome and are checked before output is parsed; `tagents-core`, `tagents-notify` and `tagents-mcp` must be on `PATH`.

#### Scenario: Common mistakes
- **WHEN** the skill lists the mistakes to avoid
- **THEN** they are trusting a remembered flag, running into a verb the references list but the installed binary lacks (the binaries are older than the plugin), and editing `references/` or `contract.json`, which are generated through `pnpm plugin:gen`

#### Scenario: The forwarding rule
- **WHEN** a session reads the skill
- **THEN** it learns that `tagents session list` and `tagents-core session list` are the same call, as the `cli-dispatch` capability specifies

### Requirement: The okb plugin registers the knowledge MCP server
The manifest of the `okb` plugin SHALL register an MCP server `knowledge`, started as the command `sh` with the argument `${CLAUDE_PLUGIN_ROOT}/scripts/okb-mcp`. Its tools are the four of the `knowledge` capability. A server of the same kind registered by hand with `claude mcp add` SHALL be removed, or the tools appear twice. The `tagents` plugin registers the other server, `tagents`.

#### Scenario: Registered by the manifest
- **WHEN** the plugin is installed and a session starts
- **THEN** a `knowledge` MCP server is started with `sh ${CLAUDE_PLUGIN_ROOT}/scripts/okb-mcp`

#### Scenario: Registered twice
- **WHEN** a hand-made registration of the same server exists as well
- **THEN** its tools appear twice

### Requirement: The server entry falls back to a server of its own
The script `plugins/okb/scripts/okb-mcp` SHALL join the session to the shared server of the `knowledge` capability. When `okb join` exits 0 on empty input it SHALL replace itself with `okb join`. After any other code it SHALL go on to `okb serve` and, when that prints an existing socket and `nc` is available, replace itself with `nc -U` on it, and else run `okb mcp`.

#### Scenario: The native program is installed
- **WHEN** `okb join` exits 0 on empty input
- **THEN** the process the session started is `okb join`, nothing is written to standard error, and no `nc` runs

#### Scenario: Shared server available
- **WHEN** `join` exits 69 or 2, `okb serve` prints an existing socket and `nc` is on `PATH`
- **THEN** the process the session started is `nc -U` on that socket, and nothing is written to standard error

#### Scenario: No shared server
- **WHEN** `join` exits 69 or 2 and `serve` fails or there is no `nc`
- **THEN** the session gets `okb mcp`, and nothing is written to standard error

### Requirement: The server entry without okb says so
When `okb` is not on `PATH` the script `okb-mcp` SHALL write one line to standard error that says okb is not on `PATH` and names `tagents update`, write nothing to standard output and exit 69.

#### Scenario: No okb
- **WHEN** the launcher runs on a machine where `command -v okb` fails
- **THEN** one such line is on standard error, standard output is empty and the exit code is 69 (`tests/knowledge-launcher.sh`)

### Requirement: The plugin registers one session hook
The plugin SHALL register one Claude Code hook, `SessionStart`, in `hooks/hooks.json`, and no status line, because a plugin cannot set a status line. `tagents setup` registers the agent-state hook and the status line in the user's `settings.json` files, as the `claude-settings` capability specifies.

#### Scenario: Nothing hooked
- **WHEN** the plugin's manifest and files are inspected
- **THEN** `hooks/hooks.json` registers `SessionStart` and no other event; `hooks/claude-settings.json` is what `tagents setup` writes into settings files, not a registration Claude Code reads from the plugin, and the hook scripts under `hooks/` reach `~/.claude/hooks` through `install.sh`

### Requirement: Installing tagents
`sh install.sh` from a clone, or `curl -fsSL https://raw.githubusercontent.com/SkuratovichA/tagents/main/install.sh | sh`, SHALL install ONE managed copy in `$TAGENTS_HOME` (default `~/.local/share/tagents`): a clone detached on `origin/main`, made when absent, built with `pnpm install --frozen-lockfile && pnpm build`, not moved while it has local changes. It needs `git`, `node` 22.18 or newer and `pnpm`. The hook and the status line are registered by `tagents setup` (see `claude-settings`).

#### Scenario: Piped from curl
- **WHEN** the one-line `curl … | sh` runs on a machine with no managed copy
- **THEN** the repository is cloned into `~/.local/share/tagents`, built, and the wrappers of the next requirement exist

#### Scenario: A directory that is not a copy
- **WHEN** `$TAGENTS_HOME` exists, holds files and is not a clone
- **THEN** the installer refuses to touch it and exits 1

#### Scenario: Local changes
- **WHEN** the managed copy has local changes and `main` has moved
- **THEN** the copy is not moved and the exit code is 1

#### Scenario: The hook events
- **WHEN** the installer has registered the hook
- **THEN** it is registered for every event `claude-settings` names, with `PreToolUse`, `PostToolUse` and `SubagentStop` as `"async": true` so they never sit in the tool-call path

#### Scenario: The status line
- **WHEN** the installer has configured the status line
- **THEN** its command runs `claude-statusline.sh` from the hooks directory `claude-settings` chooses, which feeds the model column

### Requirement: Prerequisites and the checkout rule
`tagents` SHALL need `tmux`, `fzf`, `jq` and `awk`, and SHALL be written for bash 3.2, the newest bash macOS ships. The `tagents` script is the entry point of a checkout, not a file to copy on its own: the rest lives in `lib/tagents/*.sh` beside the real file, and a lone copy says so and stops, as the `cli-dispatch` capability specifies.

#### Scenario: A lone copy
- **WHEN** `tagents` is copied without `lib/tagents/`
- **THEN** it refuses to run instead of half-working

### Requirement: The parts of the ecosystem
The repository SHALL pair the bash dashboard `tagents` (tmux and fzf) with TypeScript packages: `@tagents/core` (headless sessions and plugins, behind `tagents-core`), `@tagents/telegram` (a typed Bot API client), `@tagents/notify` (desktop notifications), `@tagents/contract` (the contract generator). Plugins are further packages the config names.

#### Scenario: One name reaches all of it
- **WHEN** a user types `tagents plugin list`, `tagents session list` or `tagents doctor`
- **THEN** it works from the dashboard's name, because the verb is forwarded to `tagents-core`

### Requirement: The node commands run with the node that installed them
`install.sh` SHALL write into `tagents-core`, `tagents-notify` and `tagents-mcp`, the three commands it installs that run a node program, the absolute path of the `node` the installing shell finds on its `PATH`, and SHALL write it again on every install and every `tagents update`. Each of the three SHALL run that node while it is an executable file, and otherwise the `node` on the caller's `PATH`.

#### Scenario: A caller whose PATH holds no node
- **WHEN** tagents was installed from a shell that finds node at `/opt/node/bin/node`, and a process whose `PATH` is `/usr/bin:/bin` runs `tagents-core plugin list`
- **THEN** the command runs on `/opt/node/bin/node`

#### Scenario: The pinned node is gone
- **WHEN** the node the commands were installed with has been removed, and a process whose `PATH` finds another node runs `tagents-core`
- **THEN** the command runs on the node found on that `PATH`

#### Scenario: Installed from a shell that finds no node
- **WHEN** the installing shell finds no node on its `PATH`, or finds it by a path that is not absolute
- **THEN** all four commands look node up on the caller's `PATH`

#### Scenario: An update from a shell with another node
- **WHEN** `tagents update` runs from a shell whose `PATH` finds node somewhere else
- **THEN** all four commands run on that node from then on

#### Scenario: The notifier and the tool server
- **WHEN** tagents was installed from a shell that finds node at `/opt/node/bin/node`
- **THEN** `tagents-notify` and `tagents-mcp` each pin that node

### Requirement: An update is finished by the installer of the commit it moves to
When an update moves the managed copy to another commit, `install.sh` SHALL hand the rest of the run to the `install.sh` of that commit, with the same arguments and with `TAGENTS_MOVED_FROM` set to the commit it moved from, so that the build, the return to that commit when the build fails, and the commands, hooks and LaunchAgent come from the new installer in the same run. A commit whose `install.sh` does not take `TAGENTS_MOVED_FROM` is finished by the running installer.

#### Scenario: One update installs what the new installer writes
- **WHEN** the copy stands on a commit whose `install.sh` writes the wrappers one way, and `tagents update` moves it to a commit whose `install.sh` writes them another way
- **THEN** after that one update the command and hook wrappers are written the new way, the update exits 0, reports the move once and leaves no lock behind

#### Scenario: The build of the new commit fails
- **WHEN** an update moves the copy and the build of the new commit fails
- **THEN** the copy is back on the commit it was on, and the update exits 1 and says so

#### Scenario: The new commit's installer does not take the hand-over
- **WHEN** an update moves the copy to a commit whose `install.sh` does not take `TAGENTS_MOVED_FROM`
- **THEN** the running installer builds the copy and writes the wrappers itself, and the update exits 0

### Requirement: The installer writes wrappers, not symlinks
`install.sh` SHALL write a real-file wrapper into `~/.local/bin` for each of `tagents`, `tusage`, `tnotes`, `tagents-core`, `okb`, `tagents-knowledge`, `tagents-notify` and `tagents-mcp`, and one per `hooks/*.sh` into `~/.claude/hooks` or each repeatable `--hooks-dir DIR`; a wrapper runs the same file of the managed copy.

#### Scenario: Two Claude config directories
- **WHEN** `install.sh --hooks-dir ~/.claude/hooks --hooks-dir ~/.claude-work/hooks` runs
- **THEN** both directories hold a wrapper for every hook script

#### Scenario: A file of somebody else's
- **WHEN** `~/.local/bin/tusage` exists and was not written by the installer
- **THEN** it is left as it was, a warning names it, and the exit code is 1

#### Scenario: A hook the project dropped
- **WHEN** an update brings a copy that no longer ships `hooks/old.sh`, and `~/.claude/hooks/old.sh` is a wrapper of the installer
- **THEN** that wrapper is removed

#### Scenario: The commands the tools run
- **WHEN** `install.sh` finishes a build
- **THEN** `tagents-notify` and `tagents-mcp` exist in `~/.local/bin` beside `tagents-core`

### Requirement: The plugin registers the tagents MCP server
The plugin manifest SHALL register the MCP server `tagents`, started as the command `tagents-mcp` with the arguments `--contract ${CLAUDE_PLUGIN_ROOT}/contract.json`. The tools it lists SHALL be those `contract.json` records under `mcp.tagents.tools`.

#### Scenario: Registered by the manifest
- **WHEN** the plugin is installed and a session starts
- **THEN** a `tagents` MCP server is started with `tagents-mcp --contract <plugin root>/contract.json`

#### Scenario: The list is the contract's list
- **WHEN** a client asks the running server for its tools
- **THEN** it receives the names, descriptions, input schemas and annotations that `contract.json` records under `mcp.tagents.tools`

#### Scenario: A server that cannot read its contract
- **WHEN** `tagents-mcp` is started without `--contract`, or with a file that is not a contract
- **THEN** it prints the problem on stderr and exits 2 for a missing option and 1 for an unreadable file, and writes nothing to stdout

### Requirement: The server knows no verb
The server SHALL list one tool for each verb of each structured CLI spec recorded in the contract, except the verbs whose effect is `serve` and the verbs recorded with `"tool": false`, and SHALL contain no knowledge of any verb. It also lists the two tools that find a past session, `sessions_recent` and `sessions_search`, which it answers itself. A verb added to a spec is therefore a tool once the contract is regenerated and the plugin updated.

#### Scenario: A verb in the contract
- **WHEN** `contract.json` records a verb that is not `serve`
- **THEN** the server lists a tool for it, whatever the verb is

#### Scenario: A verb that serves
- **WHEN** `contract.json` records a verb with the effect `serve`
- **THEN** the server lists no tool for it

#### Scenario: A verb that is not for a model
- **WHEN** `contract.json` records a verb with `"tool": false`, such as `tagents-core session prompt`
- **THEN** the server lists no tool for it, and the verb stays in the `cli` section of the contract and in the references

### Requirement: A tool is named after its verb
The tool of a verb SHALL be named `<program>_<words of the verb>`: the program name without its `tagents-` prefix, then each word without leading dashes, every run of other characters becoming one underscore. Two verbs that would give the same name SHALL stop the generator.

#### Scenario: Names
- **WHEN** the verbs `session list` of `tagents-core`, `send` of `tagents-notify` and `--window` of the script are listed
- **THEN** the tools are `core_session_list`, `notify_send` and `tagents_window`

### Requirement: A tool says what it starts in its first words
The description of a tool SHALL be the verb's summary as one sentence. A verb that starts a Claude session, a window, a service or a Claude turn SHALL open its summary with `starts`, `opens`, `runs` or `installs`, because the description is what Claude Code shows when it asks the user to allow the call.

#### Scenario: What the permission prompt shows
- **WHEN** a client asks the user to allow `tagents_new` or `tagents_window`
- **THEN** the description it shows begins with what the call starts

### Requirement: A tool's arguments are the verb's own
The input schema of a tool SHALL have one property for each positional of the verb, named after its placeholder in lower case (an array of strings for `<words…>`, a string otherwise), one for each option typed as the option is, and `required` listing the required ones, and no other property. A call SHALL pass each string option as `--name=value`, a boolean option as `--name` when it is true and not at all when it is false, and then the positionals, each as one word of its own.

#### Scenario: A value that starts with a dash
- **WHEN** `notify_send` is called with the `title` `--x`
- **THEN** the verb receives `--title=--x`, so the value stays a value

#### Scenario: A value with a newline or an equals sign
- **WHEN** `notify_send` is called with a `title` of `a=b` and a newline, and message words that hold a newline
- **THEN** the verb receives the title as the one word `--title=a=b` and a newline, and each message word as one word of its own, so nothing is split or joined on the way

### Requirement: Arguments are checked before anything runs
A call with an argument the schema does not list, a missing required argument, an argument of the wrong type, a positional that starts with a dash or an argument holding a NUL byte SHALL be refused with the exit `usage` (2) of the verb's program, and nothing SHALL run. A NUL byte is refused because the operating system cannot start a program with one in its arguments, and the refusal is an answer, not a failure of the call.

#### Scenario: A message that looks like a flag
- **WHEN** `notify_send` is called with the message words `--title`
- **THEN** the call is refused with an error saying the argument starts with a dash and nothing is run

#### Scenario: A NUL byte
- **WHEN** `notify_send` is called with a message word that holds a NUL byte
- **THEN** the call is refused with exit 2 and an error saying the argument contains a NUL byte, and nothing is run

#### Scenario: A required argument is missing
- **WHEN** `tagents_window` is called with a `dir` and no `command`
- **THEN** the call fails with exit 2 and an error naming `command`, and nothing is run

### Requirement: A call answers with how the verb ended
A call SHALL run the verb's program from `PATH` with the server's own environment and no standard input, and answer with one JSON document holding `exit`, `outcome`, `stdout` and `stderr`. `outcome` is the name of the code in the program's exit table, or `exit <n>` when it has none, or `cancelled` for a call that was stopped; `stdout` is parsed when it is a JSON document and is text otherwise. An exit code other than 0 SHALL make the answer an error.

#### Scenario: A verb that fails
- **WHEN** `core_session_last` is called with a reference that does not exist and the verb exits 1
- **THEN** the answer is an error whose document holds `"exit": 1`, `"outcome": "error"` and the message on stderr

#### Scenario: A verb that prints JSON
- **WHEN** `core_plugin_list` is called with `json` true
- **THEN** the answer's `stdout` is the parsed document, not a string

### Requirement: A call's output is capped in bytes
Each of `stdout` and `stderr` SHALL be kept to its first 262144 bytes (256 KiB), counted in bytes and cut before the character the cap falls in, so the text stays valid UTF-8. A cut stream SHALL end with a line `[output cut at 262144 bytes]`, the document SHALL say `"truncated": true`, and a cut `stdout` is text and is not parsed as JSON.

#### Scenario: Output over the cap
- **WHEN** a verb prints 300 KiB of text on stdout
- **THEN** `stdout` holds the first 262144 bytes, ends with the line `[output cut at 262144 bytes]`, and the document says `"truncated": true`

#### Scenario: The cap falls inside a character
- **WHEN** a verb prints three-byte characters and the 262144th byte is the second byte of one
- **THEN** that character is not in `stdout`, no replacement character stands in for it, and what precedes it is whole

### Requirement: A call is bounded in time
A verb that has not ended after five minutes SHALL be stopped as the requirement that nothing outlives a call says, and answered as exit 4, outcome `timeout`. A program that is not on `PATH` SHALL be answered as exit 1 with its name in `stderr`.

#### Scenario: A program that is not installed
- **WHEN** `notify_send` is called and `tagents-notify` is not on `PATH`
- **THEN** the answer is an error with exit 1 whose `stderr` says `tagents-notify is not on PATH`

#### Scenario: A verb that does not end
- **WHEN** a verb has not ended after five minutes
- **THEN** the answer is an error with exit 4 and outcome `timeout`, and nothing the verb started is left running

### Requirement: A call stops everything it started
The server SHALL start each program as the leader of a process group of its own. When a call is stopped, by the timeout or by the cancellation of its request, the whole group SHALL be sent SIGTERM and, after a grace of two seconds, SIGKILL. A stopped call is answered as an error with outcome `cancelled`, and a request cancelled before its program started SHALL not start it.

#### Scenario: The client cancels a call
- **WHEN** a client cancels a request whose program has started another process
- **THEN** both processes are gone within the grace

#### Scenario: A program that ignores SIGTERM
- **WHEN** a call is stopped and its program ignores SIGTERM
- **THEN** the program is still running when the grace begins and is killed with SIGKILL when it ends

#### Scenario: Cancelled before it started
- **WHEN** a request that was already cancelled reaches the server
- **THEN** the program is not started

### Requirement: What a program leaves behind dies with it
When a program has exited, whatever is left in its process group SHALL be killed at once. The call SHALL wait for the program's output pipes for a moment only after the exit, so that a process which left the group and holds them cannot keep the call open.

#### Scenario: A grandchild holds the pipes
- **WHEN** a program exits at once and leaves a process running that holds its stdout
- **THEN** the call is answered with the program's own exit within a moment of that exit, and the process it left is gone

### Requirement: The server's end is the end of its calls
When the server's standard input closes, or the server receives SIGTERM, SIGINT or SIGHUP, it SHALL stop every call in flight as above and exit once they have ended.

#### Scenario: The session closes
- **WHEN** Claude Code closes the server's standard input while a call is running
- **THEN** the program of the call and everything it started are gone, and the server exits

#### Scenario: The server is signalled
- **WHEN** the server receives SIGTERM, SIGINT or SIGHUP while a call is running
- **THEN** the program of the call and everything it started are gone, and the server exits

### Requirement: A verb that needs tmux is refused without it
A verb recorded with `requires: tmux` SHALL be refused by the server, without running it, when the server's environment has no `TMUX`: the answer is an error with exit `refused` (3) and a message saying that the tool opens windows in the tmux server it runs in and none is there. The tmux server a call opens a window in SHALL be the one that environment names, never another one.

#### Scenario: A server outside tmux
- **WHEN** `tagents_new` is called by a Claude Code session that was not started in tmux
- **THEN** the answer is an error with exit 3 saying a tmux server is needed, and no process is started

#### Scenario: A server inside tmux
- **WHEN** `tagents_window` is called by a session running in a tmux pane
- **THEN** the window is opened in that pane's tmux server

### Requirement: Permissions stay with the user
The plugin SHALL register no allow rule and SHALL write nothing to any Claude Code settings file. Claude Code's own prompt for each tool is the guard.

#### Scenario: A listing is not a permission
- **WHEN** the plugin is installed
- **THEN** no settings file under any Claude config directory has changed

### Requirement: A tool may default an option its verb leaves off
A boolean option that a verb's spec lists in `toolDefaults` SHALL appear in the tool's input schema with that `default`, and a call that leaves the option out SHALL run the verb as if the caller had given that value. A caller who gives the other value SHALL get it. `tagents_new`, `tagents_window` and `tagents_project_new` SHALL default `detach` to true, so a window opened by a tool is not selected and takes the screen from nobody.

#### Scenario: The default applies
- **WHEN** `tagents_window` is called with a `dir` and a `command` and no `detach`
- **THEN** the verb receives `--detach`, and the new window is not selected

#### Scenario: The caller chooses
- **WHEN** `tagents_window` is called with `detach` false
- **THEN** the verb receives no `--detach`, and the new window is selected as for a human at the CLI

#### Scenario: The schema says so
- **WHEN** a client lists `tagents_new` or `tagents_project_new`
- **THEN** its `detach` property is a boolean whose default is true

### Requirement: A contract from a newer generator still serves
The server SHALL read `contract.json` so that a verb with an effect it does not know is served as a verb with no effect, and a key it does not know is ignored, and neither SHALL take any tool away. A file that is not JSON or has no `cli` section SHALL still stop the server with the reason on stderr.

#### Scenario: An effect nobody has heard of
- **WHEN** the contract records a verb with the effect `quarantine`
- **THEN** the server lists its tool with the annotations of a verb that declares no effect

#### Scenario: A key nobody has heard of
- **WHEN** the contract holds a key on a verb that this server does not read
- **THEN** the tool is listed as it would be without the key

### Requirement: A tool carries the annotations of its verb's effect
`read` SHALL give `readOnlyHint` true and `openWorldHint` false. `write` SHALL give `readOnlyHint` false, `destructiveHint` false and `openWorldHint` false; `spawn` the same with `openWorldHint` true; `destructive` `readOnlyHint` false, `destructiveHint` true and `openWorldHint` false. A verb with no effect SHALL give `readOnlyHint` false and nothing else.

#### Scenario: A new session is not read-only
- **WHEN** a client lists `tagents_new`
- **THEN** its annotations say it is not read-only and reaches outside

#### Scenario: A verb nobody classified
- **WHEN** a client lists a tool whose verb declares no effect
- **THEN** its annotations are `readOnlyHint` false and nothing else

### Requirement: The skill says how to use the tools
The hand-written part of `skills/tagents/SKILL.md` SHALL have a section "Using the tools" saying which tool notifies, which opens a Claude session, a plain window or a project, that several `tagents_new` calls open several sessions, that the window and project tools need tmux, that Claude Code asks before each call, and how a project's main chat is handed its task. It SHALL NOT repeat the flags of the verbs, which `references/` holds.

#### Scenario: When the skill applies to the new tools
- **WHEN** a session is asked to send a desktop notification, to open another Claude Code session, to make a project or to run a command in a tmux window
- **THEN** the skill's description matches the task

#### Scenario: Asked to start the day
- **WHEN** the user asks a session to open several projects on their accounts
- **THEN** the skill leads it to one `tagents_new` call per project, each with its directory and profile

#### Scenario: Asked to make a project with a task
- **WHEN** the user tells a session to make a project for a directory and give it a task
- **THEN** the skill leads it to `tagents_project_new` with `dir` and `name`, a message with the task to the project's address, a subscription to its idle notice, and the end of its turn

### Requirement: The installer writes only over its own files
`install.sh` SHALL write a wrapper only over a symlink or a file with the installer's marker line; any other file is left alone with a warning and exit 1 at the end. A wrapper whose hook the project dropped is removed.

#### Scenario: A symlink in the way
- **WHEN** `~/.local/bin/tusage` is a symlink to a file of an earlier checkout
- **THEN** it is replaced by a wrapper, and the file it pointed at is untouched

### Requirement: The bash scripts do not need the workspace
The bash scripts SHALL neither import nor need the TypeScript workspace.

#### Scenario: A script runs without a build
- **WHEN** `tagents` runs from a copy that holds only the script and `lib/tagents`, with no `packages/` and no `node_modules`
- **THEN** it dispatches the verbs and forwards their flags to the `tagents-core` on the `PATH`, answers its own flags and refuses an unknown one, and with no `tagents-core` on the `PATH` it exits 2 and says so

### Requirement: The tagents-mcp command runs the native server when the binary is installed
When `$TAGENTS_HOME/target/release/tagents-core` is an executable file at install time, the `tagents-mcp` wrapper SHALL run it as `tagents-core mcp` with the wrapper's arguments after the word, whatever version it says, and otherwise, or when the binary is gone or not executable at run time, SHALL run the node CLI with the word `mcp` before the arguments, which answers the needs-binary line and exit 69. The pinned node SHALL be handed over as for `tagents-core`.

#### Scenario: The binary is installed
- **WHEN** the binary is installed and `tagents-mcp a b` runs
- **THEN** the binary receives `mcp a b` (`tests/install.sh` section 14)

#### Scenario: Arguments with a space or empty
- **WHEN** `tagents-mcp "a b" ""` runs over an installed binary
- **THEN** the binary receives the word and each argument whole (`tests/install.sh` section 13)

#### Scenario: The binary vanishes after the install
- **WHEN** the file is removed or loses its executable bit
- **THEN** the same wrapper runs `node packages/core/dist/cli/main.js mcp`, which exits 69 with the needs-binary line (`tests/install.sh` section 13)

### Requirement: The tagents-mcp wrapper without a binary is the node wrapper
With no executable binary at install time the installer SHALL write the `tagents-mcp` wrapper so that its last line runs the node CLI with `mcp`, and `plugin.json` SHALL register the same command, `tagents-mcp --contract ${CLAUDE_PLUGIN_ROOT}/contract.json`, in both cases.

#### Scenario: No binary
- **WHEN** the installer runs on a machine without the binary
- **THEN** `tagents-mcp a b` runs `packages/core/dist/cli/main.js mcp a b` (`tests/install.sh` section 13)

### Requirement: A machine with no release keeps the node server
A failed or refused fetch and a version without a release SHALL leave the installed binary in place and say so; with no binary at all the installer SHALL warn which verbs will not work. No path of the fetch removes a binary unless `TAGENTS_NO_NATIVE=1` asks for it, and that variable SHALL remove only a prebuilt binary carrying its release marker, never one built on the machine. The name is kept for the archive; what the machine keeps is the binary.

#### Scenario: No release for the version
- **WHEN** the installer runs on a copy whose version has no release, over an installed binary
- **THEN** the binary stays, the wrappers name it, and one line says the old binary is kept (`tests/install.sh` section 14)

#### Scenario: No release and no binary
- **WHEN** the installer runs on a copy whose version has no release and the machine has no binary
- **THEN** one warning names the verbs that will not work and the two ways to get a binary (`tests/install.sh`)

#### Scenario: Native disabled
- **WHEN** the installer runs with `TAGENTS_NO_NATIVE=1` over an installed prebuilt binary
- **THEN** the binary is removed (`tests/install.sh` section 14)

#### Scenario: Native disabled over a binary built on the machine
- **WHEN** the installer runs with `TAGENTS_NO_NATIVE=1` over a binary built on the machine, with no release marker
- **THEN** the binary is not removed (`tests/install.sh`, "a binary built by hand is not ours")

### Requirement: The tagents-core wrapper runs a Rust binary built before the install
When `$TAGENTS_HOME/target/release/tagents-core` is an executable file at the time of the install, the `tagents-core` wrapper SHALL run it, with the node it pinned passed on as `TAGENTS_NODE`, for as long as it is an executable file, and the node CLI otherwise. Both files belong to the managed copy, so the wrapper runs nothing outside it, and the installer never builds that binary.

#### Scenario: A Rust binary built before the install
- **WHEN** `$TAGENTS_HOME/target/release/tagents-core` is executable when the installer runs, and `tagents-core sessions recent` is run
- **THEN** the wrapper runs that binary with the whole argument list, its exit code is the result, and `TAGENTS_NODE` holds the node the installer pinned

#### Scenario: The Rust binary is gone
- **WHEN** the binary the wrapper names has been removed, or replaced by a directory or by a file without the executable bit, after the install
- **THEN** the wrapper runs the node CLI exactly as the wrapper of an install with no Rust binary does

#### Scenario: A Rust binary that cannot run
- **WHEN** a file that is executable but cannot run, because its interpreter is missing, sits at `target/release/tagents-core` when the installer runs
- **THEN** the installed wrapper names it and runs it, and the failure to run it is an error and never a fallback to the node CLI

### Requirement: Without a usable Rust binary the wrapper is the plain one
When `$TAGENTS_HOME/target/release/tagents-core` is not an executable file at the time of the install, whether it does not exist, lacks the executable bit or is a directory, the `tagents-core` wrapper SHALL be byte for byte the plain wrapper, which runs the node CLI and names no Rust binary.

#### Scenario: No Rust binary
- **WHEN** the installer runs and `$TAGENTS_HOME/target/release/tagents-core` does not exist
- **THEN** every wrapper it writes is the plain one, which runs the node CLI and names no Rust binary

#### Scenario: A file without the executable bit
- **WHEN** a file without the executable bit sits at `$TAGENTS_HOME/target/release/tagents-core` when the installer runs
- **THEN** the plain wrapper is written, which runs the node CLI and names no Rust binary

#### Scenario: A directory where the Rust binary would be
- **WHEN** a directory sits at `$TAGENTS_HOME/target/release/tagents-core` when the installer runs
- **THEN** the plain wrapper is written, which runs the node CLI and names no Rust binary

### Requirement: The tagents-notify command runs the native service for run when the binary is installed
When `$TAGENTS_HOME/target/release/tagents-core` is an executable file at install time, the `tagents-notify` wrapper SHALL run it as `tagents-core notify run` when its arguments are exactly `run`, and in every other case, or when the binary is gone or not executable at run time, SHALL run the node program with the wrapper's arguments, which for `run` answers the needs-binary line and exit 69. The pinned node SHALL be handed over as for `tagents-core`.

#### Scenario: The binary is installed
- **WHEN** the binary is installed and `tagents-notify run` runs
- **THEN** the binary receives `notify run` (`tests/install.sh`)

#### Scenario: Any other arguments
- **WHEN** `tagents-notify status`, `tagents-notify run extra` or `tagents-notify` runs over an installed binary
- **THEN** the node program receives the arguments whole (`tests/install.sh`)

#### Scenario: The binary vanishes after the install
- **WHEN** the file is removed or loses its executable bit
- **THEN** the same wrapper runs the node program, and `run` ends with exit 69 (`tests/install.sh`)

#### Scenario: A binary of another version
- **WHEN** the binary in the tree says a version other than the checkout's
- **THEN** the wrapper still names it: a stale binary is better than none (`tests/install.sh`)

### Requirement: The tagents-notify wrapper without a binary is the node wrapper
With no executable binary at install time the installer SHALL write the `tagents-notify` wrapper with no line that names a binary, so that its one command is the `exec` of the node program with the wrapper's arguments, and every verb of `tagents-notify` other than `run` SHALL reach the node program in both cases.

#### Scenario: No binary
- **WHEN** the installer runs on a machine without the binary
- **THEN** `tagents-notify` is the node wrapper and `tagents-notify run` answers the needs-binary line with exit 69 (`tests/install.sh`)

### Requirement: A machine with no release keeps the node service
A failed or refused fetch and a version without a release SHALL leave the `tagents-notify` wrapper naming the binary the machine already has, and `TAGENTS_NO_NATIVE=1` SHALL remove only a prebuilt binary, as "A machine with no release keeps the node server" says. A LaunchAgent that names the wrapper starts the binary's service.

#### Scenario: No release for the version
- **WHEN** the installer runs on a copy whose version has no release, over an installed binary
- **THEN** `tagents-notify run` still runs the binary (`tests/install.sh`)

#### Scenario: Native disabled over a binary built on the machine
- **WHEN** the installer runs with `TAGENTS_NO_NATIVE=1` over a binary built on the machine, with no release marker
- **THEN** the binary is not removed (`tests/install.sh`, "a binary built by hand is not ours")

#### Scenario: Native disabled
- **WHEN** the installer runs with `TAGENTS_NO_NATIVE=1` over an installed prebuilt binary
- **THEN** the binary is removed and `tagents-notify run` gives the needs-binary line (`tests/install.sh` section 14)

### Requirement: The server entry names the failure of the native program
After `okb join` exits with a code other than 0, 69 and 2, the script `okb-mcp` SHALL write one line naming the code to its standard error before it goes on to `okb serve` and `okb mcp`. After 0, 69 and 2 it SHALL write nothing.

#### Scenario: The native program failed
- **WHEN** `join` exits 1, 3 or 127
- **THEN** exactly one line naming that code is written to standard error, and the script goes on to `okb serve` and `okb mcp` (`tests/knowledge-launcher.sh`)

### Requirement: Node answers a retired verb with the needs-binary line
The node CLI SHALL answer `session`, `sessions` (any word after it), `doctor`, `plugin add`, `plugin remove`, `plugin new` and `mcp`, which the file `spec/cli/tagents-core.json` marks `impl: "rust"`, with one line on standard error that names `tagents update` and `cargo build --release -p tagents-core`, nothing on standard output and exit 69. The set SHALL be read from the file, so it cannot drift from it. `tagents-notify run` SHALL answer the same way.

#### Scenario: A machine with no binary
- **WHEN** `node packages/core/dist/cli/main.js session list` runs
- **THEN** one line names `tagents update` and `cargo build --release -p tagents-core`, and the exit code is 69 (`packages/core/test`)

#### Scenario: A verb node still hosts
- **WHEN** `plugin list` or an unknown word runs
- **THEN** node answers it as before

### Requirement: A LaunchAgent written before the wrapper existed still starts the service
`node packages/notify/dist/main.js run` SHALL start `target/release/tagents-core notify run` as a child with inherited standard streams and pass SIGTERM and SIGINT on, or print the needs-binary line and exit 69 when the binary is missing. `tagents notify install` SHALL always write the `tagents-notify` wrapper into the plist, and `run` SHALL not be a node service any more.

#### Scenario: The binary is there
- **WHEN** the old command runs and the binary exists
- **THEN** the child runs with the same standard streams and its exit code is the command's (`packages/notify/test/run-binary.test.ts`)

#### Scenario: No binary
- **WHEN** the old command runs and the binary is missing
- **THEN** the needs-binary line is written and the exit code is 69 (`packages/notify/test/commands.test.ts`)

### Requirement: The okb command runs the native binary
When `$TAGENTS_HOME/target/release/okb` is an executable file at install time, the installer SHALL write an `okb` wrapper into `~/.local/bin` that runs it with the wrapper's arguments, whole. With no executable binary the wrapper SHALL print one line on standard error that names `tagents update` and `cargo build --release -p okb`, nothing on standard output, and exit 69. The wrapper SHALL NOT read `TAGENTS_NO_NATIVE` when it runs.

#### Scenario: The binary is installed
- **WHEN** the binary is installed and `okb search x`, `okb join` or `okb serve --idle 30` runs
- **THEN** the binary receives those arguments whole (`tests/install.sh`)

#### Scenario: No binary
- **WHEN** the installer runs on a machine without the binary and `okb join` runs
- **THEN** it exits 69, writes the needs-binary line and starts no other program (`tests/install.sh`)

#### Scenario: The binary vanishes after the install
- **WHEN** the file is removed or loses its executable bit
- **THEN** every call of the wrapper gives the needs-binary line and exit 69 (`tests/install.sh`)

### Requirement: The installer provides the okb binary
The installer SHALL fetch the `okb` binary from the release of the checkout's version in the way it fetches `tagents-core`, from the archive `okb-<version>-<triple>.tar.gz` of that release. The installer SHALL NOT run cargo: with no release for the version, or with an archive that fails its checksum, it keeps the `okb` it already has, warns, and still installs the other binary; building it is `cargo build --release -p okb` by hand.

#### Scenario: A release exists
- **WHEN** the installer runs on a copy whose version has a release
- **THEN** `target/release/okb` is the binary of that release and `okb --version` says the version (`tests/install.sh`)

### Requirement: The tagents-knowledge command is okb
The `tagents-knowledge` wrapper SHALL write one line to standard error that says the name is now `okb` and goes away in the next release, then run `okb` with the arguments, whole, so that its exit code and standard output are okb's and a plugin installed before the split, a script and a person who types the old name keep working.

#### Scenario: The old name
- **WHEN** `tagents-knowledge serve --idle 30` or `tagents-knowledge search x` runs over an installed binary
- **THEN** `okb` receives `serve --idle 30` or `search x`, whole (`tests/install.sh`)

#### Scenario: A plugin that predates the split
- **WHEN** the plugin's launcher calls `tagents-knowledge join`, `serve` or `mcp`
- **THEN** the call is okb's, with the one line on standard error, and the launcher's fallbacks behave as before (`tests/knowledge-launcher.sh`)

### Requirement: The launcher lives in the plugin
The launcher the `okb` manifest starts SHALL be the script `scripts/okb-mcp` inside `plugins/okb`, so that it is shipped with that plugin, and the plugin SHALL have no `bin/` folder. The digest of the plugin SHALL cover the launcher.

#### Scenario: The manifest names the launcher
- **WHEN** `plugins/okb/.claude-plugin/plugin.json` is read
- **THEN** the `knowledge` server runs `sh ${CLAUDE_PLUGIN_ROOT}/scripts/okb-mcp` and the file exists (`packages/contract` tests)

#### Scenario: The validator reads the plugin
- **WHEN** `claude plugin validate plugins/okb --strict` runs
- **THEN** it exits 0, because no file sits in a `bin/` folder

### Requirement: okb is a plugin of its own and tagents depends on it
The marketplace SHALL list a second plugin `okb`, whose manifest is `plugins/okb/.claude-plugin/plugin.json` and which registers the MCP server `knowledge` through `plugins/okb/scripts/okb-mcp`. The `tagents` plugin SHALL declare `"dependencies": ["okb"]` with no version range and register the MCP server `tagents` only. `claude plugin validate --strict` SHALL accept both manifests. 

#### Scenario: One install brings both
- **WHEN** `claude plugin install tagents@tagents` runs
- **THEN** the `okb` plugin is installed as well and the tools `mcp__plugin_okb_knowledge__knowledge_search`, `knowledge_get`, `knowledge_list` and `knowledge_usage` exist (CI `claude plugin validate`, `tests/knowledge-launcher.sh`)

#### Scenario: The okb plugin alone
- **WHEN** only `okb@tagents` is installed
- **THEN** the knowledge tools work and no tagents tool exists

### Requirement: The default build trusts the system CA store
Before the default build, `install.sh` SHALL add `--use-system-ca` to `NODE_OPTIONS` when the `node` on `PATH` accepts that flag, so a TLS proxy whose CA is in the operating system's store does not fail the registry fetches. It SHALL NOT add the flag twice. An overridden build (`TAGENTS_BUILD_CMD`) SHALL run with the environment as before, and the installer SHALL start no node for it.

#### Scenario: A node that accepts the flag
- **WHEN** the default build runs and `node --use-system-ca -e 0` exits 0
- **THEN** the build sees `--use-system-ca` in `NODE_OPTIONS`, after any options the caller had set

#### Scenario: The flag is already there
- **WHEN** the default build runs and `NODE_OPTIONS` already holds `--use-system-ca`
- **THEN** the build sees `--use-system-ca` once

#### Scenario: A node that refuses the flag
- **WHEN** the default build runs and `node --use-system-ca -e 0` exits non-zero
- **THEN** the build sees `NODE_OPTIONS` as the caller left it

#### Scenario: An overridden build
- **WHEN** `TAGENTS_BUILD_CMD` is set
- **THEN** the installer starts no node for this
- **AND** the build sees `NODE_OPTIONS` as the caller left it

### Requirement: The plugin gives a main chat and a lead the project-chats skill
The plugin SHALL ship the skill `project-chats` in `skills/project-chats/SKILL.md`; its description SHALL say it is for a main chat or a lead of a project, before handing work to another chat, waiting for one, answering where things stand, or closing one.

#### Scenario: What it teaches
- **WHEN** a main chat or a lead loads it
- **THEN** it says when a chat is better than a subagent, how to write a brief and start a chat, to subscribe to its idle notice, how to read `tagents tree`, to check a report and when to close a chat

### Requirement: The session hook tells a chat of a project its role
When `$TA_ROLE` is `main`, `lead` or `worker`, the SessionStart hook SHALL print after its usual text and an empty line one paragraph naming the role, project, address and parent; with a readable brief copy a lead's and a worker's names it; a main chat's and a lead's names the skill `project-chats`. The values are printed, never evaluated, and no process is started.

#### Scenario: A lead
- **WHEN** `TA_ROLE=lead` with a parent, an address and a readable brief copy under the state directory
- **THEN** the paragraph has the parent, the address, the brief's path and the skill's name

#### Scenario: A worker, or no brief copy
- **WHEN** `TA_ROLE=worker`, or the brief copy cannot be read
- **THEN** a worker's paragraph names neither the skill nor `tagents tree`, and without a copy there is no sentence about a brief

#### Scenario: No role
- **WHEN** `TA_ROLE` is unset or anything else, or the session is headless or outside a pane
- **THEN** the output is what it was before, byte for byte

### Requirement: The plugin's tools make a project and run its chats
The plugin's server SHALL offer `tagents_project_new`, `tagents_project_list`, `tagents_project_forget`, `tagents_spawn`, `tagents_close` and `tagents_tree`, each running the verb of the script of that name with the arguments the call gives. `tagents_project_new` SHALL require `dir` and take `name` and `profile`; `tagents_spawn` SHALL require `role`, `title` and `brief`; `tagents_close` SHALL require `address`.

#### Scenario: A project is made
- **WHEN** `tagents_project_new` is called with `dir` and `name` inside tmux
- **THEN** the answer is exit 0 with the name, the pane and where it is, tab-separated, a tmux session of that name exists and `tagents_project_list` names it

#### Scenario: The same name again
- **WHEN** `tagents_project_new` is called with a name that is a project already
- **THEN** the answer is exit 1 and no second session is made

#### Scenario: A profile without a name
- **WHEN** `tagents_project_new` is called with `profile` and no `name`
- **THEN** the call is refused with a message that `profile` needs `name` before it, and nothing is started

### Requirement: A verb run by a tool finds its caller in the server's environment
A tool's verb SHALL run with the server's own environment, so `spawn`, `close` and `tree`, which find their caller by `TMUX_PANE`, act as the chat whose Claude Code started the server, and a server started from any other pane is refused by the verb itself.

#### Scenario: A chat is spawned, listed and closed
- **WHEN** a server started in the environment of a project's main chat is asked for `tagents_spawn` with role worker, a title and a brief, then `tagents_tree`, then `tagents_close` with the address
- **THEN** the first answers exit 0 with the address, the pane and where it is, the second lists the chat, and the third prints `closed` and the address

#### Scenario: A server of no chat
- **WHEN** `tagents_spawn` is called by a server whose pane is no chat of a project
- **THEN** the verb's own refusal comes back with exit 1 and nothing is started

### Requirement: The installer brings the installed plugins to the copy's versions
Every run of the installer that installs SHALL run `tagents setup --plugins`, which reads the marketplace and each plugin's version from the managed copy and, in every Claude Code config directory, updates each installed entry older than the copy, in the scope it is installed in. An entry newer than the copy, an entry of scope `managed` and an entry whose project folder is gone SHALL be left alone.

#### Scenario: A plugin is behind
- **WHEN** `~/.claude` holds `okb@tagents` at 0.3.0 and the copy holds 0.3.3
- **THEN** the marketplace is refreshed once for that directory, `claude plugin update okb@tagents --scope user` runs, and one line says `0.3.0 -> 0.3.3`
- **THEN** a last line says that sessions started before this keep the old plugin until they are restarted

#### Scenario: Everything is current
- **WHEN** every installed plugin is at the copy's version
- **THEN** only `claude plugin list --json` is run, one line says the plugins are up to date, and the exit code is 0

#### Scenario: A plugin is not installed
- **WHEN** a config directory holds none of the marketplace's plugins
- **THEN** nothing is installed there and the exit code is 0

#### Scenario: There is no claude
- **WHEN** `claude` is not on `PATH`
- **THEN** one line says the plugins were not looked at, and the exit code is 0

#### Scenario: An entry ahead of the copy
- **WHEN** an entry is at 0.100.0 and the copy holds 0.22.2
- **THEN** one line says it is ahead of the copy's version and left alone, no update is called, and the exit code is 0, with and without `--check`

#### Scenario: A managed entry
- **WHEN** an entry of scope `managed` is behind the copy
- **THEN** it is not counted behind, no update is called, and the exit code is 0

#### Scenario: A project folder that is gone
- **WHEN** the only entry behind is of scope `project` or `local` and its folder no longer exists
- **THEN** one line says the folder is gone and the entry is skipped, there is no marketplace update, and the exit code is 0, with and without `--check`

#### Scenario: The mode fails
- **WHEN** `tagents setup --plugins` exits 1 during an install
- **THEN** the installer finishes everything else, prints that the plugins were not all brought up to date and names `tagents setup --plugins`, and exits 1

#### Scenario: A check
- **WHEN** `install.sh --check` runs
- **THEN** `tagents setup --plugins` does not run
