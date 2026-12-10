## ADDED Requirements

### Requirement: The effort of a spawned chat
A spawned chat SHALL start with `--effort <level>` after its model when `--effort` is given, and with no `--effort` otherwise, so that the account's own setting applies. A level SHALL be `low`, `medium`, `high`, `xhigh` or `max`, or the spawn is refused.

#### Scenario: An effort is given
- **WHEN** a lead runs `tagents spawn --role worker --title fix --brief b.md --effort high`
- **THEN** the worker's Claude Code is started with `--effort high`

#### Scenario: No effort is given
- **WHEN** `tagents spawn` runs with no `--effort`
- **THEN** the chat's command line has no `--effort`

#### Scenario: A bad effort
- **WHEN** `tagents spawn` runs with `--effort turbo`
- **THEN** the command exits 1 naming `turbo`, and no window and no brief copy exist

## MODIFIED Requirements

### Requirement: A chat starts a chat
`tagents spawn --role lead|worker --title <text> --brief <file> [--dir <dir>] [--model <alias>] [--effort <level>]`, run in the shell of a chat of a project, SHALL open a new window in the project's session without taking the screen, start a chat there in `--dir` (the shell's directory by default) and print the address, the pane and where it is, tab-separated. A main chat MAY start a lead or a worker, a lead MAY start a worker, and nothing else MAY start anything.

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


### Requirement: Spawn takes its options as name=value too
`tagents spawn` SHALL take each of `--role`, `--title`, `--brief`, `--dir`, `--model` and `--effort` either as two words or as one `--name=value`, so that a caller which builds its command line as `--name=value`, the plugin's MCP server, starts the same chat. A value that starts with a dash stays a value in the one-word form.

#### Scenario: The one-word form
- **WHEN** the main chat of project `app` runs `tagents spawn --role=worker --title=fix --brief=/tmp/b.md`
- **THEN** the chat starts exactly as with `--role worker --title fix --brief /tmp/b.md`
