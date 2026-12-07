## ADDED Requirements

### Requirement: The tree verb
`tagents tree` SHALL list the chats below the caller, exit 0 when done, 1 in a pane that is no chat of a project and 3 outside tmux, and SHALL be in the manual with its columns.

#### Scenario: Outside tmux
- **WHEN** `tagents tree` runs with `TMUX_PANE` unset
- **THEN** it exits 3 and prints no list
