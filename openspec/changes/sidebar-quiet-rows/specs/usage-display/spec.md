## MODIFIED Requirements

### Requirement: Subagent share and the five-hour total are estimates
When subagents or workflows account for any of a session's spend, and the `sub` column is shown, its row SHALL show their dollars as a `~`-less dim `⑂` figure next to the live-subagent count, priced from the transcript, because the ledger gives no breakdown. A project header SHALL show the sum of its sessions' dollars over the last five hours as `/5h`, when it is above zero. Hiding the cost column SHALL remove every dollar figure with it: the column, the subagent share and the `/5h` total.

#### Scenario: A workflow-heavy session
- **WHEN** a session's subagents spent $1.25 by the estimate and `sub` is shown
- **THEN** its row shows `⑂$1.25` before the detail text

#### Scenario: The cost column is hidden
- **WHEN** the cost column is hidden
- **THEN** no row shows the `⑂` dollars and no header shows `/5h`

#### Scenario: The sub column is hidden
- **WHEN** the `sub` column is hidden, as it is by default
- **THEN** no row shows the `⑂` dollars, and the `/5h` total of a header is unaffected
