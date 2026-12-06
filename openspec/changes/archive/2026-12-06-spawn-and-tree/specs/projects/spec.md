## ADDED Requirements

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
The address of a lead SHALL be the project's name, a dash and the slug of its title; the address of a worker SHALL be its lead's address, a dash and the slug. A slug is the title in lower case with every run of characters other than letters and digits turned into one dash, at most 24 characters, and `chat` when nothing is left. An address a running chat already has SHALL get `-2`, `-3` and so on.

#### Scenario: The same title twice
- **WHEN** a lead with the title of a running lead is started
- **THEN** its address is the first address with `-2` added

### Requirement: The brief of a chat
The brief SHALL be copied to `briefs/<address>.md` in the state directory, followed by a rule and a footer that says who started the chat, how to report back with a message to its parent, and for a lead how to start workers and how to wait for them. The first prompt of the chat SHALL tell it to read that copy.

#### Scenario: A worker's footer
- **WHEN** a lead starts a worker
- **THEN** the footer names the lead as the one to report to and does not tell the worker how to start workers

### Requirement: The model of a worker
A worker SHALL start on `--model` when it is given, else on `projects.worker_model`, else on `sonnet`. A lead SHALL start with no model of its own unless `--model` is given.

#### Scenario: The config
- **WHEN** `[projects] worker_model = "haiku"` is set and a worker is started with no `--model`
- **THEN** the chat is started with `--model haiku`

### Requirement: Ending a chat and what is under it
`tagents close <address> [--force]` SHALL end the running chat of that address and every running chat under it, deepest first, and leave their tree files and brief copies, so that a closed chat resumes into its place. Only a chat above the target MAY close it. A chat in the state `working` SHALL stop the whole close unless `--force` is given.

#### Scenario: A lead and its worker
- **WHEN** the main chat closes a lead that has a worker
- **THEN** the pane of the worker ends before the pane of the lead and the command exits 0

#### Scenario: Not a parent
- **WHEN** a lead closes the main chat, a worker closes its lead, or the address is no running chat
- **THEN** the command exits 1, names the reason and ends nothing

#### Scenario: A chat that is working
- **WHEN** a chat under the target is working and `--force` is not given
- **THEN** the command exits 1, names that chat and ends nothing
