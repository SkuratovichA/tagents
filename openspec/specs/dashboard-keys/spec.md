# dashboard-keys Specification

## Purpose
Every key binding of the tagents dashboard, what each one does to the row under the cursor, how the keys are moved in the config, and the one-line header and the `?` window that make them discoverable.

## Requirements

### Requirement: The default keys
The dashboard SHALL bind by default: `enter` and double-click open; `ctrl-s` beside; `ctrl-n` new; `ctrl-p` pick; `ctrl-a` shell; `ctrl-g` goto; `ctrl-e` send; `ctrl-r` and `F2` rename; `ctrl-d` dir; `ctrl-u` undock; `ctrl-x` kill; `ctrl-t` tree; `ctrl-o` order; `ctrl-f` collapse; `ctrl-v` preview; `ctrl-l` refresh; `ctrl-w` columns; `$` usage; `ctrl-y` closed; `?` keys; `ctrl-q` quit. Every key acts on the row the cursor is on.

#### Scenario: Table of keys
- **WHEN** the user runs `tagents --keys`
- **THEN** it prints one `key<TAB>verb<TAB>description` line per bound verb in the order open, beside, new, pick, shell, goto, send, rename, undock, kill, tree, preview, refresh, columns, usage, closed, keys, quit, order, dir, collapse, followed by an `esc` line
- **AND** in the verb column a verb the list runs itself carries a leading colon (`:tree`, `:order`, `:collapse`, `:preview`, `:refresh`, `:columns`, `:usage`, `:closed`, `:quit`), the `keys` line's verb is `:none`, and the `esc` line's verb is `:quit`

#### Scenario: Header of a session acts on the session
- **WHEN** the cursor is on the header of a session and the user presses `enter`
- **THEN** the viewport shows the session's last-used window

#### Scenario: Header acts on its stand-in
- **WHEN** the cursor is on the header of a project group of rows with no window and the user presses `enter`
- **THEN** the agent in the first row of that group is opened

### Requirement: Keys can be moved in the config
A `keys:` block in the configuration file SHALL map a verb (`open`, `beside`, `new`, `pick`, `shell`, `goto`, `send`, `rename`, `dir`, `undock`, `kill`, `tree`, `order`, `collapse`, `preview`, `refresh`, `columns`, `usage`, `closed`, `keys`, `quit`) to a key; a verb not named keeps its default, and an entry for any other verb, such as the retired `borrow`, SHALL be ignored. The key is what fzf is handed and what `?` and `tagents --keys` list.

#### Scenario: Moved key
- **WHEN** the config has `keys: {closed: ctrl-o, goto: ctrl-y}`
- **THEN** `ctrl-o` opens the closed-session picker, `ctrl-y` goes to the agent, and `tagents --keys` lists `ctrl-o` for `:closed` and `ctrl-y` for `goto`

#### Scenario: A retired verb
- **WHEN** the config has `keys: {borrow: ctrl-b}`
- **THEN** nothing is bound to `ctrl-b` and `tagents --keys` has no line for it

#### Scenario: The shell key moved
- **WHEN** the config has `keys: {shell: alt-s}`
- **THEN** `alt-s` opens a shell window, `ctrl-a` does not, and `tagents --keys` lists `alt-s` for `shell`

#### Scenario: The dir key moved
- **WHEN** the config has `keys: {dir: alt-d}`
- **THEN** `alt-d` asks for the session's default directory, `ctrl-d` does not, and `tagents --keys` lists `alt-d` for `dir`

### Requirement: Rename and open keep their other bindings
`TA_RENAME_KEY` SHALL be honoured for `rename` when the config names no key for it. `F2` SHALL stay bound to rename and double-click to open, whatever the config moves.

#### Scenario: F2 after a move
- **WHEN** the config has `keys: {rename: ctrl-k}`
- **THEN** `ctrl-k` and `F2` both rename and double-click still opens

### Requirement: Only keys fzf knows are accepted
A configured key SHALL be one of `ctrl-a`…`ctrl-z`, `alt-a`…`alt-z`, `alt-0`…`alt-9`, `f1`…`f12`, `enter`, `tab`, `btab`, `space`, `bspace`, `del`, `esc`, `up`, `down`, `left`, `right`, `home`, `end`, `pgup`, `pgdn`, or a single printable character other than a space, a tab, a backslash or a quote. Any other value SHALL be refused: the verb keeps its default and the reason is reported.

