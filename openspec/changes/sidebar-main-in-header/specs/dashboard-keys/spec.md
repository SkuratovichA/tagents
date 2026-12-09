## ADDED Requirements

### Requirement: The header of a project's main chat has the menu of the chat
A right click on the header of a project whose main chat has a row SHALL open the menu of that chat: the menu of a live chat, with `new lead`, or of a closed chat with `new lead` between resume and forget. The header of any other group SHALL keep the menu of a group, which has no `kill`.

#### Scenario: A project's header
- **WHEN** the user right-clicks the header of a project whose main chat runs
- **THEN** the menu offers the items of a live chat, including `new lead` and `kill`

#### Scenario: A closed main chat
- **WHEN** the main chat of the project is closed
- **THEN** the menu offers resume, resume beside, new lead, forget and all keys

#### Scenario: A plain session
- **WHEN** the user right-clicks the header of a plain session
- **THEN** the menu has no `kill`
