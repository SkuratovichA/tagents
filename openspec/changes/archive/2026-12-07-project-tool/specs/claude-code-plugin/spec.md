## MODIFIED Requirements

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

## ADDED Requirements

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
