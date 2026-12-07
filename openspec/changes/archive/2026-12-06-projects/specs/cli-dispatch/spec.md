## ADDED Requirements

### Requirement: The project verb
`tagents project <new|forget|list>` SHALL dispatch to the project commands, and `--ask-project <dir>` SHALL run the dialog of the key.

#### Scenario: A project is listed
- **WHEN** `tagents project list` runs
- **THEN** it prints one line per project
