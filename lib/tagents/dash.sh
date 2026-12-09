# lib/tagents/dash.sh — the dashboard itself
#
# dash(): claim the pane (or stay a popup/plain list), decide once whether prompts can be popups and whether ctrl-v is a real window or fzf's own toggle, hand-write every --bind through kb (several carry suffixes a generated loop could not express), and loop fzf against --list until quit — plus dash_header, the one-line header it rebuilds every frame. The 'dashboard' banner at 4845-4847 and the 5192-5197 note ('a new key is two edits') head the file.
#
# Part of ./tagents; `tagents --help` is the model this implements.

# ---------------------------------------------------------------------------
# dashboard
# ---------------------------------------------------------------------------

# The key list, packed into as few lines as fit. fzf TRUNCATES a header, it does
# not wrap one, so in a sidebar 90 columns wide everything from rename onwards
# was simply not on screen — which is no place to keep the key that ends a
# session. Packed from the real width rather than split at a fixed point,
# because the items are not fixed either: enter is labelled differently
# depending on where the list is running, ctrl-q is absent in a popup, and
# TA_RENAME_KEY can be any length.
#
# Two columns go on fzf own left indent and two more on the ellipsis it draws
# when a line still does not fit, so a line has cols - 4 to play with.
keyhdr() {  # <cols> <item>... -> the header, one item per line at worst
  local cols=${1:-80}
  shift
  case $cols in ''|*[!0-9]*) cols=80 ;; esac
  [ "$cols" -lt 24 ] && cols=24
  printf '%s\n' "$@" | LC_ALL=C awk -v w="$((cols - 4))" '
    function uclen(s,   i, n, c) {
      n = 0
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (c >= "\200" && c <= "\277") continue   # UTF-8 continuation byte
        n++
      }
      return n
    }
    { it[++n] = $0 }
    END {
      # Greedy first-fit, which for a fixed width is also the fewest lines
      # possible — so no key is dropped and none is hidden, and a wide dashboard
      # collapses the lot back onto one line by itself. The cap is only there so
      # a pane too narrow to hold the keys spends four rows on them rather than
      # every row it has; past that fzf truncates, as it did for all of them
      # before.
      for (i = 1; i <= n; i++) {
        cand = (line == "") ? it[i] : line " · " it[i]
        if (line != "" && uclen(cand) > w && lines < 3) {
          out = out line "\n"; lines++; line = it[i]
        } else line = cand
      }
      printf "%s%s", out, line
    }'
}

