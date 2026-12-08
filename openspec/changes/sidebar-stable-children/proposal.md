## Why

In window order, the default, a prompt is not supposed to move a row. The children of a row did not follow it: the leads under a project's main chat, and the workers under a lead, were ordered among their siblings by the time of the last prompt, so the lead the user had just written to jumped to the top of its family on the next refresh. The list is meant to hold still unless the user asks for the order of the last message with `ctrl-o`.

## What Changes

- In window order, a child row is placed among its siblings by its window number and pane index, as every other open row is. A closed child still goes after the open ones.
- The order of the last message (`ctrl-o`) is unchanged: there siblings stay newest first.

## Impact

- Specs: MODIFIED requirement in `dashboard-list`.
- Code: `lib/tagents/list.sh`, the sort path of a child row (field 19).
- Tests: `tests/window-rows.sh` N10.
