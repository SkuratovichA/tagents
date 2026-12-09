## ADDED Requirements

### Requirement: A running session can become a project
`tagents project adopt [--detach] SESSION [PANE]` SHALL record the running tmux session SESSION as the project of the same name, with the directory the PANE chat runs in, else the session's saved default directory, else its path, as home. With PANE it SHALL file that chat as the main chat in `tree/<session id>` without restarting it or typing into it; without PANE it SHALL start a new main chat in a new window of the session. It SHALL print the name, the pane and where it is, tab-separated.

#### Scenario: A running chat becomes the main chat
- **WHEN** `tagents project adopt shop %12` runs and `%12` is a pane of the running session `shop` that holds a chat with no place in a project
- **THEN** `projects.tsv` has a line for `shop`, `tree/<session id of %12>` has role `main` and address `shop`, and no window is opened and nothing is started

#### Scenario: The home is where the chat runs
- **WHEN** the chat at PANE runs in a directory other than the saved default directory of its session
- **THEN** the project's home in `projects.tsv` is the directory of the chat

#### Scenario: The adopted chat is the main chat everywhere
- **WHEN** `tagents spawn --role lead` runs from the shell of the adopted chat
- **THEN** it is accepted as from a main chat, and `tagents tree` lists the chats below it

#### Scenario: A new main chat
- **WHEN** `tagents project adopt shop` runs with no pane
- **THEN** a new window of `shop` runs a new main chat named `shop`, in the session's home, and the session's default directory is that home

### Requirement: What adopt refuses
`tagents project adopt` SHALL exit 1 and change nothing when SESSION is not a running tmux session, is the dashboard's own session, is a project's session or the name of a project, is not a project name or names a kept brief, or has a directory that is gone; and when PANE is not a pane of SESSION, holds no running chat the dashboard knows, holds a chat that already has a role, or holds one on a config dir no profile names.

#### Scenario: A chat that is a lead
- **WHEN** PANE holds a chat whose tree record says `lead`
- **THEN** the call exits 1, names the role, and writes no record

### Requirement: The place of an adopted chat survives /clear
When a SessionStart with source `clear` arrives in a pane, with no `TA_ROLE` in the hook's environment and no tree record for the new session id, the state hook SHALL file a copy of the tree record of the session id the pane's record held before, if it has one. A startup or a resume SHALL inherit nothing.

#### Scenario: An adopted main chat is cleared
- **WHEN** the adopted chat runs `/clear` and gets a new session id
- **THEN** `tree/<new id>` equals the old record and the header of the project is still the main chat's

#### Scenario: A startup in the same pane
- **WHEN** a SessionStart with source `startup` arrives in that pane with a new id
- **THEN** that id has no tree record

#### Scenario: A chat with no place
- **WHEN** a chat with no tree record is cleared
- **THEN** the new id gets none
