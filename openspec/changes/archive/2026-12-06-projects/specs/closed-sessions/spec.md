## ADDED Requirements

### Requirement: A resumed chat keeps its role
Resuming a session from the picker SHALL set the role, project and address from its `tree/<session id>` file.

#### Scenario: Resuming a main chat
- **WHEN** a closed main chat is resumed
- **THEN** it starts with `TA_ROLE=main`
