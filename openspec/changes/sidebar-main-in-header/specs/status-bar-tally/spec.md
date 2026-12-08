## MODIFIED Requirements

### Requirement: What is counted
The tally SHALL count every row the list draws by its state, except a group header: a header carries the state of its most urgent member and counting it would show one blocked agent twice. The header of a project whose main chat has no row of its own is the one exception, and is counted once, by the state of that chat. The count SHALL be the same whether the list is grouped or flat. Only blocked, done and working are shown, and the new and closed states are not.

#### Scenario: Grouped and flat give the same tally
- **WHEN** there are blocked, done and working agents spread over several projects
- **THEN** the tally of the grouped list and of the flat list is identical
- **AND** it equals the count of the non-header rows by state, with the main chat of each project counted for its header
