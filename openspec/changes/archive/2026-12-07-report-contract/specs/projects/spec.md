## ADDED Requirements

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
