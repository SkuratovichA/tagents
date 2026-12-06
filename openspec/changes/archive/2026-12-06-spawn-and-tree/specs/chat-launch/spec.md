## ADDED Requirements

### Requirement: A chat started for a project carries its place
A launch for a project SHALL take its role, project, address, parent and title from `LAUNCH_ROLE`, `LAUNCH_PROJECT`, `LAUNCH_ADDR`, `LAUNCH_PARENT` and `LAUNCH_TITLE` and put them in the chat's environment as `TA_ROLE`, `TA_PROJECT`, `TA_ADDR`, `TA_PARENT` and `TA_TITLE`; a parent or a title that is empty SHALL not be set. A title SHALL be quoted so that any character arrives unchanged.

#### Scenario: A title with every kind of character
- **WHEN** a lead is started with a title holding quotes, `$`, a backtick, `#` and a backslash
- **THEN** `TA_TITLE` in the chat is that title character for character

### Requirement: A new chat gets a name, a model and a first prompt
A new chat of a project SHALL be started with `-n <address>`, then `--model <alias>` when `LAUNCH_MODEL` is set, then `LAUNCH_PROMPT` as its first prompt. A resume SHALL set the place again and SHALL pass none of these.

#### Scenario: A resumed worker
- **WHEN** the session of a worker is resumed
- **THEN** its environment has the role, project, address, parent and title it was started with and its arguments have no `-n` and no prompt
