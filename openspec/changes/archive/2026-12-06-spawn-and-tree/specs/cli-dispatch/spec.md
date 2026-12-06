## ADDED Requirements

### Requirement: The spawn and close verbs
`tagents spawn …` SHALL run the spawn of a chat and `tagents close <address> [--force]` the close of one, each exiting 0 when done, 1 when refused and 3 outside the pane of a chat, and both SHALL be in the manual.

#### Scenario: Outside tmux
- **WHEN** `tagents close app-x` runs with `TMUX_PANE` unset
- **THEN** it exits 3 and ends nothing
