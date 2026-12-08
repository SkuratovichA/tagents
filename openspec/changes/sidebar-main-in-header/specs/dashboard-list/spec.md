## MODIFIED Requirements

### Requirement: A project's group
A group whose session belongs to a project SHALL be headed by the project's name. In the tree its main chat SHALL have no row of its own: the header SHALL stand for it, and `enter` on the header SHALL open the main chat. In a flat list, which has no headers, the main chat SHALL stay the first row. A project whose session is gone SHALL keep one dim header with the key `p:<name>`: `enter` starts the main chat again, the kill key forgets the project. Plain sessions are drawn as before.

#### Scenario: The main chat is first
- **WHEN** a project has two chats and the main chat is the older
- **THEN** the tree has the project's header, which stands for the main chat, and one row, the other chat, and in either order no row for the main chat

#### Scenario: The session is gone
- **WHEN** the session of project `shop` is gone
- **THEN** one dim header `shop` is listed and no other row of it

### Requirement: The tree of a project
A chat whose parent address is the address of a running row of the same group SHALL be drawn under that row, with the indentation and branch glyphs of a headless child: a lead under main and a worker under its lead. The main chat is the header and has no row, so a lead SHALL be at depth 0, straight under the header, and a worker under its lead at depth 1. A lead SHALL carry `◇`. A chat whose parent is not running SHALL move up one level: a worker goes under main, at depth 0, and a lead is a plain row of its group, still with its mark. A headless child SHALL stay under the chat it belongs to, wherever that chat is drawn.

#### Scenario: Main, a lead and its worker
- **WHEN** the three run in one project
- **THEN** the list has the header and two rows in that order, `◇` and none, the second one level in from the first, and no `◆` anywhere, in either order of the list

#### Scenario: Two leads
- **WHEN** two leads hang under one main chat
- **THEN** both are at depth 0 under the header, in window order by default and in the order of the last message after `ctrl-o`

#### Scenario: The lead is gone
- **WHEN** the pane of the lead is gone and main runs
- **THEN** the worker is drawn at depth 0 under the header

#### Scenario: Main is gone too
- **WHEN** the pane of main is gone and a lead of another branch runs
- **THEN** that lead is a plain row of its group with `◇`

### Requirement: The row on screen is marked
The row of the window the viewport shows SHALL carry a `▸` in the place of the tree's dash and be drawn bold, in the tree and in a flat list, on a chat row and a dimmed window row alike. The header of a project is the one header that SHALL be marked, when the window on screen is its main chat's: its triangle turns into the `▸` and the header is drawn bold. Any other header and a child without a pane in that window SHALL NOT be marked. The mark SHALL not change the width of any row or the tally. It SHALL be taken from the window the viewport's client shows when the list is built (from `@tagents_viewport_window` when there is none, or when it shows the session `tagents`).

#### Scenario: The window on screen
- **WHEN** the viewport shows a window that holds a chat
- **THEN** that chat's row starts with `▸` and is bold, and no other row is marked

#### Scenario: A window with two chats
- **WHEN** the viewport shows a window that holds two chats
- **THEN** both rows are marked

#### Scenario: The viewport moves
- **WHEN** the viewport changes to another window and a full `--list` starts before `--follow` has run
- **THEN** the mark is on the new window's row

#### Scenario: The window of a main chat
- **WHEN** the viewport shows the window of the main chat of a project
- **THEN** the header of the project starts with `▸` and is bold, and the line is still a header

## ADDED Requirements

### Requirement: The header of a project stands for its main chat
In the tree, the header of a project whose main chat has a row SHALL draw its triangle in the colour of the state of that chat, as a row's connector is drawn: green working, bold yellow blocked, cyan done, grey closed. The rest of the header SHALL be as for any group, with none of the main chat's own columns. Compact mode SHALL follow the same rule; any other header SHALL be drawn as before.

#### Scenario: The state is the colour of the triangle
- **WHEN** the main chat of a project is working, then blocked
- **THEN** the triangle of its header is green, then bold yellow

#### Scenario: A plain session
- **WHEN** a session is not a project
- **THEN** its header has no state colour on the triangle

#### Scenario: The tags of the main chat
- **WHEN** the main chat of a project carries the tag `mhtag` and the user types `mhtag` into the search
- **THEN** the header of the project matches, with or without the window of the main chat on screen

### Requirement: Verbs on the header of a project act on its main chat
Enter, a click and every verb that acts on a chat (open, beside, goto, send, rename, undock, preview, kill, lead) pressed on the header of a project whose main chat has a row SHALL act on that chat, as they did on its row. `kill` SHALL close that chat and never the tmux session.

#### Scenario: A verb on the header
- **WHEN** the user presses `ctrl-e` on the header of a project
- **THEN** the line is sent to the main chat
