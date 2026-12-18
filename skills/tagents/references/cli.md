# CLI reference

This file is generated from the code by `pnpm plugin:gen`. Do not edit it by hand: change the code and regenerate.

## tagents-core

### Exit codes

| Code | Outcome |
|---|---|
| 0 | ok |
| 1 | error |
| 2 | usage |
| 3 | refused |
| 4 | timeout |

### session open

prepares a headless Claude session for a directory and prints its SessionRef as JSON; no process starts until a prompt is sent to it

CLI only: no tool runs this verb.

Usage: `tagents-core session open --cwd <cwd> [--label <label>] [--model <model>] [--effort <effort>] [--resume <resume>] [--system-prompt-file <system-prompt-file>] [--mcp-config <mcp-config>] [--config-dir <config-dir>] [--no-config-dir] [--skip-permissions]`

| Flag | Type | Required | Repeatable |
|---|---|---|---|
| `--cwd` | string | yes | no |
| `--label` | string | no | no |
| `--model` | string | no | no |
| `--effort` | string | no | no |
| `--resume` | string | no | no |
| `--system-prompt-file` | string | no | no |
| `--mcp-config` | string | no | no |
| `--config-dir` | string | no | no |
| `--no-config-dir` | boolean | no | no |
| `--skip-permissions` | boolean | no | no |

### session prompt

runs one Claude turn: sends the prompt to a session, waits for the answer and prints the TurnOutcome as JSON; with --events, NDJSON events with the outcome last

CLI only: no tool runs this verb.

Usage: `tagents-core session prompt <ref-json-or-id> <text> [--timeout <timeout>] [--warn-before <warn-before>] [--events]`

| Flag | Type | Required | Repeatable |
|---|---|---|---|
| `--timeout` | string | no | no |
| `--warn-before` | string | no | no |
| `--events` | boolean | no | no |

### session last

prints the last assistant text of a session and when it came, as JSON, or null

Tool: `core_session_last`

Usage: `tagents-core session last <ref-json-or-id>`

This verb takes no flags.

### session list

prints the known sessions as a JSON array of SessionRef, filtered by label and state

Tool: `core_session_list`

Usage: `tagents-core session list [--label <label>] [--state <state>…]`

| Flag | Type | Required | Repeatable |
|---|---|---|---|
| `--label` | string | no | no |
| `--state` | string | no | yes |

### session abort

stops the process of a session that has no pane and prints whether it did, with the id and pid, as JSON; a session in a tmux pane is refused with exit 3

CLI only: no tool runs this verb.

Usage: `tagents-core session abort <ref-json-or-id>`

This verb takes no flags.

### sessions recent

prints the most recent transcripts as text

CLI only: no tool runs this verb.

Usage: `tagents-core sessions recent [N]`

This verb takes no flags.

### sessions search

prints the transcripts that match the words, as text

CLI only: no tool runs this verb.

Usage: `tagents-core sessions search <words…>`

This verb takes no flags.

### sessions show

prints the full text of one transcript, picked by id prefix

Tool: `core_sessions_show`

Usage: `tagents-core sessions show <id-prefix>`

This verb takes no flags.

### plugin list

lists the configured plugins and what each offers, as lines or with --json one JSON document

Tool: `core_plugin_list`

Usage: `tagents-core plugin list [--json]`

| Flag | Type | Required | Repeatable |
|---|---|---|---|
| `--json` | boolean | no | no |

### plugin add

validates a package manifest and writes the plugin into the config

CLI only: no tool runs this verb.

Usage: `tagents-core plugin add <package-or-path> [--name <name>]`

| Flag | Type | Required | Repeatable |
|---|---|---|---|
| `--name` | string | no | no |

### plugin remove

takes one plugin entry back out of the config

Tool: `core_plugin_remove`

Usage: `tagents-core plugin remove <name>`

This verb takes no flags.

### plugin new

scaffolds a package that is already a plugin

