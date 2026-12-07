## MODIFIED Requirements

### Requirement: The installer runs setup when the registration may have changed
`install.sh` SHALL run `tagents setup`, the settings mode, after it installed the hooks and the LaunchAgent, with `--quiet` under `--quiet` and each of its `--hooks-dir`: on a first install, and on an update to a commit whose `hooks/claude-settings.json` differs from the one it moved from, and on no other run. It SHALL NOT run it under `--check`. A failure SHALL be a warning, and the run ends with exit 1 after everything else is installed.

#### Scenario: A first install
- **WHEN** `install.sh` runs on a machine with no managed copy
- **THEN** it ends by running `tagents setup`, and `~/.claude/settings.json` registers the hook

#### Scenario: An update that changes the registration
- **WHEN** an update moves the copy to a commit whose `hooks/claude-settings.json` differs from the previous one
- **THEN** setup runs once at the end of that update

#### Scenario: An update that does not
- **WHEN** an update moves the copy and `hooks/claude-settings.json` is the same in both commits, or the copy is already up to date
- **THEN** the settings mode does not run, so an entry the person removed stays removed, while `tagents setup --plugins` runs as the plugins requirement says

#### Scenario: A check
- **WHEN** `install.sh --check` runs
- **THEN** neither mode of setup runs and no `settings.json` is touched

#### Scenario: Setup fails
- **WHEN** setup exits 1 during an install, because one `settings.json` is not valid JSON
- **THEN** the installer prints a warning, finishes everything else, and exits 1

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
