---
name: tagents
description: Use when driving tagents from a session or a script — opening, prompting, listing or aborting headless Claude Code sessions with tagents-core, finding a past session, sending a desktop notification, opening Claude Code sessions or a command in tmux windows, making a project (a tmux session with a main chat that runs the work through chats of its own), reading session cost with tusage, tagging a session so the owner can find it by typing a tag into the dashboard's search, calling a flag of the tagents dashboard or of tnotes, or writing code or a tagents plugin (definePlugin) against @tagents/core, @tagents/notify or @tagents/telegram.
---

# tagents

## Overview

tagents is a tmux dashboard for Claude Code sessions plus the packages that drive headless ones. This skill is its contract: every verb, flag, MCP tool and exported signature, generated from the code at this plugin's version. Read the reference for the surface you are about to call instead of guessing a flag.

## Which reference

| You need to | Use | Read |
|---|---|---|
| open, prompt, read, list or abort a headless Claude Code session; list, add, remove or scaffold a tagents plugin; run `doctor` | `tagents-core` | `references/cli.md` |
| find a past session by its project or opening prompt | the `sessions_recent` and `sessions_search` tools of the tagents plugin's own MCP server, or `tagents-core sessions` from a shell | `references/cli.md` |
| search or read the owner's knowledge documents | the okb plugin, which this plugin depends on (its own skill) | |
| send a desktop notification, open another Claude Code session in a tmux window, or run a command in one | the `tagents` MCP tools this plugin registers | [Using the tools](#using-the-tools) |
| read cost and context accounting per session | `tusage` | `references/scripts.md` |
| call a flag of the dashboard or of the notes workspace | `tagents`, `tnotes` | `references/scripts.md` |
| write code against a package, or a tagents plugin with `definePlugin` | `@tagents/core`, `@tagents/notify`, `@tagents/telegram` | `references/core.api.md`, `references/notify.api.md`, `references/telegram.api.md` |

The same contract as data, for a script that wants to check a verb or a tool schema: `${CLAUDE_PLUGIN_ROOT}/contract.json`.

## What holds everywhere

- A verb the `tagents` script has no flag for is handed to `tagents-core` unchanged, so `tagents session list` and `tagents-core session list` are the same call.
- A verb that prints JSON prints one pretty-printed document on stdout. The exception is `session prompt --events`, which prints one compact JSON line per event and then the outcome.
- Exit codes carry the outcome, and each CLI's table is in its section of `references/cli.md`. Check the exit code before parsing the output.
- `tagents-core`, `tagents-notify` and `tagents-mcp` must be on `PATH`; the installer writes them, and `okb` beside them for the okb plugin.

## Using the tools

The plugin registers an MCP server, `tagents`, with one tool for each verb of the contract that is meant for a model: `core_session_list` is `tagents-core session list`, `notify_send` is `tagents-notify send`, `tagents_new` is `tagents --new`, and a tool takes the arguments its verb takes (its schema, or `references/cli.md`, which marks each verb as a tool or as CLI only). A call answers with `exit`, `outcome`, `stdout` and `stderr`, and a non-zero exit is an error. A verb added to tagents is a new tool once the plugin is updated, so list the tools instead of assuming which exist.

- To tell the owner something (a long job finished, an answer is waiting), call `notify_send` with the `message` words and, when it helps, a `title`. It posts through tagents' own notifier on macOS, and a click on it docks the tmux pane the call ran in, when there is one.
- To open another Claude Code session, call `tagents_new` with `dir` and, to choose the account, `profile`. `tagents_config` lists the profiles and `tagents_profile_for` says which one the rules pick for a directory. The session is a window of the tmux server this one runs in, listed by the dashboard. Several calls in a row open several sessions, which is how a day starts: one call per project. A chat that has to start with a task is started with `brief`, the path of a file it is told to read first and carry out (the file is read where it is, so write it before the call), and `model` and `effort` choose its model and reasoning effort for that session; typing into a chat that is already running is not something a tool does.
- To make a project, call `tagents_project_new` with `dir`, a `name` and, to choose the account, `profile`. A project is a tmux session of its own whose first window is the project's main chat, which splits the work among chats it starts and which the owner sees as a group in the dashboard: use it for a line of work the owner will come back to, and `tagents_new` for a single chat. The call answers with the name, the pane and where it is, `tagents_project_adopt` with `session` (and, to keep a chat that is already running there as the main chat, its `pane`) makes a running tmux session a project of its own name instead (the home is that chat's directory with a pane, the session's saved directory else its path without one), `tagents_project_list` lists the projects there are and `tagents_project_forget` drops the record of one whose session is gone; a name that is a project or a tmux session already is refused. The name is the main chat's address: hand it its task with SendMessage to that address, written for a reader who knows nothing of this conversation (the goal and why, what is already decided, what done looks like, what its report must carry, and that the report goes back to you by SendMessage, because a main chat otherwise reports to the owner in its own window), subscribe to its idle notice (SendMessage with `notify_when_idle: true` and no message), tell the owner what was started, and end your turn: the report arrives as a message, and the idle notice wakes you when the main chat stops without sending one. In a directory Claude Code has not been trusted in, the main chat waits at the trust question until the owner answers it in that window, so name that window to the owner when the main chat does not answer.
- To run a command in a window the owner can watch, call `tagents_window` with `dir` and `command`, one string for the shell. The window closes when the command ends.
- To see what the sessions are doing, call `core_session_list`, then `core_session_last` for the last answer of one and `core_sessions_show` for a whole transcript.
- To run a prompt without a window, run `tagents-core session open` and then `tagents-core session prompt` with the reference it printed, in a window the owner can watch, through `tagents_window`. `session prompt` takes the reference `session open` printed: the id of a session that runs in a tmux pane (its key, or its session id) is refused with exit 3, because a second process on that session would write the same transcript. These two verbs are CLI only and have no tool, because the message of an arbitrary prompt can carry anything and an unattended turn can run for a long time.
- To make this session findable in the dashboard's search, call `tagents_tags_add` with `k` and `tags`, words separated by spaces: a ticket key, the repository, a topic. Do it once you know what the session is about, and again when the work moves on. `k` is the session id the SessionStart line gave, or this session's `$TMUX_PANE`. A session keeps at most 10 tags: `tagents_tags` reads them, `tagents_tags_set` replaces the list, and a call that would leave more than 10 changes nothing. `/clear` drops the tags; resuming a session keeps them.
- `tagents_new`, `tagents_window` and `tagents_project_new` need this session to run inside tmux; outside it they answer exit 3 and open nothing.
- Claude Code asks the owner before each of these tools runs. Say in plain words what the call will start before making it, and do not repeat a call the owner refused.

## Common mistakes

- **Trusting a remembered flag.** The references are regenerated whenever the code changes, and a flag from memory is a flag from an older version.
- **An unknown verb or flag that the reference lists.** The installed binaries are older than this plugin: compare with `tagents-core help` and rebuild the checkout.
- **Editing a file under `references/` or `contract.json`.** They are generated; the change belongs in the code, and `pnpm plugin:gen` in the tagents repo rewrites them.
