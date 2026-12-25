## 1. The hold

- [x] 1.1 `menu_show` sets `@tagents_menu_until` and draws the menu once fzf reads nothing
- [x] 1.2 `menu_act` removes the option and rings the refresher
- [x] 1.3 The refresher posts neither the reload nor the footer while the deadline is ahead
- [x] 1.4 `tests/refresh.sh` covers a held reload and a passed deadline
