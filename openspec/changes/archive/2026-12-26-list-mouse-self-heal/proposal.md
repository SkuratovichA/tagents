## Why

The dashboard's list stops taking clicks: fzf before 0.76.0 disables mouse reporting when an `execute-silent` or a `transform` command runs for longer than one second, and its renderer does not enable it again afterwards. tmux then drops every click on the pane.

## What Changes

The refresher reads the list pane's mouse flag with its snapshot and writes fzf's enable sequence to the pane's terminal when the flag is off.

## Impact

`lib/tagents/refresh.sh`, `tests/refresh.sh`, the `refresher` spec.
