## Why

The sidebar is noisy and short of width. The state glyph (`✓ ● ⚠ ○ · ✗`) takes two columns on every row, and a glyph that appears and disappears as the state changes reads as flicker. The subagent money share (`⑂$x` after the location) is clutter unless it is asked for.

## What Changes

- A row no longer starts with a state glyph. The state is the colour of the row's tree connector (`├─`, `└─` and their `▸` variants): green working, bold yellow blocked, cyan idle, grey new, unknown and closed. Where a row has no connector, the age cell carries the colour (flat mode), or the title does (a compact list). The two columns the glyph took go to the name and the detail.
- A group header counts only the blocked agents, as `⚠N`, and only when there are any.
- The `⑂$x` share of subagent money is a column of its own, `sub`, in the `ctrl-w` picker. It is hidden by default and shown on request; the choice is kept in the state file as a `+sub` line. `TA_HIDE_COLS` still overrides everything. The `⑂N` count is unchanged.

## Impact

- Specs: MODIFIED requirements in `dashboard-list` (group header, state colours, subagent work, columns picker, hiding cost, compact list, headless rows) and in `usage-display` (subagent share). The state glyph requirement is renamed.
- Code: `lib/tagents/list.sh` (row body, header badge, field 20 of a sorted row, the connector), `lib/tagents/columns.sh`, the help text in `tagents`.
- Docs: `docs/guide/states.md`, `docs/guide/dashboard.md`.
- Tests: `tests/window-rows.sh` L15, L16, N4; `tests/ui.sh` section 1, section 2 and the picker.
