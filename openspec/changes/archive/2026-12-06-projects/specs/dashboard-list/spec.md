## ADDED Requirements

### Requirement: A project's group
A group whose session belongs to a project SHALL be headed by the project's name, its main chat SHALL be the first row, marked `◆`, in tree and in flat order, and `enter` on the header SHALL open the main chat. A project whose session is gone SHALL keep one dim header with the key `p:<name>`: `enter` starts the main chat again, the kill key forgets the project. Plain sessions are drawn as before.

#### Scenario: The main chat is first
- **WHEN** a project has two chats and the main chat is the older
- **THEN** its row comes first in either order

#### Scenario: The session is gone
- **WHEN** the session of project `shop` is gone
- **THEN** one dim header `shop` is listed and no other row of it
