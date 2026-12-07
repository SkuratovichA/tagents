## ADDED Requirements

### Requirement: The tree of a project
A chat whose parent address is the address of a running row of the same group SHALL be drawn under that row, with the indentation and branch glyphs of a headless child: a lead under main and a worker under its lead. A lead SHALL carry `◇` where main carries `◆`. A chat whose parent is not running SHALL move up one level: a worker goes under main, and a lead is a plain row of its group, still with its mark. A headless child SHALL stay under the chat it belongs to, wherever that chat is drawn.

#### Scenario: Main, a lead and its worker
- **WHEN** the three run in one project
- **THEN** the list has three rows in that order, `◆`, `◇` and none, each one level in from the one above, in either order of the list

#### Scenario: The lead is gone
- **WHEN** the pane of the lead is gone and main runs
- **THEN** the worker is drawn under main

#### Scenario: Main is gone too
- **WHEN** the pane of main is gone and a lead of another branch runs
- **THEN** that lead is a plain row of its group with `◇`

### Requirement: A chat of a project is named by its title
The name of a row of a chat with a title SHALL be the label the person typed when there is one, else the title, else what the row was named before.

#### Scenario: A typed label
- **WHEN** the person gave the lead a label
- **THEN** the row shows the label and not the title

### Requirement: The list reads the tree files of chats that run
The list SHALL open the tree file of a chat only when its pane has a record and the pane is live, and SHALL print nothing for a file it cannot read.

#### Scenario: Files of chats that are gone
- **WHEN** a directory holds 200 tree files that cannot be read and no running chat names them
- **THEN** the list is the same, starts the same number of programs and prints no error