Tool: `core_plugin_new`

Usage: `tagents-core plugin new <name> [--dir <dir>]`

| Flag | Type | Required | Repeatable |
|---|---|---|---|
| `--dir` | string | no | no |

### doctor

prints the node version, the state directory, the config file and whether claude is on PATH

Tool: `core_doctor`

Usage: `tagents-core doctor`

This verb takes no flags.

### mcp

serves the tools of a contract file to an MCP client over stdin and stdout until the client closes them

CLI only: no tool runs this verb.

Usage: `tagents-core mcp --contract <contract>`

| Flag | Type | Required | Repeatable |
|---|---|---|---|
| `--contract` | string | yes | no |

### notify run

runs the notification service in this process until a signal stops it: it follows the event stream of the agents and posts a notice for each turn that ends, each question and each permission prompt

CLI only: no tool runs this verb.

Usage: `tagents-core notify run`

This verb takes no flags.

## tagents-notify

### Exit codes

| Code | Outcome |
|---|---|
| 0 | ok |
| 1 | error |
| 2 | usage |

### run

runs the notification service in the foreground until it is stopped

CLI only: no tool runs this verb.

Usage: `tagents-notify run`

This verb takes no flags.

### install

installs and starts the notification service as a login item, builds its helper app and asks macOS for permission to notify

CLI only: no tool runs this verb.

Usage: `tagents-notify install`

This verb takes no flags.

### uninstall

stops and removes the notification service; with purge it also deletes the helper app

CLI only: no tool runs this verb.

Usage: `tagents-notify uninstall [--purge]`

| Flag | Type | Required | Repeatable |
|---|---|---|---|
| `--purge` | boolean | no | no |

### status

prints whether notifications will arrive: the service, the permission, the options and the click script

Tool: `notify_status`

Usage: `tagents-notify status`

This verb takes no flags.

### test

posts one sample notice of the given kind through the configured backend, which shows it on the screen

Tool: `notify_test`

Usage: `tagents-notify test [--kind <kind>]`

| Flag | Type | Required | Repeatable |
|---|---|---|---|
| `--kind` | string | no | no |

### send

posts a desktop notification with this message (the words are joined with a space) through the configured backend, which shows it on the screen; a click docks the pane the command runs in; a title over 256 characters or a message over 2048 is refused

Tool: `notify_send`

Usage: `tagents-notify send <message…> [--title <title>]`

| Flag | Type | Required | Repeatable |
|---|---|---|---|
| `--title` | string | no | no |

## tagents

### Exit codes

| Code | Outcome |
|---|---|
| 0 | ok |
| 1 | error |
| 2 | usage |

### --new

starts a new interactive Claude Code session in DIR (default: the current directory) on the account PROFILE (default: the one the config rules pick), as a window of the tmux server this runs in, which the dashboard lists; detach (the default for a tool call) does not show or select the window, prints the new pane and where it is as session:index, and never opens a dialog, so when the rules say to ask which account it fails and names the profiles to pass; brief is a file the new session is told to read first and carry out (it is read where it is, not copied, and a file that is not readable refuses the call with exit 1), model is the model alias and effort one of low, medium, high, xhigh and max, each for that session only, and a call that gives one of the three when the rules say to ask which account fails the same way

Tool: `tagents_new`

Usage: `tagents --new [DIR] [PROFILE] [--detach] [--brief <brief>] [--model <model>] [--effort <effort>]`

| Flag | Type | Required | Repeatable |
|---|---|---|---|
| `--detach` | boolean | no | no |
| `--brief` | string | no | no |
| `--model` | string | no | no |
| `--effort` | string | no | no |

### --window

opens a tmux window in DIR that runs COMMAND, one string for the shell, and prints the new pane and where it is; the window closes when the command ends, and it lands in the session that owns DIR on the tmux server this runs in; detach (the default for a tool call) does not show or select the window

