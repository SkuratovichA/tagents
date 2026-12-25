# lib/tagents/menu.sh — the right-click menu of the list
#
# tmux's own display-menu, drawn at the clicked row, holding the verbs that make sense for the kind of row. Every item runs the verb through act(), the same function the key runs, so nothing here knows what a verb does; each item is labelled with its key from the K_* variables, so using the menu teaches the keys.
#
# Part of ./tagents; the menu is what a right click on a row of the list opens.

# What the row is, for the verbs it can take. The order is act()'s own: a pane without a window, a project without a session, a header of a session, a window without a chat, a closed chat, a live one.
menu_kind() {  # <pane> <state> <line> <session id>
  case ${1:-} in
    %s-*) printf headless; return ;;
    p:*) printf project; return ;;
  esac
  # The header of a project stands for its main chat, and its key and session id are that chat's: it is the chat's menu, a closed one's when the chat is closed. Any other header is a group.
  case ${3:-} in
    *▾*)
      if [ "${1:-}" = "${1#@}" ] && tree_read "${4:-}" && [ "$TR_ROLE" = main ] && [ -n "$(project_of_session "$(row_session "${1:-}")")" ]; then
        [ "${2:-}" = dead ] && printf mainclosed || printf main
      else
        printf group
      fi
      return ;;
  esac
  case ${1:-} in @*) printf window; return ;; esac
  [ "${2:-}" = dead ] && printf closed || printf live
}

# The items of a kind, separated by |: a verb is `verb` or `verb=label` when the row's kind words it otherwise, and `-` is a separator. The own verbs of the row come first, then the verbs that make something, and what ends a chat comes last.
menu_items() {  # <kind> <1 when the row is in a project> <1 when the row is the header of a plain session>
  local lead='' adopt=''
  [ "${2:-0}" = 1 ] && lead='|lead'
  [ "${3:-0}" = 1 ] && adopt='|adopt=make project'
  case ${1:-} in
    headless) echo "preview|-|kill=forget" ;;
    project) echo "open=start the main chat|-|project|-|kill=forget project" ;;
    window) echo "open|goto|-|kill=close window" ;;
    group) echo "open|goto|-|new|pick$lead|shell|dir|project$adopt" ;;
    main) echo "open|beside|goto|send|rename|undock|preview|-|new|pick|lead|shell|dir|project|-|kill" ;;
    mainclosed) echo "open=resume|beside=resume beside|-|lead|-|kill=forget" ;;
    closed) echo "open=resume|beside=resume beside|-|kill=forget" ;;
    *) echo "open|beside|goto|send|rename|undock|preview|-|new|pick$lead|shell|dir|project|-|kill" ;;
  esac
}

# A verb's wording in the menu, and the K_ variable its key is read from.
menu_label() {  # <verb> -> the label
  case $1 in
    open) echo open ;;
    beside) echo "join beside" ;;
    goto) echo "go to" ;;
    send) echo "send a line" ;;
    rename) echo rename ;;
    undock) echo undock ;;
    preview) echo preview ;;
    new) echo "new agent" ;;
    pick) echo "new agent on account" ;;
    lead) echo "new lead" ;;
    shell) echo shell ;;
    dir) echo "set directory" ;;
    project) echo "new project" ;;
    kill) echo kill ;;
    keys) echo "all keys" ;;
  esac
}