#### Scenario: Unknown name
- **WHEN** the config has `keys: {closed: bogus}`
- **THEN** `ctrl-y` still opens the closed picker, nothing is bound to `bogus`, and `tagents --keys` prints `# keys.closed: 'bogus' is not a key fzf knows — using ctrl-y`

### Requirement: Two verbs never share a key
When two verbs are configured onto one key, the verb earlier in the order of the default table SHALL keep it and the later one SHALL fall back to its default; if that is taken too, the verb SHALL be left unbound and contribute no binding at all. An unbound verb SHALL have no row in `tagents --keys` or in the `?` window.

#### Scenario: Clash
- **WHEN** the config has `keys: {send: ctrl-g}`
- **THEN** `ctrl-g` still goes to the agent, `send` stays on `ctrl-e`, and `tagents --keys` prints `# keys.send: ctrl-g is taken already — using ctrl-e`

#### Scenario: Both taken
- **WHEN** a verb's configured key and its default are both held by earlier verbs
- **THEN** the note says the verb is unbound and no binding for it is passed to fzf

### Requirement: Key complaints are shown where the user will see them
Complaints about keys SHALL be shown once per start of the dashboard as tmux messages prefixed `tagents: `, and by `tagents --keys` as lines prefixed `# `. A config with something wrong in it SHALL also put a summary item such as `config: 1 problem (tagents --check)` in the dashboard header for as long as it is wrong. The `configuration` capability defines the checks.

#### Scenario: Header carries the problem count
- **WHEN** a configured profile points at a directory that does not exist
- **THEN** the header contains `config: 1 problem (tagents --check)` and a good config shows no such item

