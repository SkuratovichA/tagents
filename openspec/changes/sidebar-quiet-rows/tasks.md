## 1. Rows

- [x] 1.1 A row has no state glyph; its connector carries the state colour (working green, blocked bold yellow, idle cyan), and a flat row's age cell and a compact row's title carry it where there is no connector. Proof: `tests/window-rows.sh` L16.
- [x] 1.2 The two columns of the glyph go to the name and the detail. Proof: `tests/ui.sh` section 1, the rows of the list with no config, one column wider in the name.

## 2. Header

- [x] 2.1 A group header shows only `⚠N`, and only when a chat is blocked. Proof: `tests/window-rows.sh` L15 and N4.

## 3. The subagent share

- [x] 3.1 `sub` is a column of the picker, hidden by default; the share is drawn only when it is shown and `cost` is not hidden. Proof: `tests/ui.sh` section 2.
- [x] 3.2 Showing it is kept as `+sub` in the state file and survives a restart; hiding it again removes the line. Proof: `tests/ui.sh`, the toggle of `sub` after the picker checks.

## 4. Docs

- [x] 4.1 The guide pages and the help text describe the colours, the badge and the column. Proof: `pnpm -s spec:check` exits 0.
