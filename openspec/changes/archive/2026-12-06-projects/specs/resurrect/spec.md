## ADDED Requirements

### Requirement: The main chat comes back as the main chat
A restored chat SHALL start with the role, project and address of its `tree/<session id>` file, so a main chat is still the main chat afterwards.

#### Scenario: The server dies
- **WHEN** a resurrect restores a project's main chat
- **THEN** its environment has `TA_ROLE=main`
