## ADDED Requirements

### Requirement: A lead can be started from the list
The verb `lead` on a row in a project's session SHALL ask for a title and a one-line brief in a popup, and start a lead under that project's running main chat exactly as `tagents spawn --role lead --title <title> --brief <file>` does from the main chat's shell, in the project's home directory. Started, the lead SHALL be named on the status line.

#### Scenario: A lead from a chat of the project
- **WHEN** the user presses the lead key on a chat of project `app`, types the title `report editing` and the brief `fix the totals`
- **THEN** a lead window opens in the session `app` with `TA_ROLE=lead`, `TA_PROJECT=app` and `TA_PARENT=app`
- **AND** its brief copy holds `fix the totals` and the paragraphs a lead's brief ends with

### Requirement: A lead is refused where it has no main chat to start under
The verb `lead` SHALL start nothing and say why on the status line when the row is in no project, or when the main chat of its project is not running.

#### Scenario: No main chat running
- **WHEN** the main chat of project `app` is closed and the user presses the lead key on a row of its session
- **THEN** the status line says that the main chat of `app` is not running
- **AND** no window and no brief copy are made

#### Scenario: No project
- **WHEN** the user presses the lead key on a chat in a plain session
- **THEN** the status line says that the row is in no project and nothing is started
