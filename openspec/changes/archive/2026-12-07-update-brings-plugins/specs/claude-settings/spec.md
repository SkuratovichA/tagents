## MODIFIED Requirements

### Requirement: The command line, the report and the exit codes
`tagents setup [--check] [--statusline] [--config-dir DIR]... [--hooks-dir DIR]... [--quiet]` and `tagents setup --plugins [--check] [--config-dir DIR]... [--quiet]` SHALL be answered by the `tagents` script itself, print one line per file or plugin with `~` for `$HOME`, send errors to standard error, and exit 0 when all is set up, 1 for a refusal or a failure, 2 for a usage error (`--plugins` with `--statusline` or `--hooks-dir` is one). `--quiet` prints only refusals and errors.

#### Scenario: One line per file
- **WHEN** setup adds `Stop` and the status line to `~/.claude/settings.json`
- **THEN** one line names `~/.claude/settings.json`, what was added and the backup file

#### Scenario: Quiet
- **WHEN** `tagents setup --quiet` runs and every file is set up or already was
- **THEN** nothing is printed and the exit code is 0

#### Scenario: A usage error
- **WHEN** `tagents setup --nosuch` runs, or `--config-dir` has no value
- **THEN** a usage message goes to standard error and the exit code is 2

#### Scenario: The plugins mode with a settings option
- **WHEN** `tagents setup --plugins --statusline` runs
- **THEN** a usage message goes to standard error and the exit code is 2

#### Scenario: A plugin is behind under --check
- **WHEN** `tagents setup --plugins --check` finds an entry behind the copy
- **THEN** a line names the directory, the plugin, its version and the copy's, nothing is updated and the exit code is 1