# An argument as one shell word, and a command as one tmux double-quoted argument: run-shell expands formats in its argument, so # is doubled.
menu_sq() { local s=${1//\'/\'\\\'\'}; printf "'%s'" "$s"; }
menu_dq() {
  local s=${1//\\/\\\\}
  s=${s//\"/\\\"}; s=${s//\$/\\\$}; s=${s//#/##}
  printf '"%s"' "$s"
}

# THE ARGUMENTS OF display-menu AFTER ITS POSITION, one per line: the name, the shortcut (none) and the command of each item, a separator being three empty lines. Printed rather than run so tests read them without a client. The row travels in every command as the fields the key bindings pass; a header is told by the triangle alone, which is all act() looks for in the line.
menu_argv() {  # <port> <list pane> <pane> <state> <sid> <dir> <line>
  local port=${1:-} lp=${2:-} pane=${3:-} state=${4:-} sid=${5:-} dir=${6:-} line=${7:-}
  local kind inproj=0 plain=0 spec tok verb label var key w=0 hdr='' toks
  kind=$(menu_kind "$pane" "$state" "$line" "$sid")
  case $kind in group|live)
    [ -n "$(project_of_session "$(row_session "$pane")")" ] && inproj=1 ;;
  esac
  # make project is for a row of a tmux session that is not a project: not for the group of closed chats, whose key is no pane of a session. menu_items offers it to the header of a group only.
  [ "$inproj" = 0 ] && [ -n "$(row_session "$pane")" ] && plain=1
  case $kind in group|main|mainclosed) hdr='▾' ;; esac
  resolve_keys
  spec="$(menu_items "$kind" "$inproj" "$plain")|-|keys"
  IFS='|' read -r -a toks <<EOF2
$spec
EOF2
  for tok in "${toks[@]}"; do
    [ "$tok" = - ] && continue
    verb=${tok%%=*}; label=${tok#*=}; [ "$label" = "$tok" ] && label=$(menu_label "$verb")
    [ ${#label} -gt "$w" ] && w=${#label}
  done
  for tok in "${toks[@]}"; do
    if [ "$tok" = - ]; then printf '\n\n\n'; continue; fi
    verb=${tok%%=*}; label=${tok#*=}
    [ "$label" = "$tok" ] && label=$(menu_label "$verb")
    case $verb in keys) var=K_KEYS ;; *) var=K_$(printf '%s' "$verb" | LC_ALL=C tr 'a-z' 'A-Z') ;; esac
    key=${!var:-}
    # The name is a format too: # is doubled.
    printf '%s\n\n' "$(printf '%-*s' "$((w + 2))" "$label")${key//#/##}"
    printf 'run-shell -b %s\n' "$(menu_dq "$(menu_sq "$SELF") --menu-act $(menu_sq "$port") $(menu_sq "$lp") $verb $(menu_sq "$pane") $(menu_sq "$state") $(menu_sq "$sid") $(menu_sq "$dir") $(menu_sq "$hdr")")"
  done
}

# WHERE THE MENU GOES. fzf gives a binding the clicked row (a right click moves the cursor onto it first, spiked on fzf 0.74.3) but no mouse position, and `display-menu -x M -y M` outside a tmux mouse binding takes no position from the click: spiked on tmux 3.8, it draws the menu where the click is not. tmux's global MouseDown3Pane binding is the owner's own, so it stays alone. So the row is worked out instead: the pane's first list line is the first line of the screen that starts with something other than a space (the prompt is line 0 and the header lines are indented), the cursor is $FZF_POS - 1 rows below it, clamped to the rows on screen (right while the list is not scrolled, off by the scroll when it is), and the column is the pane's left edge. display-menu's -y is the BOTTOM edge of the menu, so it is the row, one for the border and the height of the menu below it. Without a first line found the menu takes tmux's own place for it.
menu_show() {  # <pane> <state> <sid> <dir> <line> — run by the list's binding, so $TMUX_PANE is the list's and FZF_POS and FZF_PORT are fzf's
  local lp=${TMUX_PANE:-} a n=0 args=() pl pt so top h row pos=${FZF_POS:-1} pos_args=() client
  [ -n "$lp" ] || return 0
  while IFS= read -r a; do args[${#args[@]}]=$a; n=$((n + 1)); done <<EOF2
$(menu_argv "${FZF_PORT:-}" "$lp" "$@")
EOF2
  read -r pl pt so <<EOF2
$(tmux display -p -t "$lp" '#{pane_left} #{pane_top} #{?#{&&:#{!=:#{status},off},#{==:#{status-position},top}},1,0}' 2>/dev/null)
EOF2
  read -r top h <<EOF2
$(tmux capture-pane -p -t "$lp" 2>/dev/null | LC_ALL=C awk 'NR > 1 { if (length($0) > 0 && substr($0, 1, 1) != " ") { if (!top) top = NR - 1; h++ } else if (top) exit } END { print top + 0, h + 0 }')
EOF2
  case $pos in ''|*[!0-9]*|0) pos=1 ;; esac
  if [ "${top:-0}" -gt 0 ] && [ "${h:-0}" -gt 0 ] && [ -n "${pt:-}" ]; then
    row=$((pos - 1)); [ "$row" -ge "$h" ] && row=$((h - 1))
    pos_args=(-x "$((pl + 2))" -y "$((pt + so + top + row + 1 + n / 3 + 2))")
  fi
  client=$(cockpit_client_of_pane "$lp")
  # THE LIST STAYS SILENT UNDER THE MENU. tmux (3.8, 3.8a) draws over its own menu at whatever the pane below writes, fzf's loading spinner over unchanged rows too, so the refresher holds its posts until the deadline or until an item runs: see menu_held. Set before anything is drawn, and fzf is drawn over only after this has returned, so the menu is drawn from the background, once no load is in flight.
  tmux set -g @tagents_menu_until "$(( $(date +%s) + ${TA_MENU_HOLD:-15} ))" 2>/dev/null
  { menu_wait_list "${FZF_PORT:-}"; tmux display-menu -c "$client" ${pos_args[@]+"${pos_args[@]}"} "${args[@]}"; } </dev/null >/dev/null 2>&1 &
}

# A load posted before the click is drawn when it ends, which the hold does not stop: fzf is asked until it reads nothing, three seconds at the most. The first sleep lets the binding that runs menu_show return, so fzf has drawn what the click itself moved.
menu_wait_list() {  # <port>
  local k=0
  sleep 0.2
  [ -n "${1:-}" ] || return 0
  while [ "$k" -lt 30 ] && [[ $(curl -s --max-time 1 "http://127.0.0.1:$1?limit=0" 2>/dev/null) == *'"reading":true'* ]]; do
    sleep 0.1
    k=$((k + 1))
  done
}

# Is a menu open over the list: true until the deadline menu_show set, or until menu_act takes it away. tmux tells nobody that a menu was closed with Escape, so then it is the deadline that ends the hold.
menu_held() {  # <now, epoch seconds>
  local u
  u=$(tmux show -gqv @tagents_menu_until 2>/dev/null)
  case $u in ''|*[!0-9]*) return 1 ;; esac
  [ "$1" -lt "$u" ]
}

# What an item runs: the verb as its key would run it, with the port of the list's fzf for the verbs that post to it. The one binding that comes after its verb, undock's reload, is posted here.
menu_act() {  # <port> <list pane> <verb> <pane> <state> <sid> <dir> <line>
  local port=${1:-} verb=${3:-}
  TMUX_PANE=${2:-}; FZF_PORT=$port
  export TMUX_PANE FZF_PORT
  shift 3
  act "$verb" "$@"
  [ "$verb" = undock ] && post_fzf "$port" "$(list_reload)"
  # The hold ends after the verb, not before it: a verb that asks in a popup blocks here, and the popup is drawn over by the same writes.
  tmux set -gu @tagents_menu_until 2>/dev/null
  signal_ev
  return 0
}
