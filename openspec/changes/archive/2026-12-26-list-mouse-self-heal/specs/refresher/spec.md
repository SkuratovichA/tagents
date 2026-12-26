## ADDED Requirements

### Requirement: The list's mouse reporting is turned back on

On each pass the refresher SHALL read `mouse_any_flag` of the pane on the terminal of the fzf it serves, in the same tmux call as its snapshot, and when the flag is 0 SHALL write the sequences that enable mouse reporting (`?1000h`, `?1002h`, `?1006h`) to that pane's terminal. It SHALL write nothing when the flag is 1, when the list is a popup, when the terminal cannot be written or while the right-click menu is open.

#### Scenario: fzf lost the mouse

- **WHEN** the list's pane no longer asks for mouse reporting and the refresher wakes
- **THEN** the pane asks for it again

#### Scenario: Nothing was lost

- **WHEN** the refresher wakes and the flag is 1
- **THEN** nothing is written to the list's terminal
