## ADDED Requirements

### Requirement: Prompting refuses a session a pane holds
`session prompt` given a plain string that resolves to a session a pane's record holds SHALL start nothing, print `promptPaneAgent` on stderr, leave stdout empty and exit 3, because a second process on it would write the same transcript. A session is held when the record the string resolves to is a pane's, or another record with its session id is. A JSON reference, and a session no pane's record holds, SHALL run the turn.

#### Scenario: The key of a pane
- **WHEN** `session prompt 5 go` runs and the state record `5` holds a session running in a tmux pane
- **THEN** stdout is empty, stderr is the text of `promptPaneAgent` and the exit code is 3, and no Claude child is started

#### Scenario: The session id of a pane's record
- **WHEN** `session prompt sid-1 go` runs and the record `5` holds the session id `sid-1`
- **THEN** the call is refused as above

#### Scenario: A session that has a pane's record and a record without a pane
- **WHEN** `session prompt sid-1 go` or `session prompt s-sid-1 go` runs and the records `5` and `s-sid-1` both hold the session id `sid-1`, whichever was written last
- **THEN** the call is refused as above

#### Scenario: A session without a pane
- **WHEN** `session prompt sid-1 go` runs and the only record with that session id is keyed `s-sid-1`
- **THEN** the turn runs

#### Scenario: A reference that session open printed
- **WHEN** `session prompt` is given a JSON reference whose session id the record of a pane holds
- **THEN** the turn runs

## MODIFIED Requirements

### Requirement: Exit code of a prompt
`session prompt` SHALL exit 0 when the outcome is `ok` or `killed-after-result`, 4 when it is `timeout`, and 1 for `exited` and `spawn-failed`. The exit code is a function of the outcome only, with or without `--events`. A call refused before a turn starts has no outcome and exits 3.

#### Scenario: Timed-out turn
- **WHEN** `session prompt <ref> go --timeout 400` runs against a child that never answers
- **THEN** the exit code is 4 and stdout holds an outcome of kind `timeout`

#### Scenario: Failed turn
- **WHEN** the child exits with code 1 without a result
- **THEN** the exit code is 1

#### Scenario: A call refused before a turn
- **WHEN** `session prompt 5 go` is refused because a pane runs the session
- **THEN** no outcome is printed and the exit code is 3
