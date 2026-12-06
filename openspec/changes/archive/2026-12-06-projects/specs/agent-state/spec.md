## ADDED Requirements

### Requirement: The tree file
When `TA_ROLE` is set in the pane's environment and `tree/<session id>` does not exist, the hook SHALL write it atomically with the role, project, address and parent, tab-separated.

#### Scenario: A first event of a main chat
- **WHEN** an event arrives for a session whose pane has `TA_ROLE=main`
- **THEN** `tree/<session id>` holds `main` and the project's name
