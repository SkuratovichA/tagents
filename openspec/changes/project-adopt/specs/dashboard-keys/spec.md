## ADDED Requirements

### Requirement: The header of a plain session offers make project
The right-click menu of the header of a tmux session that is not a project SHALL have the item `make project`, bound to no key, which opens a picker of the live chats of that session by title, with a line for a new main chat, and adopts the session with the choice. The headers of a project and of the group `no window` SHALL not have it.

#### Scenario: A plain session
- **WHEN** the user right-clicks the header of a session that is no project
- **THEN** the menu has `make project` after `new project`, with no key beside it

#### Scenario: A project and the closed group
- **WHEN** the user right-clicks the header of a project, or the group `no window`
- **THEN** the menu has no `make project`

#### Scenario: A chat is picked
- **WHEN** the user picks a chat in the picker
- **THEN** the session becomes a project with that chat as its main chat and the chat is not restarted
