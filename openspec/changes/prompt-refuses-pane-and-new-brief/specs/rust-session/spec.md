## MODIFIED Requirements

### Requirement: The texts come from one catalogue
Every line the five verbs print that is not an outcome, an event or a JSON document SHALL come from `spec/cli/messages.json` in the language `TAGENTS_LOCALE` and the environment choose, and no text SHALL be copied into the Rust code. The lines `exit=...` and `spawn ENOTDIR` are node's own words in both languages.

#### Scenario: Both languages
- **WHEN** each of `missingOption`, `unknownOption`, `noPrompt`, `badRef`, `abortPaneAgent`, `promptPaneAgent` and `nothingToAbort` is triggered in `en` and in `ru`
- **THEN** stderr equals the node CLI's for the same call, except `promptPaneAgent`, which the node CLI of the oracle tag does not have

## ADDED Requirements

### Requirement: The refusal of a prompt to a pane is the binary's own
The refusal of `session prompt` for a record keyed by a pane's number SHALL be a place where the binary and the node CLI of the oracle tag differ on purpose: node starts the child, the binary prints `promptPaneAgent`, leaves stdout empty and exits 3. The parity suite SHALL state what the binary prints instead, and `docs/architecture/rust-core.md` SHALL list it.

#### Scenario: Node starts the stub, the binary refuses
- **WHEN** the parity suite runs `session prompt` with the key of a pane's record
- **THEN** the binary's stderr holds the `promptPaneAgent` text, its exit code is 3, the stub is not started, and the node CLI is not compared
