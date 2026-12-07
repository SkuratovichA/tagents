## MODIFIED Requirements

### Requirement: The search finds a session by its tags
A row of `tagents --list` whose session has tags SHALL carry, at the end of its second field, as many spaces as the list is wide and at least 300, the tags, a space and the tags in upper case, so that nothing of them is drawn and the dashboard's fzf, which runs with `--no-hscroll`, matches them. A row of a session without tags and without pull request numbers SHALL be exactly what it was, and the width of the list SHALL not depend on the tags.

#### Scenario: A query in all lower case or all upper case
- **WHEN** one of two sessions has the tag `proj-123` and the query is `proj-123` or `PROJ-123`
- **THEN** fzf keeps the row of that session and not the other

#### Scenario: A query that mixes the cases
- **WHEN** one of two sessions has the tag `proj-123` and the query is `Proj-123`
- **THEN** fzf keeps neither row, because its smart-case search is case-sensitive once the query has a capital letter

#### Scenario: An untagged row
- **WHEN** a session is tagged
- **THEN** the rows of the other sessions are byte for byte what they were before

## ADDED Requirements

### Requirement: The hook files the pull request numbers a session mentions
The state hook SHALL keep in `prs/<session id>` of the state directory one line with the pull request numbers its session mentioned, separated by single spaces, the 20 mentioned most recently with the latest last: a number mentioned again moves to the end, and the one mentioned longest ago is dropped when a new one would make 21. It SHALL rewrite the file only when the line changed.

#### Scenario: A prompt and a URL
- **WHEN** a prompt says `look at PR #640` and a later one says `and pull request 641, see https://github.com/acme/shop/pull/642/files`
- **THEN** `prs/<session id>` holds `640 641 642`

#### Scenario: A number already filed
- **WHEN** a later event mentions the number the file ends with
- **THEN** the file is not written again

#### Scenario: A number mentioned again
- **WHEN** a session holds 20 numbers, mentions its first and then a new one
- **THEN** the file holds 20: the first one and the new one are the last two, and the second-oldest is gone

### Requirement: The hook files for a session id that is a name
The hook SHALL file nothing for a session id that holds a slash or is `.` or `..`, so no file is made outside `prs/`. It SHALL take the numbers from the `jq` call that parses the event, so an event with no number costs no process, and it SHALL file them for an event of a subagent too.

#### Scenario: A session id that is a path
- **WHEN** an event carries the session id `/../../x`
- **THEN** no file is made in `prs/` or outside it

### Requirement: The hook reads only the texts that name a pull request
For each event the hook SHALL look at the prompt of `UserPromptSubmit`, the command of a Bash `PreToolUse` or `PostToolUse`, and the last message of `Stop`, and for a Bash `PostToolUse` whose command contains `gh pr create` also every string of the response. It SHALL NOT read the response of any other command. It SHALL clip each text to its first 200000 characters.

#### Scenario: A created pull request
- **WHEN** a `PostToolUse` of `gh pr create --fill 2>&1` has a response, an object with `stdout` or a plain string, holding `https://github.com/acme/shop/pull/645`
- **THEN** 645 is filed and 2 is not

#### Scenario: The response of another command
- **WHEN** a `PostToolUse` of `gh pr list --limit 30` has a response that holds two pull request URLs
- **THEN** nothing is filed and no file is made

### Requirement: The hook files few numbers and survives a strange payload
The hook SHALL file at most five numbers per event, after dropping the duplicates of the event. A payload of a shape it does not expect SHALL file nothing and SHALL NOT keep the state of the event from being recorded.

#### Scenario: Seven numbers in one event
- **WHEN** one prompt names seven pull requests
- **THEN** the first five are filed

#### Scenario: Five mentions of one number
- **WHEN** one prompt says `PR #1` five times and then `PR #2`
- **THEN** the file holds `1 2`

#### Scenario: An unexpected payload
- **WHEN** a Bash event carries a `tool_input` that is `false`
- **THEN** the record of the session is written as working and no number is filed

### Requirement: The hook takes a number from a path of a pull request
The hook SHALL take a number of one to seven digits from `pull/<n>` or `pulls/<n>` when no letter, digit, `_` or `-` stands before `pull`, so a URL, a refspec such as `pull/640/head` and a path of `gh api` count and `mypulls/9` does not.

#### Scenario: Paths
- **WHEN** the texts are `git fetch origin pull/640/head`, `gh api repos/:owner/:repo/pulls/644` and `https://github.com/x/y/pull/7/files`
- **THEN** 640, 644 and 7 are filed

