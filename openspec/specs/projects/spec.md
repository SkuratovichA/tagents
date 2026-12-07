# projects Specification

## Purpose
A tmux session made a project: it has a name, a home directory and a main chat that survives /clear, a resume and a resurrect, and the list heads its group with the name.

## Requirements

### Requirement: A project is a session with a name, a home and a main chat
`tagents project new [--detach] <dir> [name] [profile]` SHALL make a tmux session named after the project, with the main chat in its first window, in `<dir>`, and record the project in `projects.tsv`.

#### Scenario: A project is made
- **WHEN** `tagents project new ~/git/shop` runs and no session `shop` exists
- **THEN** a session `shop` exists with the main chat in its first window
- **AND** `projects.tsv` in the state directory has one tab-separated line: `shop`, the directory, the session and the profile (an empty profile is a trailing tab)
- **AND** the command prints the name, the pane and where it is, tab-separated, and exits 0

#### Scenario: The name
- **WHEN** no name is given
- **THEN** the directory's own name is used, and a name is letters, digits, `-` and `_`, at most 40 characters, and does not start with `-`

#### Scenario: A name that is taken
- **WHEN** the name is already a project or a plain tmux session
- **THEN** the command exits 1 with a reason and creates nothing

#### Scenario: The rules say ask
- **WHEN** the rules ask which account and nobody can be asked
- **THEN** the command exits 2 naming the accounts

### Requirement: The main chat is told what it is
The main chat SHALL start with `TA_ROLE=main`, `TA_PROJECT` and `TA_ADDR` in its environment and be named after the project. The agent-state hook SHALL file these under `tree/<session id>` (role, project, address and parent, tab-separated) once, and a resume of that session SHALL set them again.

#### Scenario: The conversation is cleared
- **WHEN** the main chat runs `/clear` and the session id changes
- **THEN** the new id has a `tree/` file with role `main`

### Requirement: A project can be forgotten and listed
`tagents project forget <name>` SHALL remove the line of a project whose session is gone, and refuse while the session is up; the session's saved directory and the transcripts stay. `tagents project list` SHALL print one line per project and name any line of `projects.tsv` without four fields on stderr.

#### Scenario: Forgetting a live project
- **WHEN** `project forget shop` runs while the session `shop` is up
- **THEN** it exits 1 and the line stays

### Requirement: A chat starts a chat
`tagents spawn --role lead|worker --title <text> --brief <file> [--dir <dir>] [--model <alias>]`, run in the shell of a chat of a project, SHALL open a new window in the project's session without taking the screen, start a chat there in `--dir` (the shell's directory by default) and print the address, the pane and where it is, tab-separated. A main chat MAY start a lead or a worker, a lead MAY start a worker, and nothing else MAY start anything.

#### Scenario: A lead is started
- **WHEN** the main chat of project `app` runs `tagents spawn --role lead --title "SAL-123 report editing" --brief lead.md`
- **THEN** a window is added to the session `app` and the current window does not change
- **AND** the chat in it has `TA_ROLE=lead`, `TA_PROJECT=app`, `TA_ADDR=app-sal-123-report-editing`, `TA_PARENT=app` and the title in `TA_TITLE`
- **AND** the command prints the address, the pane and `app:<index>`, and exits 0

#### Scenario: Who may start whom
- **WHEN** a lead asks for a lead, a worker asks for anything, a chat with no tree file asks, or the role is neither `lead` nor `worker`
- **THEN** the command exits 1 with the reason on stderr and no window and no brief copy exist

#### Scenario: Outside a chat
- **WHEN** `$TMUX_PANE` is not set
- **THEN** the command exits 3 and starts nothing

#### Scenario: The arguments
- **WHEN** the title is empty after blanks are dropped, the brief is not a readable file, or `--dir` is not a directory
- **THEN** the command exits 1 and starts nothing
- **AND** a tab or a newline in a title becomes a space and a title is cut at 80 characters

### Requirement: The address of a chat
The address of a lead SHALL be the project's name, a dash and the slug of its title; the address of a worker SHALL be its lead's address, a dash and the slug. A slug is the title in lower case with every run of other characters turned into one dash, at most 24 characters, `chat` when nothing is left. An address SHALL never be handed out twice: one that a project, a running chat or a kept brief copy has gets `-2`, `-3` and so on, and `project new` SHALL refuse a name that is a kept brief copy.

#### Scenario: The same title twice
- **WHEN** a lead with the title of a running or a closed lead is started
- **THEN** its address is the first address with `-2` added and the first brief copy is untouched

