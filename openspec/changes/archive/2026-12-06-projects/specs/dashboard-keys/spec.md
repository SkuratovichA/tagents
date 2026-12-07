## ADDED Requirements

### Requirement: The project key
The verb `project` SHALL default to `alt-n` and open a dialog for a directory, a name and, when the rules ask, an account; it SHALL be listed in `tagents --keys`, in the `?` window and in `config.example.toml`.

#### Scenario: The default
- **WHEN** `tagents --keys` runs with no config
- **THEN** the verb `project` is on `alt-n`