#### Scenario: Not a path of a pull request
- **WHEN** the texts are `mypulls/9` and `/pulls/12345678`
- **THEN** nothing is filed

### Requirement: The hook takes a number from a gh pr command
The hook SHALL take a number from `gh pr <verb> <n>` when the number stands right after the verb and ends the word, a quote, a backtick or a shell separator ending it too, so `bash -c 'gh pr view 641'` counts and `gh pr merge --squash 643` and `gh pr create --fill 2>&1` do not.

#### Scenario: Commands
- **WHEN** the commands are `bash -c 'gh pr view 641'`, `gh pr checks 642 --watch` and ``echo `gh pr diff 645` ``
- **THEN** 641, 642 and 645 are filed

#### Scenario: Commands that name no pull request
- **WHEN** the commands are `gh pr list --limit 30`, `git log -n 640`, `gh pr create 2>&1` and `gh pr merge --squash 643`
- **THEN** nothing is filed

### Requirement: The hook takes a number from the words PR and pull request
The hook SHALL take a number from the words `PR` or `pull request`, in any case, when the number has one to seven digits and a `#` stands before it (`PR #3`, `pr#99`, `Pull Request #88`), or has two to seven digits after a blank (`PR 640`, `pull request 77`). It SHALL NOT take one from a dash form, from a single digit after a blank, or from a word that only ends in `pr`.

#### Scenario: The words
- **WHEN** a prompt is `PR #3 and PR 640, pull request 77, Pull Request #88, pr#99`
- **THEN** 3, 640, 77, 88 and 99 are filed

#### Scenario: Words that name no pull request
- **WHEN** the texts are `PR 1, PR 2` as the labels of a plan, `pull request 3 days ago`, `pr -2 file`, `PR-123`, `run expr 64 now`, `in april 2026 we shipped 12345678` and `PR #12345678`
- **THEN** nothing is filed

### Requirement: The search finds a session by a pull request number
A row of `tagents --list` whose session has pull request numbers, whether or not its pane is still there, SHALL carry them behind the row after the tags: a space when tags came before, then `pr#<n> PR#<n>` for each number, separated by single spaces, so that a query of `640`, `#640`, `pr#640` or `PR#640` keeps the row, and a query in mixed case such as `Pr#640` keeps none. The padding and the width of the list SHALL be those of a tagged row.

#### Scenario: The queries
- **WHEN** one of two sessions has 640 filed
- **THEN** each of `640`, `#640`, `pr#640` and `PR#640`, with the exact match, keeps the row of that session and not the other
- **AND** `pr640` and `PR 640` keep the row of that session too, because the dashboard's fzf is fuzzy

#### Scenario: A query that mixes the cases
- **WHEN** one session has 640 filed and the query is `Pr#640`
- **THEN** no row is kept, as for a tag

#### Scenario: Tags and numbers
- **WHEN** a session has the tags `api` and the numbers 640 and 641
- **THEN** its row ends with the padding and `api API pr#640 PR#640 pr#641 PR#641`

#### Scenario: A session whose pane is gone
- **WHEN** the record of a session names a pane that no longer exists and the session has 640 filed
- **THEN** its row carries the numbers as the row of a live session does, and `640` keeps it

#### Scenario: No tags and no numbers
- **WHEN** another session gets a number
- **THEN** the row of a session with neither is byte for byte what it was

### Requirement: The preview shows the pull request numbers
The preview of a session with pull request numbers SHALL carry the line `prs: ` and the numbers, each after a `#`, after the `tags:` line, and the preview of a session without them SHALL carry no such line.

#### Scenario: Two numbers
- **WHEN** the preview is asked for a session with the numbers 640 and 641
- **THEN** it shows `prs: #640 #641`

### Requirement: Only /clear drops the pull request numbers
The state hook SHALL remove `prs/<session id>` when it receives `SessionEnd` with the reason `clear` for that session id, and SHALL keep it for every other reason, because a resumed session keeps its id. The refresher SHALL redraw the list when `prs/` changes.

#### Scenario: A clear
- **WHEN** `SessionEnd` with the reason `clear` arrives for session `s1`
- **THEN** the file of `s1` is gone and the file of another session is kept

#### Scenario: Another ending
- **WHEN** `SessionEnd` arrives for `s1` with the reason `logout`
- **THEN** the file of `s1` is kept
