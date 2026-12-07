## ADDED Requirements

### Requirement: The installer brings the installed plugins to the copy's versions
Every run of the installer that installs SHALL run `tagents setup --plugins`, which reads the marketplace and each plugin's version from the managed copy and, in every Claude Code config directory, updates each installed entry older than the copy, in the scope it is installed in. An entry newer than the copy, an entry of scope `managed` and an entry whose project folder is gone SHALL be left alone.

#### Scenario: A plugin is behind
- **WHEN** `~/.claude` holds `okb@tagents` at 0.3.0 and the copy holds 0.3.3
- **THEN** the marketplace is refreshed once for that directory, `claude plugin update okb@tagents --scope user` runs, and one line says `0.3.0 -> 0.3.3`
- **THEN** a last line says that sessions started before this keep the old plugin until they are restarted

#### Scenario: Everything is current
- **WHEN** every installed plugin is at the copy's version
- **THEN** only `claude plugin list --json` is run, one line says the plugins are up to date, and the exit code is 0

#### Scenario: A plugin is not installed
- **WHEN** a config directory holds none of the marketplace's plugins
- **THEN** nothing is installed there and the exit code is 0

#### Scenario: There is no claude
- **WHEN** `claude` is not on `PATH`
- **THEN** one line says the plugins were not looked at, and the exit code is 0

#### Scenario: An entry ahead of the copy
- **WHEN** an entry is at 0.100.0 and the copy holds 0.22.2
- **THEN** one line says it is ahead of the copy's version and left alone, no update is called, and the exit code is 0, with and without `--check`

#### Scenario: A managed entry
- **WHEN** an entry of scope `managed` is behind the copy
- **THEN** it is not counted behind, no update is called, and the exit code is 0

#### Scenario: A project folder that is gone
- **WHEN** the only entry behind is of scope `project` or `local` and its folder no longer exists
- **THEN** one line says the folder is gone and the entry is skipped, there is no marketplace update, and the exit code is 0, with and without `--check`

#### Scenario: The mode fails
- **WHEN** `tagents setup --plugins` exits 1 during an install
- **THEN** the installer finishes everything else, prints that the plugins were not all brought up to date and names `tagents setup --plugins`, and exits 1

#### Scenario: A check
- **WHEN** `install.sh --check` runs
- **THEN** `tagents setup --plugins` does not run
