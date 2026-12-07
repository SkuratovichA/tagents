## ADDED Requirements

### Requirement: Spawn takes its options as name=value too
`tagents spawn` SHALL take each of `--role`, `--title`, `--brief`, `--dir` and `--model` either as two words or as one `--name=value`, so that a caller which builds its command line as `--name=value`, the plugin's MCP server, starts the same chat. A value that starts with a dash stays a value in the one-word form.

#### Scenario: The one-word form
- **WHEN** the main chat of project `app` runs `tagents spawn --role=worker --title=fix --brief=/tmp/b.md`
- **THEN** the chat starts exactly as with `--role worker --title fix --brief /tmp/b.md`