### Requirement: The header is one line
The header above the list SHALL be one line of items joined by ` · `: the `enter` key with its label (`open here` in the dashboard's list, `open in dashboard` in a popup), `? keys`, and `ctrl-q quit` (left out in a popup), then the config summary if there is one. When the items do not fit the pane, the header SHALL wrap at the list's width minus 4 onto at most four lines, never dropping an item. `tagents --header [COLS] [LABEL] [QUIT ITEM]` prints it for a width.

#### Scenario: One line
- **WHEN** `tagents --header 100 'open here' 'ctrl-q quit'` is run
- **THEN** one line is printed, naming `enter open here` and `? keys`

#### Scenario: Narrow pane
- **WHEN** the width is 34
- **THEN** every item is still printed, on two lines

#### Scenario: Popup header
- **WHEN** the quit item is empty
- **THEN** the header has no `ctrl-q`

### Requirement: The ? window lists every key and runs the one picked
`?` SHALL open a window listing every key of the table with a one-line description, searchable by the verb's words, headed by `every key — enter runs the one you pick`. `enter` SHALL run the chosen verb on the row the cursor was on and `esc` closes the window. The quit rows (`ctrl-q`, and `esc` in a popup) are listed dim and, if picked, only close the window. Every bound key SHALL have a row and every row a binding.

#### Scenario: Picking undock
- **WHEN** a chat is joined into another window and the user picks `undock` in the window
- **THEN** the chat is broken out into a window of its own and the agent is still alive

#### Scenario: Picking a quit row
- **WHEN** the user picks `quit`
- **THEN** the window closes, nothing is killed and the list keeps running

#### Scenario: Searching by word
- **WHEN** the user types `undock` into the window
- **THEN** the row for the undock key is found

### Requirement: Keys that ask a question work from the ? window
Verbs that ask a question — rename, send, kill, pick, and open on a closed row whose account is unknown — SHALL ask inline in the `?` window's own terminal, since a popup cannot open a second popup, and SHALL really take effect.

#### Scenario: Rename from the window
- **WHEN** the user picks `rename` in the `?` window and types `zzname`
- **THEN** the session's label is `zzname`

### Requirement: The ? window and ctrl-w cost two filter-query keys
`?` and `ctrl-w` SHALL be taken off fzf's filter query: `?` cannot be typed into it, and `ctrl-w` does not delete the word before the cursor.

#### Scenario: Backspace remains
- **WHEN** the user wants to correct the filter query
- **THEN** `bspace` still deletes characters

### Requirement: ctrl-q quits and esc does not
In the dashboard's list `ctrl-q` SHALL end the dashboard and `esc` SHALL do nothing, so the dashboard cannot be closed by accident. The dashboard SHALL turn off terminal flow control so `ctrl-s` and `ctrl-q` reach the list. If fzf exits for any other reason the dashboard SHALL start it again, and give up with a message after five exits within a second of starting.

#### Scenario: Esc ignored
- **WHEN** the user presses `esc` in the dashboard's list
- **THEN** the list stays up

#### Scenario: Not in tmux
- **WHEN** `tagents` is started outside tmux with no session name known
- **THEN** it prints `tagents: not inside tmux` on standard error and exits 1

### Requirement: Open selects the agent's row and resumes closed ones
`enter` SHALL select the agent's row as the `window-rows` capability describes, showing the agent's window in the viewport and leaving the cursor on the row; on a closed row it SHALL resume the session and then select it (see `chat-launch`). A row marked live whose pane is no longer a running Claude SHALL be settled by session id, as the scenarios say.

#### Scenario: Stale click
- **WHEN** `--act open` is given a pane that has been killed but whose session id is on record
- **THEN** the session is resumed from that record, on the account it ran on, and no lock is left behind

#### Scenario: Another pane runs it
- **WHEN** a live pane other than the one named runs that session
- **THEN** that pane is opened

#### Scenario: Unknown session
- **WHEN** no record names the session
- **THEN** nothing is resumed, the message `tagents: that chat has ended and left no record — ctrl-y lists closed sessions` is shown and the command exits 0

### Requirement: ctrl-e types a line into the agent
`ctrl-e` SHALL ask `send to <pane>` and type the answer, literally, into the agent's pane followed by a newline after a short pause. An empty line or `ctrl-c` cancels, and the question gives up after 300 seconds.

#### Scenario: Empty line
- **WHEN** the user presses `enter` on an empty line
- **THEN** nothing is sent

### Requirement: ctrl-r names an agent
`ctrl-r` and `F2` SHALL open a one-line dialog seeded with the agent's current name. The answer is stored as the label of the session id, or of the pane when it has none, in `labels.tsv` in the state directory (one `key<TAB>name` line per label), and the agent's tmux window is renamed with it. An answer replaces the label of both keys. An empty answer removes the label; `esc` leaves it as it was.

#### Scenario: Name stored
- **WHEN** the user answers `newname` to the dialog of session `sid-rename`
- **THEN** `labels.tsv` holds `sid-rename<TAB>newname`

#### Scenario: Empty clears
- **WHEN** the user answers with an empty line
- **THEN** the label is removed and the row shows the pane title again

#### Scenario: Empty clears a label left under the pane
- **WHEN** an agent has a label under its session and another under its pane, and an empty name is given
- **THEN** both lines are gone from `labels.tsv` and the row shows the pane title

#### Scenario: From outside
- **WHEN** `tagents --label <session id> NAME` is run
- **THEN** the same label is stored, and with an empty id the command prints a message and exits 2

### Requirement: tagents --label names an agent from outside
`tagents --label` SHALL take a session id or a pane id and name the agent as `ctrl-r` does. A name given for a pane whose record names a session SHALL be stored under that session.

#### Scenario: By a pane with a session
- **WHEN** `tagents --label %12 NAME` is run, the record of `%12` names session `sid-a`, and `sid-a` already has a label
- **THEN** `labels.tsv` holds `sid-a<TAB>NAME` and no line for `%12`, and the row and the window show `NAME`

#### Scenario: By a pane with no session
- **WHEN** `tagents --label %12 NAME` is run and `%12` has no record naming a session
- **THEN** `labels.tsv` holds `%12<TAB>NAME`

### Requirement: ctrl-x kills an agent after asking
`ctrl-x` SHALL ask `kill this agent?`, naming the agent, its tmux location and what will happen, and SHALL act only on `y`, `yes` or their capitals; anything else, or no answer within 60 seconds, cancels. Confirming SHALL hang up the Claude and close its pane (and its window when it was the only pane there), ring the refresher's channel and leave the session resumable as a closed row.

#### Scenario: Confirmed
- **WHEN** the user answers `y` for a live agent
- **THEN** its pane is gone and its row becomes `closed — enter resumes it`

#### Scenario: Anything else
- **WHEN** the user answers `n` or presses enter on an empty line
- **THEN** nothing is killed

#### Scenario: The dashboard survives
- **WHEN** the user confirms on the only chat of a window
- **THEN** the window is closed and the dashboard still holds the list and the viewport

### Requirement: The kill question checks the pane when it is asked
Whether the pane exists SHALL be checked when the question is asked, not taken from the row.

#### Scenario: A pane that closed since the row was drawn
- **WHEN** the user presses `ctrl-x` on a row whose pane has closed since the list was drawn
- **THEN** the question treats the agent as having no pane

### Requirement: ctrl-x on a closed row forgets it
On a row with no pane left, `ctrl-x` SHALL ask `forget this closed session?` and, when confirmed, delete the row's record, subagent files and prompt-time file and ring the refresher's channel so the row disappears; the transcript is not touched. On a pane-less row this is the only effect of `ctrl-x`.

#### Scenario: Forgotten
- **WHEN** the user confirms on a closed row
- **THEN** the row does not appear in the list

### Requirement: Pane verbs refuse pane-less rows
On a headless or child row, `enter`, `ctrl-s`, `ctrl-g`, `ctrl-e` and `ctrl-r` SHALL only show a one-line notice: `tagents: headless session — no pane to open, type into or rename (ctrl-v follows its log)` or, for a child, `tagents: child session — no pane to open, type into or rename (ctrl-v shows its transcript)`.

#### Scenario: Headless enter
- **WHEN** the user presses `enter` on a headless row
- **THEN** the headless notice is shown and no window is created

### Requirement: A dimmed row refuses only the verbs that need a chat
On a dimmed window row `enter` and `ctrl-g` SHALL select the window and `ctrl-x` SHALL ask to kill it, as the `window-rows` capability describes, `ctrl-n` and `ctrl-p` SHALL start a chat and `ctrl-a` a shell in the row's session, while `ctrl-s`, `ctrl-u`, `ctrl-e` and `ctrl-r` SHALL only show `tagents: that window runs no chat`.

#### Scenario: Dimmed row
- **WHEN** the user presses `ctrl-e` on a dimmed window row
- **THEN** nothing is typed anywhere and `tagents: that window runs no chat` is shown

#### Scenario: ctrl-x on a dimmed row asks
- **WHEN** the user presses `ctrl-x` on a dimmed window row
- **THEN** `kill this window?` is asked and `tagents: that window runs no chat` is not shown

#### Scenario: ctrl-a on a dimmed row
- **WHEN** the user presses `ctrl-a` on a dimmed window row of session `scratch`
- **THEN** a new window of `scratch` runs a shell and `tagents: that window runs no chat` is not shown

### Requirement: Dashboard-level keys
`ctrl-t` toggles tree and flat, `ctrl-o` switches order, `ctrl-f` collapses (`cockpit`), `ctrl-l` reloads the list now, `ctrl-w` opens the column picker, `ctrl-v` the preview (all in `dashboard-list`), `$` opens the month's usage per day (the `usage-accounting` capability), `ctrl-y` the closed-session picker (`closed-sessions`), `ctrl-n` and `ctrl-p` start an agent (`chat-launch`), and `ctrl-a` opens a shell window (`window-rows`). The list SHALL also reload when its window is resized.

#### Scenario: Refresh
- **WHEN** the user presses `ctrl-l`
- **THEN** the list is rebuilt from the records at once

### Requirement: $ says when usage is off
`$` with `usage.watch` unset SHALL open nothing and show `tagents: usage is off — set usage.watch to the profile to track`, so that the key never looks broken.

#### Scenario: Usage off
- **WHEN** `usage.watch` is unset and the user presses `$`
- **THEN** no window opens and `tagents: usage is off — set usage.watch to the profile to track` is shown

### Requirement: A verb can be run from outside with --act
`tagents --act VERB PANE STATE SESSION DIR` SHALL run one of the verbs `open`, `beside`, `goto`, `send`, `rename`, `preview`, `new`, `pick`, `shell`, `undock`, `kill`, `usage`, `closed`, `keys`, `columns` exactly as its key does, with the fields of the row as arguments.

#### Scenario: Open by hand
- **WHEN** `tagents --act open %5 live sid-x ~/projects/app` is run
- **THEN** the agent in `%5` is opened as if `enter` had been pressed on its row

#### Scenario: A shell by hand
- **WHEN** `tagents --act shell @7 none '' ~/app` is run and window `@7` is in session `scratch`
- **THEN** a new window of `scratch` runs a shell in `~/app`

### Requirement: ctrl-s joins beside, ctrl-g goes there
`ctrl-s` SHALL join the agent's pane into the window on screen beside its chat, as the `window-rows` capability describes; a closed row is resumed first and then joined. `ctrl-g` SHALL take the terminal itself to where the agent lives, as the next requirement says, and never resumes: on a closed row it SHALL do nothing but show `tagents: that chat is closed — enter resumes it`.

#### Scenario: Join keeps the cursor
- **WHEN** the user presses `ctrl-s` on a live agent that lives in another window
- **THEN** its pane is beside the chat of the window on screen and the cursor has not moved

#### Scenario: Goto a closed row
- **WHEN** the user presses `ctrl-g` on a closed row
- **THEN** nothing is resumed and the message `tagents: that chat is closed — enter resumes it` is shown

### Requirement: ctrl-g leaves the dashboard for the agent's own window
With the cockpit up, `ctrl-g` on a live row SHALL switch the most recently active terminal that is not the viewport's to the agent's own session, select the window and the agent's pane, and so leave the dashboard. It SHALL NOT point the viewport anywhere. On a group header it SHALL go to that session's own selected window.

#### Scenario: A live row
- **WHEN** the cursor is on the row of a chat in `personal:2` and the user presses `ctrl-g`
- **THEN** the user's terminal shows the session `personal` and its window 2, the chat's pane is active, and the terminal no longer shows the session `tagents`

#### Scenario: A header
- **WHEN** the user presses `ctrl-g` on the header `scratch`
- **THEN** the user's terminal shows the window the session `scratch` has selected

#### Scenario: A window that is gone
- **WHEN** the row's window was closed after the row was drawn and the user presses `ctrl-g`
- **THEN** nothing moves and `tagents: that window is gone` is shown

#### Scenario: No terminal
- **WHEN** `tagents --act goto` runs on a live row while no terminal is attached to the tmux server
- **THEN** nothing moves and `tagents: no terminal to take there` is shown

#### Scenario: A notification's click
- **WHEN** `tagents --goto %12` runs with the cockpit up
- **THEN** the viewport shows the window of `%12` and the terminal stays where it was, because that verb makes the selection `enter` makes

### Requirement: ctrl-g shares the session with the viewport and works without a cockpit
When the agent's window is in the session the viewport shows, the viewport SHALL show that window too, because a tmux session has one current window. With no cockpit up, `ctrl-g` SHALL select the window and switch the terminal to it, and SHALL NOT bring the cockpit up.

#### Scenario: The agent lives in the session the viewport shows
- **WHEN** the viewport shows `personal:1` and the user presses `ctrl-g` on a chat in `personal:2`
- **THEN** the user's terminal shows `personal:2` and the viewport shows `personal:2` too

#### Scenario: No cockpit
- **WHEN** no cockpit is up and the user presses `ctrl-g` on a live row
- **THEN** the window is selected, the terminal is switched to it and no session `tagents` appears

### Requirement: ctrl-u breaks a joined chat out
`ctrl-u` SHALL break the chat of the row under the cursor out of the window it was joined into, as the `window-rows` capability describes. On a chat that is not joined it SHALL do nothing but show `tagents: that chat is not joined to another window`.

#### Scenario: A joined chat
- **WHEN** the user presses `ctrl-u` on a chat that was joined with `ctrl-s`
- **THEN** it is the only pane of a new window of its home session and its process is still running

#### Scenario: A chat that was never joined
- **WHEN** the user presses `ctrl-u` on a chat of a window of its own
- **THEN** nothing moves and the message `tagents: that chat is not joined to another window` is shown

### Requirement: The project key
The verb `project` SHALL default to `+` and open a dialog for a directory, a name and, when the rules ask, an account; it SHALL be listed in `tagents --keys`, in the `?` window and in `config.example.toml`. The directory is the typed text when it names an existing directory, else the highlighted row, else the typed text, which is refused as not a directory; Esc cancels and an empty list still takes a typed path.

#### Scenario: The default
- **WHEN** `tagents --keys` runs with no config
- **THEN** the verb `project` is on `+`

#### Scenario: A typed path
- **WHEN** the typed text is an existing directory that no row lists
- **THEN** the project is made there

### Requirement: No default key needs Alt
No verb SHALL default to an `alt-` key, because a Mac's terminal sends Option as a character unless it is set to send it as Alt, so such a default is a key its owner cannot press.

#### Scenario: The defaults
- **WHEN** `tagents --keys` runs with no config
- **THEN** no line's key begins with `alt-`
