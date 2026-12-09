## RENAMED Requirements

- FROM: `### Requirement: Each state has its own glyph and colour`
- TO: `### Requirement: Each state has its own colour`

## MODIFIED Requirements

### Requirement: A group header shows the session and what is going on in it
The header of a group SHALL read `▾ <group name>`, then the group's path with `~` for the home directory when the list is 92 columns wide or more, then the count of blocked agents, then the five-hour cost total. The path of a session group is its saved default directory, else the session's working directory as tmux reports it; the group `no window` shows no path. The header SHALL be bold when a row in the group is not closed (a dimmed window row counts as open), and dim when every row is closed.

#### Scenario: Badges
- **WHEN** a group has one blocked, one idle and one working agent
- **THEN** its header ends with `⚠1`, in bold yellow, and shows no count of the idle or the working one

#### Scenario: Nothing blocked
- **WHEN** no agent in a group is blocked
- **THEN** its header carries no badge

#### Scenario: Narrow pane drops the path
- **WHEN** the list is built for fewer than 92 columns
- **THEN** the header shows the group name and the badge but not the path

#### Scenario: Five-hour total
- **WHEN** a group has spent money in the last five hours, the list is 60 columns wide or more and `cost` is not hidden
- **THEN** its header ends with the total as `$x/5h`

#### Scenario: Session name
- **WHEN** the group is session `release notes`
- **THEN** its header reads `▾ release notes`

#### Scenario: A saved directory
- **WHEN** a default directory is saved for the session and the list is 92 columns wide or more
- **THEN** the header shows that path in the normal colour, and without one it shows the path tmux reports, dim

### Requirement: Each state has its own colour
A row SHALL show its state by the colour of its tree connector (`├─`, `└─`, and the `▸` that marks the window on screen) and by no glyph or word: bold yellow for blocked, cyan for idle, green for working, grey for new, for a running Claude with no hook event yet, and for closed. A row with no connector SHALL show it in the colour of its age cell or its title. The `│` bars of other rows SHALL stay dim. Which state a session is in, and when, is decided by the `agent-state` capability.

#### Scenario: Idle is not blocked
- **WHEN** a session's last turn ended with nothing pending
- **THEN** its connector is cyan, not bold yellow, and no glyph or word is drawn

#### Scenario: Running without a record
- **WHEN** a pane runs Claude but no state record exists for it
- **THEN** its connector is grey, its age column reads `--`, and the detail text is empty

#### Scenario: Working and blocked
- **WHEN** one chat is working and another is blocked
- **THEN** the connector of the first is green and that of the second bold yellow, and neither row starts with a glyph

#### Scenario: A flat list
- **WHEN** the list is flat
- **THEN** the age cell of a working row is green and that of a blocked row bold yellow

#### Scenario: A list narrower than 34 columns
- **WHEN** the list is narrower than 34 columns
- **THEN** the title of a working row is green and that of a blocked row bold yellow

### Requirement: Subagent work is shown in front of the detail
A live row with subagents or live children SHALL start its detail with `⑂N`, N being their number. When subagents have cost money, the detail SHALL also start with `⑂$x`, their share of the cost, only while the `sub` column is shown and `cost` is not hidden. `sub` SHALL be hidden until the user shows it.

#### Scenario: Subagent share
- **WHEN** a session's subagents cost $1.25 and the `sub` column is shown
- **THEN** its detail starts with `⑂$1.25`

#### Scenario: Hidden by default
- **WHEN** a session's subagents cost $1.25 and nothing was ever hidden or shown
- **THEN** its detail shows no `⑂$` share

### Requirement: Columns can be hidden with ctrl-w
`ctrl-w` SHALL open a picker with one line per column — `badge`, `ctx`, `cost`, `sub`, `model`, `acct`, `loc`, `detail` — each showing `[x]` when shown and `[ ]` when hidden. `enter` SHALL toggle the column under the cursor and reload the list behind; the picker SHALL stay open, and `esc` closes it. `sub` SHALL start hidden, and showing it SHALL survive a restart. Hiding a column gives its width to the detail and reorders nothing; hiding `detail` gives its room to the name.

#### Scenario: Toggle twice
- **WHEN** the user presses `enter` on `cost` in the picker twice
- **THEN** the first press hides it (its row reads `[ ] cost`) and the second shows it again

#### Scenario: Picker stays open
- **WHEN** the user presses `enter` on a column
- **THEN** the picker is still on screen with the checkmark flipped and the cursor on the same row

#### Scenario: Sub starts hidden
- **WHEN** no state file exists
- **THEN** `tagents --hidden-cols` reports `sub` and its picker row reads `[ ] sub`

#### Scenario: Showing sub
- **WHEN** the user presses `enter` on `sub`
- **THEN** nothing is hidden, the state file holds `+sub`, and the share is drawn

#### Scenario: Sub stays shown after a restart
- **WHEN** the state file holds a `+sub` line and the dashboard is started again
- **THEN** the `sub` column is shown

#### Scenario: Hiding sub again
- **WHEN** the user presses `enter` on `sub` a second time
- **THEN** the `+sub` line is removed from the state file and the share is no longer drawn

#### Scenario: The environment overrides
- **WHEN** `TA_HIDE_COLS` holds a list of columns
- **THEN** that list decides what is hidden, over the state file and the default

### Requirement: Hiding cost hides every dollar
Hiding `cost` SHALL remove the cost column, the `⑂$` subagent share (while `sub` is shown) and the project header's `/5h` total, and SHALL keep the `⑂N` subagent count, which is not money. When usage tracking is off, `cost` SHALL NOT be offered in the picker and `tagents --hidden-cols` SHALL report it as hidden, while the saved file is left as it was so the choice returns when tracking is switched on.

#### Scenario: Count stays
- **WHEN** `cost` is hidden for a session with two live subagents
- **THEN** its detail still starts with `⑂2` and shows no dollar figure

#### Scenario: Other columns stay
- **WHEN** only `cost` is hidden
- **THEN** the context and model columns are still drawn

### Requirement: A list narrower than 34 columns is compact
Below 34 columns a row SHALL be a mark column and the title in the colour of its state, clipped with `…` and no wider than the list's width minus 3, with no state glyph, with a child one column further in, no tree glyph and no other column. A group header SHALL be its name alone, and the key header SHALL be empty.

#### Scenario: A compact list
- **WHEN** the list is 20 columns wide
- **THEN** no row is wider than 17 columns and none carries `├`, `└` or `─`

#### Scenario: The header follows the width
- **WHEN** the list is resized from 20 to 80 columns
- **THEN** the key header is drawn again

### Requirement: Sessions with no pane are listed as headless
A session started with `claude -p` by a daemon, a job or `nohup`, with no tmux pane in its ancestry, SHALL be listed in the group `no window`, with `headless` in the location column. It is live while the process id its record names is alive, and shows the ordinary states.

#### Scenario: Headless row location
- **WHEN** a headless session is running
- **THEN** its location column reads `headless` where other rows show a pane

#### Scenario: Ended headless session
- **WHEN** the process of a headless session has exited
- **THEN** its row is dimmed, with a grey connector, and its detail reads `headless, ended — nothing to resume`

#### Scenario: Its name
- **WHEN** a headless session has no label of its own
- **THEN** its name is `$TA_LABEL` as announced at launch, else the title the session gave itself, else the directory name