# The one line the dashboard now spends on keys, and the reason keyhdr still
# packs it: at 34 columns even three items need two rows. Everything else moved
# into the ? window, so what is left is the key you cannot guess (enter, whose
# label depends on where the list is running), the key that shows the rest, and
# the way out.
dash_header() {  # <cols> <enter label> [quit item]
  local items=()
  # A list narrower than the rows can be read in (see compact in list()) has no room for a line of key hints: it would wrap into several rows of a strip a dozen columns wide, and ? shows the keys anyway.
  case ${1:-80} in ''|*[!0-9]*) ;; *) [ "$1" -lt 34 ] && return 0 ;; esac
  cfg_check   # before resolve_keys: one parse in this process, none per key
  resolve_keys
  [ -n "$K_OPEN" ] && items[${#items[@]}]="$K_OPEN ${2:-open in dashboard}"
  [ -n "$K_KEYS" ] && items[${#items[@]}]="$K_KEYS keys"
  [ -n "${3:-}" ] && items[${#items[@]}]=$3
  # The one item that is not a key: a config with something wrong in it, on
  # screen for as long as it is wrong. The key notes were a message that fades,
  # and "so I know if something is not right" needs the opposite of fading.
  # Last, so a narrow pane spends its extra line on this rather than on a key;
  # absent, not empty, when there is nothing to say.
  [ -n "$CFG_SUMMARY" ] && items[${#items[@]}]=$CFG_SUMMARY
  keyhdr "${1:-80}" ${items[@]+"${items[@]}"}
}

# A NEW KEY IS TWO EDITS, AND THE SECOND IS NOT OPTIONAL: the --bind below, and
# a row in keys_table(). The bindings are written out by hand because several of
# them carry suffixes the table could only encode verbatim (+reload-sync, the
# popup mode +abort, the execute/execute-silent choice), but the ? window is
# generated from the table alone — so a key bound and not listed is a key nobody
# can find, and a key listed and not bound is a lie. tests/ui.sh fails on either.
dash() {
  local mode=${TA_MODE:-dash} out key rows
  local rc started fails=0 esc_act=ignore quit fl ft
  local header reload
  local enter_lbl='open in dashboard' preview_win='' sidebar=0 after='' vact
  # The --preview pair, present only where ctrl-v still toggles one. An empty
  # array cannot be expanded under `set -u` in bash 3.2 without the
  # ${x[@]+"${x[@]}"} guard below, and empty is the ordinary case now.
  local pv=() xp=()
  # A prompt that opens a popup returns at once, so fzf never has to give up the
  # screen for it — that is what keeps rename and send from flashing the list.
  # Without popups the prompt has to happen in this pane, which needs `execute`.
  # So does a list that IS a popup: a popup cannot open a second one, so its
  # prompts run inline too, on the tty the popup already has. Without this every
  # prompt in prefix+a mode ran behind execute-silent and was never seen.
  local ask='execute-silent'
  { has_popup && [ "$mode" != popup ]; } || ask='execute'
  if [ -z "$(tmux display -p '#S' 2>/dev/null)" ]; then
    echo "tagents: not inside tmux" >&2
    return 1
  fi
  # A LIST STARTED OUTSIDE THE DASHBOARD DOES WHAT --ensure-dash DOES for the client that shows its pane, and ends: the shell it was typed in gets its prompt back. The dashboard's own list, in a pane of the session `tagents`, runs as any list.
  if [ "$mode" != popup ] && [ -n "${TMUX_PANE:-}" ] && ! pane_in_cockpit "$TMUX_PANE"; then
    cockpit_ensure "$(cockpit_client_of_pane "$TMUX_PANE")"
    return $?
  fi
  # In a popup Esc is the natural "close this overlay". In the dedicated
  # dashboard session it must not close anything: the window is the session's
  # reason to exist, and losing it leaves you staring at whatever else is there.
  # A popup also closes once it has done what you asked; the dashboard stays.
  # Resolved before the header is built and before a single bind is made,
  # because every one of them now reads the answer out of these variables.
  # cfg_check first: it loads the config in THIS process, so the cfg_get calls
  # behind resolve_keys — each a subshell — inherit the parse rather than each
  # repeating it, and repeating the parser's complaints with it.
  cfg_check
  resolve_keys
  key_warn
  cfg_warn
  quit=''
  [ -n "$K_QUIT" ] && quit="$K_QUIT quit"
  if [ "$mode" = popup ]; then esc_act=abort; quit=''; after='+abort'; fi

  # The seat model of the previous version, sent home once (migrate.sh), before the first claim.
  migrate_seats

  # THE DASHBOARD'S LIST CLAIMS ITS PANE (claim_dash), so callers that are not a
  # list (a popup, a tmux hook, the status bar) find it by a live claim, never by
  # a marker that may have drifted onto a chat.
  #
  # A popup is the one list with no pane of its own (TMUX_PANE is empty inside
  # display-popup), so it keeps the text preview and hands the chat to the
  # cockpit's viewport instead.
  if [ "$mode" != popup ] && [ -n "${TMUX_PANE:-}" ] && claim_dash; then
    trap release_dash EXIT INT TERM
    enter_lbl='open here'
    sidebar=1
  elif [ "$mode" = popup ]; then
    # A popup claims nothing, so release_dash has nothing to say for it, but its
    # refresher still has to hear that the list has gone: see refresher.
    trap signal_ev EXIT INT TERM
  fi

  # CTRL-V IS A MODAL WHEREVER ONE CAN BE HAD, and fzf own preview is then not
  # built at all: a --preview that is only ever hidden is a preview process
  # waiting to be spawned by a key nobody binds to it any more.
  #
  # The two cases that keep the old behaviour are the two where the modal cannot
  # exist, and they are the same condition $ask was derived from a few lines up:
  # a popup cannot open a second popup, and a tmux without display-popup cannot
  # open the first. There ctrl-v stays fzf toggle-preview — and the preview it
  # toggles has to exist, so the pair goes back in.
  vact="$ask($SELF --act preview {1} {3})"
  if [ "$ask" != execute-silent ]; then
    vact=toggle-preview
    # Worked out HERE, where the pair is built, and nowhere else: on the modal
    # path there is no --preview at all and a preview_window computed for it
    # would be a line describing a flag nobody passes. Beside the list in a
    # popup, which has the room and cannot open a modal; hidden until ctrl-v in a
    # sidebar that has none — 55% of a 45% column reads neither half.
    if [ "$sidebar" = 1 ]; then preview_win=hidden
    else preview_win='right,55%,border-left,wrap'; fi
    pv=(--preview="$SELF --preview {1} {3}" --preview-window="$preview_win")
  fi
  # THE BINDINGS, ASSEMBLED RATHER THAN WRITTEN OUT ON THE fzf LINE — because a
  # key can now be configured away, and an unbound verb has to leave no argument
  # behind at all. The action strings are still one per verb and still by hand:
  # several carry suffixes (+reload-sync, the popup +abort, the execute against
  # execute-silent choice) that a loop over keys_table could only encode
  # verbatim. Aliases nobody needs a row in the table for follow the verb they
  # alias: double-click is enter, f2 is the rename key.
  # Every load of the dashboard's list keeps its rows (list_reload): the first one below asks the same way.
  reload=$(list_reload)
  BINDS=()
  kb "$K_OPEN"    "execute-silent($SELF --act open {1} {3} {4} {5} {2})$after"
  kb double-click "execute-silent($SELF --act open {1} {3} {4} {5} {2})$after"
  kb "$K_GOTO"    "execute-silent($SELF --act goto {1} {3} {4} {5} {2})$after"
  kb "$K_SEND"    "$ask($SELF --act send {1})$after"
  kb "$K_BESIDE"  "execute-silent($SELF --act beside {1} {3} {4} {5})$after"
  kb "$K_RENAME"  "$ask($SELF --act rename {1} {3} {4})"
  kb f2           "$ask($SELF --act rename {1} {3} {4})"
  kb "$K_DIR"     "$ask($SELF --act dir {1} {3} {4} {5})"
  kb "$K_PROJECT" "$ask($SELF --act project {1} {3} {4} {5})$after"
  kb "$K_LEAD"    "$ask($SELF --act lead {1} {3} {4} {5})$after"
  # THE RIGHT-CLICK MENU is a tmux display-menu, and a popup list cannot show one (a menu issued from inside a popup is drawn and takes no key: spiked on tmux 3.8), so there the click opens the ? window, which lists the same keys.
  if [ "$mode" = popup ]; then kb right-click "$ask($SELF --act keys {1} {3} {4} {5})$after"
  else kb right-click "execute-silent($SELF --menu {1} {3} {4} {5} {2})"; fi
  kb "$K_UNDOCK"  "execute-silent($SELF --act undock {1})+$reload"
  kb "$K_KILL"    "$ask($SELF --act kill {1} {3} {4})"
  kb "$K_NEW"     "$ask($SELF --act new {1} {3} {4} {5})$after"
  kb "$K_PICK"    "$ask($SELF --act pick {1} {3} {4} {5})$after"
  kb "$K_SHELL"   "execute-silent($SELF --act shell {1} {3} {4} {5})$after"
  kb "$K_COLUMNS" "$ask($SELF --act columns)"
  kb "$K_USAGE"   "$ask($SELF --act usage)"
  kb "$K_CLOSED"  "$ask($SELF --act closed {1})$after"
  kb "$K_KEYS"    "$ask($SELF --act keys {1} {3} {4} {5})$after"
  kb esc          "$esc_act"
  kb "$K_PREVIEW" "$vact"
  kb "$K_TREE"    "execute-silent($SELF --toggle-group)+$reload"
  kb "$K_ORDER"   "execute-silent($SELF --toggle-order)+$reload"
  kb "$K_COLLAPSE" "execute-silent($SELF --toggle-collapse)+$reload"
  kb "$K_REFRESH" "$reload"
  # THE RESIZE BIND SPAWNS A PLAIN sh, NOT THIS PROGRAM. A resize event comes for every pixel of a drag, and `tagents --header` is a bash that loads the libraries and parses the config. The header is written once, for a wide list, and the script picks it or nothing by FZF_COLUMNS (below 34 the rows are compact and there is no room for it). The same script keeps a collapsed list collapsed: tmux spreads a window resize over both panes, so when the marker is there and the pane is not collapsed_width wide it is put back, which is a no-op when it already is, and so cannot loop.
  # THE FILES HAVE FIXED NAMES, per mode and per whether the list claimed a pane (those two decide the header text, the enter label and the quit item), so a killed pane, a server stop or a reboot leaves at most a handful of small files and no start adds one. Two lists of one kind write the same content; each file is renamed into place, so a reader never sees half of one. keyhdr wraps at cols - 4, so one header is written for each band of widths, and the script shows the widest band the list has room for: the line it picks is never wider than the list.
  rzb="$STATE_DIR/.resize.$mode$sidebar"; rzs="$rzb.sh"
  for rzw in 34 40 50 60 80; do
    dash_header "$rzw" "$enter_lbl" "$quit" >"$rzb.$rzw.$$" 2>/dev/null && mv -f "$rzb.$rzw.$$" "$rzb.$rzw"
  done
  cat >"$rzs.$$" <<EOS
if [ -e '$STATE_DIR/.collapsed' ]; then
  set -- \$(tmux display -p -t "\$TMUX_PANE" '#{@tagents_cockpit} #{pane_width}' 2>/dev/null)
  [ "\${1:-}" = 1 ] && [ "\${2:-}" != $(dash_collapsed_width) ] && tmux resize-pane -t "\$TMUX_PANE" -x $(dash_collapsed_width) 2>/dev/null
fi
for b in 80 60 50 40 34; do
  [ "\${FZF_COLUMNS:-0}" -ge \$b ] && { cat '$rzb'.\$b; break; }
done
exit 0
EOS
  mv -f "$rzs.$$" "$rzs"
  kb resize       "transform-header(sh '$rzs')+$reload"
  # THE REFRESHER WATCHES FZF, NOT THE BASH AROUND IT. This function's own pid ($$)
  # is the shell that starts fzf again after an abort, and it lives on while fzf
  # comes and goes, so a refresher that watched it outlived every fzf it was
  # started for. The shell fzf starts for an execute-silent is fzf's own child, so
  # its parent is fzf (checked with ps -o comm= -p, on a scratch server), and the
  # parent is what the refresher gets, expanded in that shell and not here. A
  # popup's list comes through this same bind.
  kb start        "execute-silent(TA_PORT=\$FZF_PORT TA_LIST_PID=\$PPID nohup $SELF --refresher >/dev/null 2>&1 &)"
  # --expect is the one route quit has, and it is a flag rather than a bind, so
  # it needs the same "not there at all" shape the array gives everything else.
  xp=()
  [ -n "$K_QUIT" ] && xp=(--expect="$K_QUIT")

  # First frame only: fzf hands every later reload an authoritative FZF_COLUMNS,
  # but the initial list is built before fzf exists. `tput cols` is unreliable
  # here (this runs inside a command substitution, so stdout is a pipe), and in
  # a popup there is no pane to measure — the controlling terminal knows.
  [ -n "${TA_COLS:-}" ] || TA_COLS=$(tty_cols) || TA_COLS=''

  # Terminal flow control has to go. With ixon on, ctrl-s is XOFF: it blocks
  # every write to this tty, so the dashboard goes blank and stays blank, and
  # ctrl-q is XON, which means the documented quit key never reaches fzf.
  stty -ixon 2>/dev/null || true

  while :; do
    rows=$(list_kept)
    [ -z "$rows" ] && rows="-${TAB}$(printf '\033[90m')no claude sessions running$(printf '\033[0m')${TAB}none"
    started=$SECONDS
    # THE FOOTER IS THE ONLY FIXED LINE LEFT. --header is spent on key hints and
    # is computed once per launch; this one is rebuilt every frame here and, for
    # the frames fzf redraws itself, by the refresher through change-footer. An
    # empty array when no account is watched: an unset --footer is no line at
    # all, while --footer="" is a blank row taken off the list.
    unset ft
    fl=$(usage_line footer) && [ -n "$fl" ] && ft=(--footer="$fl")
    header=$(dash_header "${TA_COLS:-80}" "$enter_lbl" "$quit")
    # An unset --header is no line at all, while --header="" is a blank row taken off the list.
    unset hd
    [ -n "$header" ] && hd=(--header="$header")
    out=$(printf '%s\n' "$rows" | fzf \
      --ansi --no-sort --no-hscroll --delimiter="$TAB" --with-nth=2 \
      --listen --height=100% --layout=reverse --info=inline \
      --prompt='agents> ' \
      ${hd[@]+"${hd[@]}"} \
      ${pv[@]+"${pv[@]}"} \
      ${ft[@]+"${ft[@]}"} \
      ${BINDS[@]+"${BINDS[@]}"} \
      ${xp[@]+"${xp[@]}"})
    rc=$?

    if [ $rc -ne 0 ]; then
      [ "$mode" = popup ] && break
      # Never let an abort take the dashboard down — just come back up. Bail out
      # only if fzf is dying instantly, which would otherwise spin forever.
      if [ $(( SECONDS - started )) -lt 1 ]; then
        fails=$((fails + 1))
        [ $fails -ge 5 ] && { echo "tagents: fzf keeps failing, giving up" >&2; break; }
      else
        fails=0
      fi
      continue
    fi
    fails=0

    # Keys do their work inside fzf now, so reaching here means a deliberate
    # quit — or, in a popup, the abort that follows a completed action.
    key=$(printf '%s\n' "$out" | sed -n 1p)
    # A deliberate quit takes the dashboard down; the list's pane being killed does not (the viewport's loop starts another).
    if [ "$key" = ctrl-q ]; then
      pane_in_cockpit "${TMUX_PANE:-}" && cockpit_quit
      break
    fi
    [ "$mode" = popup ] && break
  done
}