### Requirement: The brief of a chat
The brief SHALL be copied to `briefs/<address>.md` in the state directory, followed by a rule and a footer that says who started the chat, how to report back with a message to its parent, and for a lead how to start workers and how to wait for them. The first prompt of the chat SHALL tell it to read that copy.

#### Scenario: A worker's footer
- **WHEN** a lead starts a worker
- **THEN** the footer names the lead as the one to report to and does not tell the worker how to start workers

### Requirement: The model of a worker
A worker SHALL start on `--model` when it is given, else on `projects.worker_model`, else on `sonnet`. A lead SHALL start with no model of its own unless `--model` is given. A model SHALL be letters, digits and `. _ : [ ] -`, not starting with a dash, or the spawn is refused.

#### Scenario: The config
- **WHEN** `[projects] worker_model = "haiku"` is set and a worker is started with no `--model`
- **THEN** the chat is started with `--model haiku`

### Requirement: Ending a chat and what is under it
`tagents close <address> [--force]` SHALL end the running chat of that address and every running chat under it, deepest first, and leave their tree files and brief copies, so that a closed chat resumes into its place. Only a chat above the target MAY close it. A chat in the state `working` SHALL stop the whole close unless `--force` is given. A pane that does not end SHALL be named on standard error, the others still end, and the exit status is 1.

#### Scenario: A lead and its worker
- **WHEN** the main chat closes a lead that has a worker
- **THEN** the pane of the worker ends before the pane of the lead and the command exits 0

#### Scenario: Not a parent
- **WHEN** a lead closes the main chat, a worker closes its lead, or the address is no running chat
- **THEN** the command exits 1, names the reason and ends nothing

#### Scenario: A chat that is working
- **WHEN** a chat under the target is working and `--force` is not given
- **THEN** the command exits 1, names that chat and ends nothing

### Requirement: A chat sees the chats below it
`tagents tree`, run in the shell of a chat of a project, SHALL print a header and one line for each chat below the caller, a parent before its children and siblings by address, in eight tab-separated fields: address, role, parent, state, seconds, session, title, doing.

#### Scenario: The lines
- **WHEN** the main chat of `shop` has a lead that is working, a worker under it that is done and a worker whose pane is gone
- **THEN** each is one line; `state` is the record's word for a chat that runs and `closed` for the one with no pane, and `seconds` is whole seconds since the chat's last event, or `-` when closed
- **AND** `session` is the whole session id and `doing` is the record's detail, spaces kept inside one field

#### Scenario: Below the caller only
- **WHEN** a lead runs it, or a worker
- **THEN** a lead sees its workers only and a worker sees the header alone, exit 0

#### Scenario: One line per address
- **WHEN** two tree files carry one address
- **THEN** the chat that runs wins, else the newer file, and the verb starts no chat and writes no file

#### Scenario: Not in a chat
- **WHEN** it runs outside tmux, or in a pane that is no chat of a project
- **THEN** it exits 3, or 1, and names the reason on standard error

### Requirement: Spawn says when a report cannot arrive
After `tagents spawn` has started a chat it SHALL print one line on standard error when `crossSessionInbound` in the `settings.json` of the project's account is `hold` or `refuse`, naming the value and the file, and change nothing else.

#### Scenario: Held or refused
- **WHEN** the key is `hold` or `refuse`
- **THEN** the line is printed, the chat is started and spawn exits 0 with its usual standard output

#### Scenario: Nothing to say
- **WHEN** the key is `accept` or missing, the file is missing or not JSON, or `jq` is missing
- **THEN** nothing is printed and spawn does not fail

### Requirement: A lead's brief names the tree
The footer that `tagents spawn` adds to the brief of a lead SHALL say that `tagents tree` lists its workers and what each is doing; a worker's footer SHALL NOT.

#### Scenario: The two footers
- **WHEN** a lead and a worker are started
- **THEN** the brief copy of the lead names `tagents tree` and that of the worker does not

### Requirement: Spawn takes its options as name=value too
`tagents spawn` SHALL take each of `--role`, `--title`, `--brief`, `--dir` and `--model` either as two words or as one `--name=value`, so that a caller which builds its command line as `--name=value`, the plugin's MCP server, starts the same chat. A value that starts with a dash stays a value in the one-word form.

#### Scenario: The one-word form
- **WHEN** the main chat of project `app` runs `tagents spawn --role=worker --title=fix --brief=/tmp/b.md`
- **THEN** the chat starts exactly as with `--role worker --title fix --brief /tmp/b.md`
