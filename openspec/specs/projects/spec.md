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
