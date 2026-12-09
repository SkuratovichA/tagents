## MODIFIED Requirements

### Requirement: The plugin's tools make a project and run its chats
The plugin's server SHALL offer `tagents_project_new`, `tagents_project_adopt`, `tagents_project_list`, `tagents_project_forget`, `tagents_spawn`, `tagents_close` and `tagents_tree`, each running the verb of the script of that name with the arguments the call gives. `tagents_project_new` SHALL require `dir` and take `name` and `profile`; `tagents_spawn` SHALL require `role`, `title` and `brief`; `tagents_close` SHALL require `address`. `tagents_project_adopt` SHALL require `session`.

#### Scenario: A project is made
- **WHEN** `tagents_project_new` is called with `dir` and `name` inside tmux
- **THEN** the answer is exit 0 with the name, the pane and where it is, tab-separated, a tmux session of that name exists and `tagents_project_list` names it

#### Scenario: The same name again
- **WHEN** `tagents_project_new` is called with a name that is a project already
- **THEN** the answer is exit 1 and no second session is made

#### Scenario: A profile without a name
- **WHEN** `tagents_project_new` is called with `profile` and no `name`
- **THEN** the call is refused with a message that `profile` needs `name` before it, and nothing is started

#### Scenario: A running session is adopted
- **WHEN** `tagents_project_adopt` is called with `session` naming a running tmux session that is no project
- **THEN** the answer is exit 0 with the name, the pane and where it is, tab-separated, and `tagents_project_list` names the session
