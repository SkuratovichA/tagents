## MODIFIED Requirements

### Requirement: The project key
The verb `project` SHALL default to `+` and open a dialog for a directory, a name and, when the rules ask, an account; it SHALL be listed in `tagents --keys`, in the `?` window and in `config.example.toml`. The directory is the typed text when it names an existing directory, else the highlighted row, else the typed text, which is refused as not a directory; Esc cancels and an empty list still takes a typed path.

#### Scenario: The default
- **WHEN** `tagents --keys` runs with no config
- **THEN** the verb `project` is on `+`

#### Scenario: A typed path
- **WHEN** the typed text is an existing directory that no row lists
- **THEN** the project is made there

## ADDED Requirements

### Requirement: No default key needs Alt
No verb SHALL default to an `alt-` key, because a Mac's terminal sends Option as a character unless it is set to send it as Alt, so such a default is a key its owner cannot press.

#### Scenario: The defaults
- **WHEN** `tagents --keys` runs with no config
- **THEN** no line's key begins with `alt-`
