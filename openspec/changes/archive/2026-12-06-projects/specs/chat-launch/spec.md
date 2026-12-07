## ADDED Requirements

### Requirement: A launch can make its session
A launch SHALL create the session it lands in when asked to, and SHALL put the role, project and address variables in the chat's environment, with `-n <name>` for a new chat.

#### Scenario: A project's main chat
- **WHEN** a project is made
- **THEN** the chat's command carries `TA_ROLE=main`, `TA_PROJECT` and `TA_ADDR`
