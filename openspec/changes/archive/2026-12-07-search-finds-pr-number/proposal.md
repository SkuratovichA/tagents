## Why

The owner typed `640` into the dashboard's search to find the session working on pull request #640 and the session was not kept. The search sees only the second field of a row, which is the drawn row plus the session's tags hidden past the right edge, and nothing reads the transcript; the number was in neither the label nor the tags. A session cannot be relied on to tag itself with the number of its pull request, and the owner finds a parked session by that number.

## What Changes

- The agent-state hook records the pull request numbers a session mentions, in `prs/<session id>`: one line, at most 20 numbers in the order first seen. It reads the prompt, the command of a Bash call, the last message of a turn, and the response of a `gh pr create`, with three patterns (a `pull/N` or `pulls/N` path, a `gh pr <verb> N` command, the words `PR` or `pull request` and a number), and files at most five numbers per event. It adds one field to the `jq` call it already makes and no process.
- `SessionEnd` with the reason `clear` removes the file of that session; every other ending keeps it, as for the tags.
- `tagents --list` hides `pr#<n> PR#<n>` for each number behind the row, after the tags, so the search finds the session by `640`, `#640`, `pr#640`, `PR#640`, `pr640` or `PR 640`. A row of a session with neither tags nor numbers is what it was, and the width of the list does not change.
- The preview shows `prs: #640 #641` for a session with numbers.
- The refresher redraws the list when `prs/` changes.

## Impact

- Specs: `session-tags` (the search requirement is modified; capture, search by number, preview line and the drop on /clear are added).
- Code: `hooks/tmux-agent-state.sh`, `lib/tagents/state.sh`, `list.sh`, `tags.sh`, `preview.sh`, `refresh.sh`.
- Tests: `tests/tags.sh`.
- Docs: `CHANGELOG.md`, `docs/guide/dashboard.md`, `lib/tagents/README.md`.
