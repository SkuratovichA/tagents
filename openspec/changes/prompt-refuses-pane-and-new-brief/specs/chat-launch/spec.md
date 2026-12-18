## ADDED Requirements

### Requirement: A new agent can start with a brief, a model and an effort
`tagents --new [--detach] [--brief FILE] [--model ALIAS] [--effort LEVEL] [DIR] [PROFILE]` SHALL start the agent with the first prompt `Read your brief at <absolute path of FILE> and carry it out.`, the model ALIAS and the effort LEVEL, as `tagents spawn` does, and SHALL NOT copy the file.

#### Scenario: A brief
- **WHEN** `tagents --new --brief ./task.md ~/projects/app` runs and the file is readable
- **THEN** the agent starts with the first prompt naming the absolute path of `task.md`, and the file is where it was

#### Scenario: Model and effort
- **WHEN** `tagents --new --model opus --effort high` runs
- **THEN** the command of the agent carries `--model opus` and `--effort high`

### Requirement: A launch that cannot carry its options is refused
A FILE that is not a readable file, and a model or an effort that `tagents spawn` refuses, SHALL exit 1 with a message on stderr and open no window. When the account rules answer `ask`, a launch that carries a brief, a model or an effort SHALL exit 2, name the profiles and open no dialog, because the dialog runs in a separate process that would lose them.

#### Scenario: A brief that is not a file
- **WHEN** `--brief` names a missing file
- **THEN** the call exits 1, stderr says `tagents: --brief "<value>" is not a readable file` and no window opens

#### Scenario: Rules that ask
- **WHEN** the rules answer `ask` and `--brief` is given
- **THEN** the call exits 2, names the profiles and opens no dialog
