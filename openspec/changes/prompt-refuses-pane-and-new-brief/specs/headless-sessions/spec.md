## ADDED Requirements

### Requirement: Prompting refuses a pane's record
`session prompt` given a plain string that resolves to a state record keyed by a pane's number SHALL start nothing, print `promptPaneAgent` on stderr, leave stdout empty and exit 3, because the session runs in that pane and a second process on it would write the same transcript. A JSON reference, and a plain string that resolves to a record keyed `s-<sid>`, SHALL run the turn.

#### Scenario: The key of a pane
- **WHEN** `session prompt 5 go` runs and the state record `5` holds a session running in a tmux pane
- **THEN** stdout is empty, stderr is the text of `promptPaneAgent` and the exit code is 3, and no Claude child is started

#### Scenario: The session id of a pane's record
- **WHEN** `session prompt sid-1 go` runs and the record `5` holds the session id `sid-1`
- **THEN** the call is refused as above

#### Scenario: A session without a pane
- **WHEN** `session prompt sid-1 go` runs and the record is keyed `s-sid-1`
- **THEN** the turn runs

#### Scenario: A reference that session open printed
- **WHEN** `session prompt` is given a JSON reference whose session id the record of a pane holds
- **THEN** the turn runs
