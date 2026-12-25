## Why

tmux 3.8 and 3.8a draw over an open `display-menu` at whatever the pane under it writes. The list is repainted by the refresher every few seconds, so the right-click menu lost its top border (3.8a) or its whole body (3.8).

## What Changes

- While the right-click menu is open, the refresher posts nothing to the list: what comes due is owed.
- The menu is drawn once the list has no load in flight.
- The hold ends when an item of the menu has run, or after 15 seconds (`TA_MENU_HOLD`), since tmux tells nobody that a menu was closed with Escape.

## Capabilities

### Modified Capabilities

- `refresher`: a new requirement, the hold under an open menu.
