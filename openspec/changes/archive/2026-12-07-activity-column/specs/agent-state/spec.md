## MODIFIED Requirements

### Requirement: Detail text of each event
The detail of a record SHALL be: for `UserPromptSubmit` the prompt; for `PreToolUse` the tool name followed by its first argument, taken from the tool input's `command`, `file_path`, `pattern`, `path`, `url`, `description` or `prompt`, in that order; for `PostToolUse` the tool name, ` ✓` and, when the call had an argument, a space and the same argument; for `SessionStart` `session <source>`; for `Notification` the message; for `Stop` empty.

#### Scenario: A prompt
- **WHEN** a `UserPromptSubmit` payload with the prompt `hello there` arrives
- **THEN** the detail is `hello there`

#### Scenario: A tool call starts
- **WHEN** a `PreToolUse` payload for the tool `Bash` with the command `ls -la` arrives
- **THEN** the detail is `Bash ls -la`

#### Scenario: A tool call ends
- **WHEN** the `PostToolUse` payload for the tool `Bash` with the command `ls -la` arrives
- **THEN** the detail is `Bash ✓ ls -la`

#### Scenario: A tool call with no argument ends
- **WHEN** a `PostToolUse` payload for the tool `AskUserQuestion` arrives
- **THEN** the detail is exactly `AskUserQuestion ✓`

#### Scenario: A session opens
- **WHEN** a `SessionStart` payload with the source `startup` arrives
- **THEN** the detail is `session startup`

#### Scenario: A turn ends
- **WHEN** a `Stop` payload arrives
- **THEN** the detail is empty

## ADDED Requirements

### Requirement: A path argument is short
An argument that comes from `file_path` or `path` SHALL be stored relative to the payload's `cwd` when it lies under it, else with `~` for the home directory when it lies under that, else unchanged. A directory counts only as a whole path segment. A command, pattern, url, description or prompt SHALL NOT be changed.

#### Scenario: A file under the working directory
- **WHEN** a `PostToolUse` for `Read` of `/work/app/api.py` arrives with `cwd` `/work`
- **THEN** the detail is `Read ✓ app/api.py`

#### Scenario: A directory that is only a string prefix
- **WHEN** a `Read` of `/a/bc/x` arrives with `cwd` `/a/b`
- **THEN** the path is stored whole

### Requirement: A finished call is told by the mark after its first word
A detail SHALL count as a finished call when its first word is followed by ` ✓` and then by the end or a space. Text that only ends in ` ✓`, a command line or a prompt, SHALL NOT.

#### Scenario: A finished call with an argument
- **WHEN** a subagent's file holds `Read ✓ x`
- **THEN** the subagent has no call in flight

#### Scenario: A command that ends in a mark
- **WHEN** a subagent's file holds `Bash echo ✓`
- **THEN** the subagent has a call in flight
