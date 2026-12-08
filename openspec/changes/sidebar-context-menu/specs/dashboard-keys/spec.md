## ADDED Requirements

### Requirement: A right click opens a menu of the row
A right click on a row of the dashboard's list SHALL put the cursor on that row and open tmux's own menu at it, clickable with the mouse. Each item SHALL run its verb on that row as its key does, and SHALL be labelled with the key the verb has in the configuration, or with no key when it has none.

#### Scenario: A live chat
- **WHEN** the user right-clicks the row of a live chat
- **THEN** a menu opens at the row with items such as `open enter` and `kill ctrl-x`
- **AND** choosing `rename` asks for the name as the `rename` key does

#### Scenario: A moved key
- **WHEN** the config sets `keys.kill` to `ctrl-k` and the user right-clicks a live chat
- **THEN** the `kill` item is labelled `ctrl-k`

#### Scenario: A verb with no key
- **WHEN** a verb lost its key to an earlier verb
- **THEN** its item has no key in its label and still works

### Requirement: The menu holds the verbs that fit the row
The items SHALL be grouped by separators: the verbs of the row itself, then the verbs that make something, then what ends a chat, and a last item `all keys` that opens the `?` window. Only the verbs that act on the kind of row clicked SHALL be offered.

#### Scenario: A live chat
- **WHEN** the user right-clicks a live chat
- **THEN** the menu offers open, beside, goto, send, rename, undock and preview, then new, pick, shell, dir and project, then kill, then all keys

#### Scenario: A closed chat
- **WHEN** the user right-clicks a closed chat
- **THEN** the menu offers resume, resume beside, forget and all keys, and nothing else

#### Scenario: A headless session
- **WHEN** the user right-clicks a headless session
- **THEN** the menu offers preview, forget and all keys, and nothing else

#### Scenario: A dimmed window row
- **WHEN** the user right-clicks a window that runs no chat
- **THEN** the menu offers open, goto, close window and all keys

#### Scenario: The header of a session
- **WHEN** the user right-clicks the header of a session
- **THEN** the menu offers open, goto, new, pick, shell, dir, project and all keys, and no kill

#### Scenario: A project with no session
- **WHEN** the user right-clicks the dim header of a project whose session is gone
- **THEN** the menu offers start the main chat, new project, forget project and all keys

### Requirement: New lead is in the menu only inside a project
The item `new lead` SHALL be offered on a live chat and on the header of a session when that session is a project's, and on no other row.

#### Scenario: A chat of a project
- **WHEN** the user right-clicks a live chat in a project's session
- **THEN** the menu has `new lead` between `new agent on account` and `shell`

#### Scenario: A chat in no project
- **WHEN** the user right-clicks a live chat in a plain session
- **THEN** the menu has no `new lead`

### Requirement: A popup list answers a right click with the ? window
In the prefix+a popup, where a menu cannot be shown, a right click SHALL open the `?` window on the clicked row, as `?` does.

#### Scenario: In the popup
- **WHEN** the user right-clicks a row in the prefix+a popup
- **THEN** the `?` window opens and `enter` in it runs the picked key on that row

### Requirement: The new-lead key
The verb `lead` SHALL default to `ctrl-z`, SHALL be movable in the `keys:` block, SHALL be run by `tagents --act lead` like every other verb and SHALL be listed in `tagents --keys`, in the `?` window and in `config.example.toml`. `right-click` SHALL be a row of `tagents --keys` and of the `?` window, with the verb `:none`.

#### Scenario: The default
- **WHEN** `tagents --keys` runs with no config
- **THEN** the verb `lead` is on `ctrl-z` and a `right-click` line is listed
