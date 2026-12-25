## ADDED Requirements

### Requirement: Nothing is posted under an open menu

While the right-click menu of the list is open the refresher SHALL post neither a reload nor a footer. Opening the menu SHALL set the global tmux option `@tagents_menu_until` to the epoch second `TA_MENU_HOLD` seconds ahead (15 by default), and running one of its items SHALL remove it. What came due meanwhile SHALL be posted once the hold ends.

#### Scenario: The menu is opened while the list is loading

- **WHEN** the list's fzf has a load in flight at the click
- **THEN** the menu is drawn once that load has ended, or after about three seconds of asking

#### Scenario: A key or a window switch of the user's

- **WHEN** a key or a window switch posts to the list while the deadline is ahead
- **THEN** the post is not held

#### Scenario: A change while the menu is open

- **WHEN** an agent's state changes while the menu is open
- **THEN** the list is not repainted and the menu stays whole
- **AND** the list is reloaded within about a second of an item of the menu having run

#### Scenario: The menu is closed with Escape

- **WHEN** the menu is closed without picking an item
- **THEN** the owed reload is posted once the deadline has passed
