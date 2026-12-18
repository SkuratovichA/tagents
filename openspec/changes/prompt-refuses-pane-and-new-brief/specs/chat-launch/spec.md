## ADDED Requirements

### Requirement: A new agent can start with a brief, a model and an effort
`tagents --new [--detach] [--brief FILE] [--model ALIAS] [--effort LEVEL] [DIR] [PROFILE]` SHALL start the agent with the first prompt `Read your brief at <absolute path of FILE> and carry it out.`, the model ALIAS and the effort LEVEL, as `tagents spawn` does, and SHALL NOT copy the file.

#### Scenario: A brief
- **WHEN** `tagents --new --brief ./task.md ~/projects/app` runs and the file is readable
- **THEN** the agent starts with the first prompt naming the absolute path of `task.md`, and the file is where it was

#### Scenario: Model and effort
- **WHEN** `tagents --new --model opus --effort high` runs
- **THEN** the command of the agent carries `--model opus` and `--effort high`

### Requirement: The options of --new come in any order
`tagents --new` SHALL take `--detach`, `--brief`, `--model` and `--effort` in any order before, between or after DIR and PROFILE, an option with a value as `--opt VALUE` or as `--opt=VALUE`. An option that has no value SHALL exit 1 with `tagents: <option> needs a value` and open no window.

#### Scenario: Written with an equals sign, after the words
- **WHEN** `tagents --new ~/projects/app work --model=opus --detach` runs
- **THEN** the agent starts detached on the model `opus`

#### Scenario: No value
- **WHEN** `tagents --new ~/projects/app work --brief` runs
- **THEN** the call exits 1, stderr says `tagents: --brief needs a value` and no window opens

### Requirement: A launch that cannot carry its options is refused
A FILE that is not a readable file, and a model or an effort that `tagents spawn` refuses, SHALL exit 1 with a message on stderr and open no window.

#### Scenario: A brief that is not a file
- **WHEN** `--brief` names a missing file
- **THEN** the call exits 1, stderr says `tagents: --brief "<value>" is not a readable file` and no window opens

### Requirement: A launch with options never opens the account dialog
When the account rules answer `ask`, or PROFILE is `ask`, a `tagents --new` that carries a brief, a model or an effort SHALL exit 2, name the profiles, open no dialog and no window, because the dialog runs in a separate process that would lose them. The refusal SHALL be written to stderr and shown as a notice, as the refusal of an unknown profile is.

#### Scenario: Rules that ask
- **WHEN** the rules answer `ask` and `--brief` is given
- **THEN** the call exits 2, names the profiles and opens no dialog

#### Scenario: A profile that is ask
- **WHEN** `tagents --new --model opus ~/projects/app ask` runs
- **THEN** the call exits 2 as above

## MODIFIED Requirements

### Requirement: `--detach` opens the window without taking the screen
`tagents --new [--detach] [DIR] [PROFILE]` and `tagents --window [--detach] DIR COMMAND` SHALL, given `--detach`, make and register the window where it belongs without selecting it, without switching any client. `--new` takes `--detach` anywhere among its arguments, `--window` straight after the flag. The tmux message is shown as without the flag, and a refusal is also written to standard error, because the caller is a program. Without `--detach` both behave as before.

#### Scenario: A window that is not selected
- **WHEN** `tagents --window --detach ~/projects/app "npm run dev"` runs while another window of that session is selected
- **THEN** the window opens running the command, standard output is its pane, a tab and `<session>:<window index>` as without the flag, and the window that was selected still is

#### Scenario: An agent that is not selected
- **WHEN** `tagents --new --detach ~/projects/app work` runs
- **THEN** the agent starts on the account `work` in the session that owns the directory, and its window is not selected

#### Scenario: The flag after the words
- **WHEN** `tagents --new ~/projects/app work --detach` runs
- **THEN** the agent starts as in the previous scenario

#### Scenario: Without the flag
- **WHEN** `tagents --new ~/projects/app work` runs
- **THEN** the new window is selected, as `enter` on a row leaves it

#### Scenario: A refusal under --detach
- **WHEN** `tagents --new --detach /nowhere` runs and `/nowhere` is not a directory
- **THEN** it exits 1, prints `tagents: /nowhere is not a directory` on standard error and opens no window
