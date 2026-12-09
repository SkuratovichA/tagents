## MODIFIED Requirements

### Requirement: Rows keep their window's place by default
Window order SHALL be the default. `ctrl-o`, the verb `order`, SHALL switch between it and the order of the last message, until switched back. In window order the rows that are not closed SHALL follow their tmux window numbers, then pane indexes, a dimmed window at its number among the chats, a child with its parent and among its siblings by its own window number and pane index, and a row with no window at the end of its group. Closed rows and groups SHALL keep their place.

#### Scenario: Window order
- **WHEN** three windows hold chats the user typed into in the order 3, 1, 2 and the user has not pressed `ctrl-o`
- **THEN** the rows are listed in the order of the window numbers 1, 2, 3

#### Scenario: A prompt does not move a row
- **WHEN** the user sends a prompt to the chat in the last window and `ctrl-o` has not been pressed
- **THEN** its row keeps its place after the next refresh

#### Scenario: A prompt does not move a child among its siblings
- **WHEN** two leads hang under one main chat, the lead in the higher window is the one typed into last, and `ctrl-o` has not been pressed
- **THEN** the lead in the lower window is listed first, and both keep their places after the next refresh

#### Scenario: The marker
- **WHEN** the order of the last message is on
- **THEN** the state directory holds `.order-recent`, and an `.order-window` left by an earlier version is removed on the first start

#### Scenario: Switched to the last message
- **WHEN** the user presses `ctrl-o`
- **THEN** the rows are ordered by the user's last message

#### Scenario: Back to window order
- **WHEN** the user presses `ctrl-o` again
- **THEN** the rows are in window order