Tool: `tagents_window`

Usage: `tagents --window <DIR> <COMMAND> [--detach]`

| Flag | Type | Required | Repeatable |
|---|---|---|---|
| `--detach` | boolean | no | no |

### project new

starts a project in DIR: a tmux session named NAME whose first window is the project's main chat, a Claude Code session started in DIR on the account PROFILE (default: the one the config rules pick), which splits the work among chats it starts and which the dashboard shows as a group; NAME defaults to the directory's own name, is letters, digits, - and _ only, at most 40 characters and not starting with a dash, and the project's session is NAME-p when the dashboard's own session has NAME; it is refused with exit 1 when DIR is not a directory, when NAME is unusable, is a project or a tmux session already, or is the address of a chat started before, and when PROFILE is not in the config; exit 2 when the config rules ask which account and nobody can be asked, which names the profiles to pass; a call that gives PROFILE without NAME is refused with exit 2 before anything runs, so to choose the account give a name too; it prints NAME, the pane of the main chat and where it is as session:index, separated by tabs; detach (the default for a tool call) does not show or select the window and opens no dialog; in a directory Claude Code has not been trusted in, the main chat waits at Claude Code's own trust question until the owner answers it in that window

Tool: `tagents_project_new`

Usage: `tagents project new <DIR> [NAME] [PROFILE] [--detach]`

| Flag | Type | Required | Repeatable |
|---|---|---|---|
| `--detach` | boolean | no | no |

### project adopt

starts a project from the running tmux session SESSION, of the same name: with PANE (a pane id of that session such as %12) the Claude Code chat running there becomes the project's main chat, recorded as such, without a restart and with nothing typed into it, so it may start leads and workers with spawn from then on, and the project's home is the directory that chat runs in; without PANE a new main chat is started in a new window of the session, in the session's saved default directory or else its path, on the account the config rules pick; it is refused with exit 1 when SESSION is not a running tmux session, is the dashboard's own session, is a project already or has the name of one, when its name is not letters, digits, - and _ (at most 40 characters, no leading dash) or is the address of a chat whose brief is kept, when its directory is gone, and when PANE is not a pane of SESSION, holds no Claude Code chat the dashboard knows, holds one that already has a place in a project, or holds one on a Claude config dir that no profile names; exit 2 when the config rules ask which account and nobody can be asked, which happens only without PANE; it prints SESSION, the pane of the main chat and where it is as session:index, separated by tabs; detach (the default for a tool call) does not show or select the new window and opens no dialog

Tool: `tagents_project_adopt`

Usage: `tagents project adopt <SESSION> [PANE] [--detach]`

| Flag | Type | Required | Repeatable |
|---|---|---|---|
| `--detach` | boolean | no | no |

### project list

prints the projects, one per line: name, home directory, tmux session and profile, separated by tabs, and nothing when there are none

Tool: `tagents_project_list`

Usage: `tagents project list`

This verb takes no flags.

### project forget

drops the record of the project NAME, whose tmux session is gone: the session's saved directory, the transcripts and the chats' tree files stay, and the dashboard no longer lists the project; it is refused with exit 1 when there is no such project or its session is still up, so close it first; prints nothing and exits 0 when done

Tool: `tagents_project_forget`

Usage: `tagents project forget <NAME>`

This verb takes no flags.

### spawn

starts a chat of its own, a Claude Code session in a new window of the project's tmux session, told to read the file brief; only a project's main chat or a lead may call it, from the chat's own session (a main chat may start a lead or a worker, a lead a worker, nobody else); role is lead or worker, title names the chat on the dashboard (one line, at most 80 characters, and it makes the chat's address under the caller's), brief is a readable file the new chat is told to read first, dir is where it starts (default: the working directory of the server), and model is a model alias, which for a worker is projects.worker_model of the config (sonnet) unless given, effort is the chat's reasoning effort, one of low, medium, high, xhigh and max, and without it the account's own setting applies; brief and dir are best given as absolute paths, because the call runs in the server's working directory and a relative path is read against that; it prints the address, the pane and where it is as session:index, separated by tabs, and opens no dialog; after a spawn the caller subscribes to the child's idle notice and ends its turn, and the child answers with one message; exit 0 done, 1 refused (a pane that is no chat of a project, a caller that is no main chat or lead, a role the caller may not start, an empty title, an unreadable brief, a bad model, a bad effort), 3 outside tmux

