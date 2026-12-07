## ADDED Requirements

### Requirement: The tree file has a title
The tree file SHALL carry five tab-separated fields: role, project, address, the address of the parent and the title taken from `TA_TITLE`, the last one empty when `TA_TITLE` is not set. A file of four fields written by an earlier version SHALL stay valid.

#### Scenario: A worker's first event
- **WHEN** an event arrives for a session whose pane has `TA_ROLE=worker`, `TA_PARENT=p-a` and `TA_TITLE=the title`
- **THEN** `tree/<session id>` holds `worker`, the project, the address, `p-a` and `the title`

#### Scenario: No title
- **WHEN** `TA_TITLE` is not set
- **THEN** the file still has five fields and the fifth is empty
