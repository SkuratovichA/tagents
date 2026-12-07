## ADDED Requirements

### Requirement: The installer brings the installed plugins to the copy's versions
Every run of the installer that installs SHALL run `tagents setup --plugins`, which reads the marketplace and each plugin's version from the managed copy and, in every Claude Code config directory, updates each installed entry whose version differs, in the scope it is installed in.

#### Scenario: A plugin is behind
- **WHEN** `~/.claude` holds `okb@tagents` at 0.3.0 and the copy holds 0.3.3
- **THEN** the marketplace is refreshed once for that directory, `claude plugin update okb@tagents --scope user` runs, and one line says `0.3.0 -> 0.3.3`
- **THEN** a last line says that sessions started before this keep the old plugin until they are restarted

#### Scenario: Everything is current
- **WHEN** every installed plugin is at the copy's version
- **THEN** only `claude plugin list --json` is run, and the exit code is 0

#### Scenario: A plugin is not installed
- **WHEN** a config directory holds none of the marketplace's plugins
- **THEN** nothing is installed there and the exit code is 0

#### Scenario: There is no claude
- **WHEN** `claude` is not on `PATH`
- **THEN** one line says the plugins were not looked at, and the exit code is 0