Tool: `tagents_spawn`

Usage: `tagents spawn --role <role> --title <title> --brief <brief> [--dir <dir>] [--model <model>] [--effort <effort>]`

| Flag | Type | Required | Repeatable |
|---|---|---|---|
| `--role` | string | yes | no |
| `--title` | string | yes | no |
| `--brief` | string | yes | no |
| `--dir` | string | no | no |
| `--model` | string | no | no |
| `--effort` | string | no | no |

### close

ends the running chat of ADDRESS and every chat under it, deepest first; only a chat above it in the tree may call it (its parent, or that chat's parent), from a chat of a project; a chat that is working is left alone and the call is refused unless force is given; the tree files and brief copies stay, so a closed chat resumes into its place; it prints closed and the address, separated by a tab, for each chat it ended; exit 0 done, 1 refused (a pane that is no chat of a project, no running chat has that address, the caller is not above it in the tree, a chat is working) or a pane that did not end (named on standard error, the rest are still closed), 3 outside tmux

Tool: `tagents_close`

Usage: `tagents close <ADDRESS> [--force]`

| Flag | Type | Required | Repeatable |
|---|---|---|---|
| `--force` | boolean | no | no |

### tree

prints, from a chat of a project, a header and one line for each chat below the caller (the caller left out, a parent before its children, siblings by address), eight fields separated by tabs: address, role, parent, state (the record's word, or closed for a chat no pane runs), seconds since the chat's last event (- when closed), session id, title, doing; a worker gets the header alone; exit 0, 1 for a pane that is no chat of a project, 3 outside tmux

Tool: `tagents_tree`

Usage: `tagents tree`

This verb takes no flags.

### --label

names an agent on the dashboard; K is its session id or pane id, and an empty NAME clears the name back to the window title

Tool: `tagents_label`

Usage: `tagents --label <K> <NAME>`

This verb takes no flags.

### --tags

prints the tags of a session on one line, separated by spaces, or nothing when it has none; K is its session id or pane id

Tool: `tagents_tags`

Usage: `tagents --tags <K>`

This verb takes no flags.

### --tags-add

adds TAGS (words separated by spaces or commas, 1 to 32 characters of a-z, 0-9 and . _ : / -, case ignored) to the tags of a session and prints the result; a session keeps at most 10, and the dashboard's search finds it by them; K is its session id or pane id

Tool: `tagents_tags_add`

Usage: `tagents --tags-add <K> <TAGS>`

This verb takes no flags.

### --tags-set

replaces the tags of a session with TAGS and prints the result; an empty TAGS clears them; K is its session id or pane id

Tool: `tagents_tags_set`

Usage: `tagents --tags-set <K> <TAGS>`

This verb takes no flags.

### --profile-for

prints which account profile the config rules pick for DIR (and the tmux SESSION, when given), or ask, without starting anything; prints nothing and exits 1 when no profiles are configured

Tool: `tagents_profile_for`

Usage: `tagents --profile-for <DIR> [SESSION]`

This verb takes no flags.

### --config

prints the config as tagents reads it, one path and value per line, which includes the account profiles a session can be started on

Tool: `tagents_config`

Usage: `tagents --config`

This verb takes no flags.

### --check

prints what is wrong with the config, one line each, and exits 1 while anything is; prints nothing and exits 0 when it is sound

Tool: `tagents_check`

Usage: `tagents --check`

This verb takes no flags.
