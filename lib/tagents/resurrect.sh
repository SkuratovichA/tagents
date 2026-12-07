# lib/tagents/resurrect.sh — what comes back after a reboot
#
# The snapshot a restore works from: resurrect_rows (one A row per live chat, a D row when the cockpit is up — a chat filed where its pane is, a joined one under its home session — read pane by pane through resurrect_pane), resurrect_save (a full replacement, never twice the same, held off while a restore is pending or running (pending only when the restore hook is wired), the newest RESURRECT_KEEP kept plus the one a restore would read), resurrect_files/resurrect_latest/resurrect_pick (every snapshot, the newest, and the newest one written before this tmux server started — the one a restore wants), resurrect_start/resurrect_young/resurrect_done/resurrect_hooked (when this server started, whether that was a moment ago, whether the hook has restored it, and whether a restore hook is wired at all), resurrect_rows_cmd (the raw rows, for the tests and for a curious person), and the two triggers: resurrect_soon after a launch, a kill or a restore, resurrect_due for the status bar. Then the restore that reads it: resurrect_place (the pane a chat goes back into — its own idle shell, else a new window, else a new session), resurrect_dashboard and resurrect_sweep (the list back in the cockpit, and the idle shells tmux-resurrect left where it was closed), resurrect_restore (every row not already running, resumed on the login it ran on with its model and effort, and a report per row; from the hook once per server and only on a young one), with resurrect_auto_on and resurrect_has_transcript deciding whether to run at all and which rows are worth it, and resurrect_notes last (the orphaned editors closed, the editor of every restored chat that had one beside it opened again). The section banner heads the file.
#
# Part of ./tagents; `tagents --help` is the model this implements.

# ---------------------------------------------------------------------------
# resurrect: every chat back where it was after the tmux server is gone
#
# tmux-resurrect already brings back the sessions, the windows, the splits, the
# cwds and the window names — and a Claude as an idle shell in the right place,
# because it cannot know what to start there. What it lacks is the one fact that
# makes a chat a chat: which conversation, on which login, with which model.
# The state records know that, but only while the chat runs — SessionEnd deletes
# them — and they are keyed by pane id, which starts again from %0 after a
# reboot. So a snapshot is taken here, KEYED BY SESSION ID and saying WHERE each
# chat lived, and it is a full replacement every time: one list-panes joined with
# the records, cheap enough to run every few minutes and after every launch or
# kill, so there is never a merge to get wrong.
#
# WHICH SNAPSHOT A RESTORE USES is the newest written BEFORE this tmux server started (#{start_time}, the same signal continuum judges by). The captures that run after the boot are newer and can never shadow the set that was running before it, and nothing has to be marked as used. A file is named after the second it was written; one that says exactly what the newest already says is not written at all (tmux-resurrect's own rule), and only the newest RESURRECT_KEEP stay, plus the one a restore on this server would read.
#
# A CAPTURE BEFORE THE RESTORE IS NOT HARMLESS all the same. A new server holds none of its chats yet, so its first capture says "no chats" and becomes the newest, and a second server start a minute later (a kill-server, a crash) would restore from exactly that one. So while the hook may restore (resurrect.auto is on AND tmux-resurrect's @resurrect-hook-post-restore-all runs tagents: with no such hook nothing ever restores a server, and its first minutes would never be captured), a young server is not captured until the hook has run on it, and a by-hand run says so on stderr, nothing is captured while a restore is placing chats, and the restore retakes the snapshot itself once the chats it resumed have written their records.
#
# THE RESTORE PUTS `claude --resume` BACK AT THE SAME COORDINATES, and never rebuilds what tmux-resurrect already did: the idle shell it left where a chat was is replaced (respawn-pane, so nothing is typed into a shell that may still be reading its rc files), and only a missing or busy pane, or a chat that was joined into another window, gets a new window or a new session. The account is the one the chat ran on, never the rules, and never a dialog — a hook has no client to ask. Anything already running, by session id, is left alone. The hook restores once per server, and only in the server's first RESURRECT_YOUNG seconds: tmux-resurrect fires it on a prefix C-r hours later too, where it would bring back every chat ended since the boot.
#
# THE NOTES EDITORS come back as nvim with nothing linking them to a chat, still holding their files open: in the chat's own window, and in ta-notes when a save of an older version brought them back. They are closed, and tnotes is asked for a fresh editor beside each restored chat whose editor was beside it — last, because tnotes only recognises a chat that is already running.
# ---------------------------------------------------------------------------
RESURRECT_DIR="$STATE_DIR/resurrect"
RESURRECT_LOG="$STATE_DIR/resurrect.log"
RESURRECT_KEEP=${TA_RESURRECT_KEEP:-50}
RESURRECT_STAMP="$STATE_DIR/.resurrect.ts"
RESURRECT_LOCK="$STATE_DIR/.resurrect.lock"
RESURRECT_LOCK_STALE=120   # a restore holding the lock longer than this died holding it
RESURRECT_DONE="$STATE_DIR/.resurrect.done"   # the #{start_time} of the server the hook last restored
# The TA_* overrides exist for the tests, like TA_RESURRECT_EVERY and TA_RESURRECT_KEEP.
RESURRECT_YOUNG=${TA_RESURRECT_YOUNG:-300}    # seconds a server counts as just booted
RESURRECT_SOON_DEFAULT=5
RESURRECT_SOON=${TA_RESURRECT_SOON:-$RESURRECT_SOON_DEFAULT}   # the capture after a launch or a kill
RESURRECT_RETAKE=${TA_RESURRECT_RETAKE:-15}   # the capture after a restore

# One pane of the list-panes map resurrect_rows builds, US-joined: session, window index, the pane's place, command, joined (the home session of a chat joined by ctrl-s), notes (1 when the chat's editor is a pane of its own window), tagents' own name for the window, directory, window name. The window name is last and may hold the separator. THE PANE'S PLACE counts the panes of its window that are not a list and come before it (0 for the first): a user may have a list in any window, and a tmux pane index that counts it names a different pane once it has gone; a list is the pane titled tagents-sidebar or <list pane>.
resurrect_pane() {  # <map> <pane id> [list pane]
  printf '%s\n' "$1" | LC_ALL=C awk -F'\\|@\\|' -v OFS="$US" -v p="$2" -v sb="${3:-}" '
    { win[$1] = $2 SUBSEP $3; ses[$1] = $2; wix[$1] = $3; pix[$1] = $4 + 0; isb[$1] = ($1 == sb || $10 == 1)
      if (!d && $1 == p) { s = $2; wi = $3; pi = $4; c = $5; jn = $6; e = $7; tn = $8; dr = $9
                           w = $11; for (i = 12; i <= NF; i++) w = w "|@|" $i; d = 1 } }
    END { if (!d) exit
          n = 0
          for (q in ses) if (ses[q] == s && wix[q] == wi && pix[q] < pi + 0 && !isb[q]) n++
          print s, wi, n, c, jn, ((e != "" && win[e] == s SUBSEP wi) ? 1 : ""), tn, dr, w }'
}

# One A row per live chat and a D row when the cockpit is up. A chat is recorded where tmux says its pane is, by its place among the panes of its window that are not a list (the user's panes count; `p` in the column that once held the docked flag says so, and a snapshot without it holds a tmux pane index) — except a chat joined by ctrl-s, which is recorded under its home session with no window, no pane and no window names (the ones its pane reports are the host window's), so a restore gives it a window of its own there. The D row names the window the viewport shows (never the session tagents). The window's own name travels with @tagents_name only when the two still agree: that is how the naming sweep tells its name from one a person typed, and a restore must not hand a typed name back to the sweep. The A rows come sorted the way the restore walks them, so an unchanged set reads the same whatever order ps listed its chats in.
resurrect_rows() {
  local map p pid sid cwd tr cfgd hascfg model argv sbp vtty
  local sess widx pidx cur joined notes tname dir wname
  # |@| not tab (collect() in state.sh says why).
  map=$(tmux list-panes -a -F "#{pane_id}|@|#{session_name}|@|#{window_index}|@|#{pane_index}|@|#{pane_current_command}|@|#{@tagents_joined}|@|#{@ta_notes}|@|#{@tagents_name}|@|#{pane_current_path}|@|#{==:#{pane_title},tagents-sidebar}|@|#{window_name}" 2>/dev/null)
  sbp=$(dash_pane)
  if cockpit_up; then
    # The list lives in the session `tagents`, which is never filed: the D row names the window the viewport shows, and there is none when the viewport is not running or sits on the dashboard itself.
    vtty=$(tmux show -gqv @tagents_viewport_tty 2>/dev/null)
    [ -z "$vtty" ] || read -r widx sess <<<"$(client_raw '#{window_index} #{session_name}' "$vtty")"
    [ -n "${sess:-}" ] && [ "$sess" != tagents ] && printf 'D\t%s\t%s\n' "$sess" "$widx"
  fi
  # Every pane the ps walk vouches for (with the claude pid) first, then the ones only the command name vouches for (no pid, so no argv); awk keeps the first line per pane, so a pane known both ways keeps its pid.
  { live_pane_pids; live_panes | sed "s/\$/$TAB/"; } | LC_ALL=C awk -F"$TAB" '!s[$1]++' |
    while IFS="$TAB" read -r p pid; do
      IFS="$US" read -r sid cwd tr cfgd hascfg < <(rec_row "${p#%}")
      [ -n "$sid" ] || continue                     # no record yet: nothing to resume by
      IFS="$US" read -r sess widx pidx cur joined notes tname dir wname < <(resurrect_pane "$map" "$p" "$sbp")
      [ -n "$sess" ] || continue
      if [ -n "$joined" ]; then sess=$joined; widx=""; pidx=""; tname=""; wname=""; fi
      [ "$tname" = "$wname" ] || tname=""
      model=$(LC_ALL=C awk -F"$TAB" 'NR == 1 { print $2; exit }' "$STATE_DIR/model/$sid.tsv" 2>/dev/null)
      argv=""; [ -n "$pid" ] && argv=$(ps -o args= -p "$pid" 2>/dev/null | tr '\t\n' '  ')
      printf 'A\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$sid" "$cfgd" "$hascfg" "$sess" "$widx" "$pidx" \
        "$(printf '%s' "$wname" | tr '\t' ' ')" "$(printf '%s' "$tname" | tr '\t' ' ')" \
        "$dir" "${pidx:+p}" "${notes:+1}" "$model" "$argv"
    done | sort -t"$TAB" -k5,5 -k6,6n -k7,7n
}

# Every snapshot's file name, newest first. Its readers never cut it short with `head -1`: under pipefail an early close is a failure on exactly the runs that found something (sidebar.sh:138-141).
resurrect_files() { ls -1 "$RESURRECT_DIR" 2>/dev/null | grep -E '^[0-9]+\.tsv$' | sort -rn; }

resurrect_latest() {  # newest snapshot, or nothing (exit 1)
  resurrect_files | LC_ALL=C awk -v d="$RESURRECT_DIR" 'NR == 1 { print d "/" $0 }' | grep .
}

# This tmux server's #{start_time}, the signal continuum judges a boot by; non-zero when there is no server to ask.
resurrect_start() {
  local s; s=$(tmux display -p '#{start_time}' 2>/dev/null)
  case ${s:-x} in ''|*[!0-9]*) return 1 ;; esac
  printf '%s' "$s"
}
resurrect_young() { [ $(( $(date +%s) - $1 )) -lt "$RESURRECT_YOUNG" ]; }       # <start time>
resurrect_done()  { [ "$(cat "$RESURRECT_DONE" 2>/dev/null)" = "$1" ]; }        # <start time> — the hook has run on this server
# A restore is on its way only when tmux-resurrect's restore hook runs tagents (README: set -g @resurrect-hook-post-restore-all '~/.local/bin/tagents --resurrect --auto'). A server without tmux-resurrect or without that line is never restored, so its first minutes hold nothing to protect and must be captured. The -- check stops at the end of a word, so --resurrect-save in that option does not count.
resurrect_hooked() {
  local h; h=$(tmux show -gqv @resurrect-hook-post-restore-all 2>/dev/null)
  case $h in *--resurrect|*--resurrect[!-abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789]*) return 0 ;; esac
  return 1
}

# Strictly before: a capture in the server's own first second already saw the
# new server — nothing live yet — and must not stand in for the set it replaced.
resurrect_pick() {  # [start time] — the newest snapshot written BEFORE this tmux server started
  local start=${1:-}
  [ -n "$start" ] || start=$(resurrect_start) || return 1
  resurrect_files |
    LC_ALL=C awk -F. -v s="$start" -v d="$RESURRECT_DIR" '!hit && $1 + 0 < s + 0 { print d "/" $0; hit = 1 }' | grep .
}

# Written aside and moved into place, so a restore never reads half a capture;
# a capture that failed leaves the newest good one where it was.
resurrect_save() {  # [ignored args: post-save-layout passes the state-file path]
  local st tmpf last now keep f
  # No server, nothing to capture — and a capture a launch left sleeping must not bring back a state dir that is gone.
  st=$(resurrect_start) || return 1
  # A restore is placing chats, and half of them is not a set to keep. A lock left by a restore that died holds nothing off.
  [ -d "$RESURRECT_LOCK" ] && [ "$(lock_age "$RESURRECT_LOCK")" -le "$RESURRECT_LOCK_STALE" ] && return 0
  # A server the hook is about to restore holds none of its chats yet: captured now, it is the empty set a second start would restore from. Only a hook that runs tagents restores anything, so without one there is nothing to protect. Said on stderr only when a person is reading it: this also runs from the status bar, from resurrect_soon and from tmux-resurrect's post-save-layout hook, where a line would land in the status line.
  if resurrect_auto_on && resurrect_hooked && ! resurrect_done "$st" && resurrect_young "$st"; then
    [ -t 2 ] && echo "tagents: not saved: this tmux server started $(( $(date +%s) - st ))s ago and tmux-resurrect's restore hook has not restored it yet" >&2
    return 0
  fi
  mkdir -p "$RESURRECT_DIR" 2>/dev/null || return 1
  tmpf=$(mktemp "$RESURRECT_DIR/.tmp.XXXXXX" 2>/dev/null) || return 1
  resurrect_rows >"$tmpf" 2>/dev/null || { rm -f "$tmpf"; return 1; }
  if last=$(resurrect_latest) && cmp -s "$tmpf" "$last"; then rm -f "$tmpf"; return 0; fi
  now=$(date +%s)
  mv -f "$tmpf" "$RESURRECT_DIR/$now.tsv" 2>/dev/null || { rm -f "$tmpf"; return 1; }
  # The one a restore on this server would read stays however old it is: a busy first hour must not push the pre-boot set out before anyone restored from it.
  keep=$(resurrect_pick "$st") || keep=""
  resurrect_files | LC_ALL=C awk -v k="$RESURRECT_KEEP" 'NR > k' |
    while IFS= read -r f; do [ "$RESURRECT_DIR/$f" = "$keep" ] || rm -f "$RESURRECT_DIR/$f"; done
  return 0
}

# The rows as a restore would read them — the pre-start pick by default, the
# newest with `latest`, or any file by name. Machine-readable on purpose: rows on
# stdout, the reason there are none on stderr, so an empty answer stays empty.
resurrect_rows_cmd() {  # [file|latest]
  local f
  case ${1:-} in
    '')     f=$(resurrect_pick) || { echo "tagents: no snapshot from before this tmux server started" >&2; return 1; } ;;
    latest) f=$(resurrect_latest) || { echo "tagents: no snapshot yet" >&2; return 1; } ;;
    *)      f=$1 ;;
  esac
  [ -r "$f" ] || { echo "tagents: no snapshot at $f" >&2; return 1; }
  cat "$f"
}

# A capture in a moment: after a launch the record needs SessionStart first, after a restore every resumed chat does. It must outlive what started it — a launch or a kill from the list runs in a popup, and the popup closing hangs up everything it started, and a call of an MCP tool ends by killing the whole process group it started — so the wait is a job of the tmux server (`run-shell -b`, as the hooks do), which no hang-up and no group kill of the caller reaches. macOS has no setsid(1) to leave the group any other way. The job runs in the server's environment and not in the caller's, so the delay is read here, where TA_RESURRECT_SOON is set, and the server already has the state dir and the config as it was started with. Without a server there is nothing to capture, and the failure is dropped.
resurrect_soon() {  # [seconds]
  local n=${1:-$RESURRECT_SOON} self
  # tmux expands the string as a format (#) and hands it to `sh -c`: the path is single-quoted for the shell (cfg_quote: `printf %q` writes $'...' for a newline, which a dash-style sh does not parse) and then has each # doubled, and a delay that is not a number would make `sleep` fail so that the capture ran at once.
  case $n in ''|*[!0-9.]*|*.*.*|.) n=$RESURRECT_SOON_DEFAULT ;; esac
  self=$(cfg_quote "$SELF"); self=${self//#/##}
  tmux run-shell -b "sleep $n; $self --resurrect-save >/dev/null 2>&1" </dev/null >/dev/null 2>&1 || :
}

# How often the status bar captures: resurrect.every in the config, 300 s when
# it is not there, TA_RESURRECT_EVERY over both. 0 is off (see due_every).
resurrect_every() { local e; e=$(cfg_get resurrect.every) || e=300; printf '%s' "${TA_RESURRECT_EVERY:-$e}"; }
resurrect_due()   { due_every "$RESURRECT_STAMP" "$(resurrect_every)"; }

# Whether the tmux-resurrect hook may restore on its own. On unless the config
# says one of the four words for off: a reboot that brings nothing back because
# a key was misspelt is the worse surprise, and --check names the misspelling.
resurrect_auto_on() {  # resurrect.auto: absent or anything but the four words for off = on
  local v; v=$(cfg_get resurrect.auto) || return 0
  case $v in false|no|0|off) return 1 ;; esac
}

# A conversation --resume cannot find opens an empty chat that looks restored.
# Claude Code moves transcripts between project dirs, so the recorded path is
# not trusted: any project of the login that holds the session id will do.
resurrect_has_transcript() {  # <config dir, as recorded> <sid>
  set -- "$(cfg_expand_dir "$1")"/projects/*/"$2".jsonl; [ -e "$1" ]
}

# The pane a snapshot's place names in a restored window, never one titled tagents-sidebar (the idle shell tmux-resurrect brings back where the sidebar was is swept afterwards, and a chat must not take its place). A place written with `p` counts the panes that are not titled so, from 0; a place of an older snapshot is a tmux pane index, taken as it is. Prints the pane id, or nothing when the window has no such pane.
resurrect_target() {  # <session> <window index> <place> <kind: p or empty>
  tmux list-panes -t "=$1:$2" -F '#{pane_index}|@|#{pane_id}|@|#{pane_title}' 2>/dev/null |
    LC_ALL=C awk -F'\\|@\\|' -v want="$3" -v kind="$4" '
      $3 == "tagents-sidebar" { next }
      kind == "p" { if (n++ == want + 0) { print $2; exit } next }
      $1 == want { print $2; exit }'
}

# Where a chat goes back: its own pane when tmux-resurrect put an idle shell there, a new window in its session when that pane is busy, gone, a list or an editor, or the row has no window and pane (a joined chat), a new session when even the session is gone. The other panes of the window are never touched. Prints the pane id.
resurrect_place() {  # <session> <window index> <place> <dir> <cmd> [kind]
  local sess=$1 widx=$2 pidx=$3 dir=$4 cmd=$5 kind=${6:-} t cur p
  if ! tmux has-session -t "=$sess" 2>/dev/null; then
    p=$(tmux new-session -d -s "$sess" -x 200 -y 50 -c "$dir" -P -F '#{pane_id}' "$cmd" 2>/dev/null) || return 1
    printf '%s' "$p"
    return 0
  fi
  if [ -n "$widx" ] && [ -n "$pidx" ]; then
    t=$(resurrect_target "$sess" "$widx" "$pidx" "$kind")
    if [ -n "$t" ]; then
      cur=$(tmux display -p -t "$t" '#{pane_current_command}|@|#{@tagents_list}#{@tagents_joined}#{@ta_notes_for}' 2>/dev/null)
      if [ -n "$cur" ] && is_shell_cmd "${cur%%|@|*}" && [ -z "${cur#*|@|}" ]; then
        tmux respawn-pane -k -t "$t" -c "$dir" "$cmd" 2>/dev/null &&
          tmux display -p -t "$t" '#{pane_id}' 2>/dev/null
        return
      fi
    fi
  fi
  new_pane_window "$sess" "$dir" "$cmd"
}

# The dashboard back: the cockpit, its viewport showing the window the D row names when that window exists after the restore, the first restored chat's window otherwise.
resurrect_dashboard() {  # <snapshot file> <window id of the first chat restored>
  local file=$1 first=${2:-} drow ds di win
  drow=$(LC_ALL=C awk -F"$TAB" '$1 == "D" { print $2 "\t" $3; exit }' "$file")
  [ -n "$drow" ] || return 1
  ds=${drow%%$TAB*}; di=${drow#*$TAB}
  win=$(tmux list-windows -t "=$ds:" -F '#{window_index} #{window_id}' 2>/dev/null | LC_ALL=C awk -v i="$di" '$1 == i { print $2; exit }')
  [ -n "$win" ] || win=$first
  [ -n "$win" ] || return 1
  resurrect_cockpit "$win"
}

# The list back in the cockpit: the dashboard made if it is not up, its viewport showing the window. No terminal is switched: the one attached to the window's session keeps showing it, and only the viewport's own client moves.
resurrect_cockpit() {  # <window id>
  local win=$1 sid sess w h vtty
  read -r sid sess <<<"$(tmux display -p -t "$win" '#{session_id} #{session_name}' 2>/dev/null)"
  [ -n "$sid" ] || return 1
  viewport_shown_push "$sid"
  tmux select-window -t "$win" 2>/dev/null
  if cockpit_up; then
    vtty=$(tmux show -gqv @tagents_viewport_tty 2>/dev/null)
    if [ -n "$vtty" ]; then
      tmux switch-client -c "$vtty" -t "=$sess:" 2>/dev/null
      # The window the viewport now shows is the one just selected: recorded here, with the cursor, as --follow would, since a cockpit that was only just rebuilt has no follow hook yet and the rebuild recorded the window it started on; a follow that comes after finds the window recorded and does nothing more.
      viewport_window_record "$win" && cursor_to_window "$win"
    fi
    return 0
  fi
  read -r w h <<<"$(client_raw '#{client_width} #{client_height}')"
  cockpit_make "$w" "$h" || return 1
  cockpit_await_viewport || true
  return 0
}

# tmux-resurrect saves every window's split, the sidebar's included, and gives each window back an idle shell where it was; the pane title tagents-sidebar travels with it. The viewport leaves the same: an idle shell titled tagents-viewport that is not a live viewport (the live one sets the pane option @tagents_viewport). Close every such idle shell that is not a running list (a list is a bash script and reads as a shell: list_in_pane is what tells them apart) and not the pane this runs in. A pane running anything else is never touched.
resurrect_sweep() {
  local p cmd
  tmux list-panes -a -F '#{pane_id}|@|#{pane_title}|@|#{pane_current_command}|@|#{@tagents_viewport}' 2>/dev/null |
    LC_ALL=C awk -F'\\|@\\|' -v OFS="$TAB" '$2 == "tagents-sidebar" || ($2 == "tagents-viewport" && $4 != 1) { print $1, $3 }' |
    while IFS="$TAB" read -r p cmd; do
      [ "$p" = "${TMUX_PANE:-}" ] && continue
      list_in_pane "$p" && continue
      is_shell_cmd "$cmd" || continue
      tmux kill-pane -t "$p" 2>/dev/null
    done
  return 0
}

# The restore: every A row of the snapshot that is not running already, resumed
# through agent_cmd exactly as a launch from the list would be, then the
# dashboard when it was up. One line per row says what happened to it — the
# only account of a restore a hook ever gives, so it goes to RESURRECT_LOG then.
# The lock keeps a hook and a hand-typed run from resuming the same chat twice.
# From the hook it runs once per server and only on a young one; by hand it runs whenever it is asked to.
resurrect_restore() {  # [--dry-run] [--auto] [--from <file>|latest]
  local dry=0 auto=0 file="" live n=0 k=0 total notes_panes="" st lt root
  local t sid cfgd hascfg sess widx pidx wname tname dir kind notes model argv
  local prof cmd pane note eff wid at at_w firstwin=""
  while [ $# -gt 0 ]; do
    case $1 in
      --dry-run) dry=1 ;;  --auto) auto=1 ;;  --from) shift; file=${1:-} ;;
      *) echo "tagents --resurrect: unknown option $1" >&2; return 2 ;;
    esac; shift
  done
  if [ "$auto" = 1 ]; then
    resurrect_auto_on || return 0
    # One boot's lines at a time, and only the last 2000 kept — through a temp file, so a trim that fails leaves the log whole.
    if [ -f "$RESURRECT_LOG" ] && lt=$(mktemp "$STATE_DIR/.resurrect.log.XXXXXX" 2>/dev/null); then
      { tail -n 2000 "$RESURRECT_LOG" >"$lt" && mv -f "$lt" "$RESURRECT_LOG"; } 2>/dev/null || rm -f "$lt"
    fi
    exec >>"$RESURRECT_LOG" 2>&1          # a hook has no terminal; the log is the report
    printf '\n== %s ==\n' "$(date '+%Y-%m-%d %H:%M:%S')"
    st=$(resurrect_start) || { echo "tagents: no tmux server to restore into"; return 0; }
    # tmux-resurrect fires the hook on every restore, prefix C-r hours after the boot included, where it would bring back every chat ended since. Stamped before anything is placed, so a restore that dies halfway never runs over what it placed.
    resurrect_done "$st" && { echo "tagents: already restored on this server — skipped"; return 0; }
    printf '%s\n' "$st" >"$RESURRECT_DONE" 2>/dev/null
    resurrect_young "$st" || {
      echo "tagents: this tmux server is up since $(date -r "$st" '+%Y-%m-%d %H:%M') — a manual restore on an old server, not a boot; skipped (tagents --resurrect restores by hand)"
      return 0
    }
  fi
  case $file in
    '')     file=$(resurrect_pick) || { echo "tagents: no snapshot from before this tmux server started — nothing to resurrect"; return 0; } ;;
    latest) file=$(resurrect_latest) || { echo "tagents: no snapshot yet"; return 0; } ;;
  esac
  [ -s "$file" ] || { echo "tagents: nothing recorded in $file"; return 0; }
  [ "$dry" = 1 ] || lock_dir "$RESURRECT_LOCK" "$RESURRECT_LOCK_STALE" || { echo "tagents: another resurrect is running"; return 1; }
  live=$(live_sids | tr '\n' ' ')
  total=$(LC_ALL=C awk -F"$TAB" '$1 == "A"' "$file" | wc -l | tr -d ' ')
  # Not IFS=TAB on the raw line: an empty field would collapse (see collect()
  # in state.sh), so the rows are re-joined with US first.
  while IFS="$US" read -r t sid cfgd hascfg sess widx pidx wname tname dir kind notes model argv; do
    note=""; at_w="${sess}${widx:+:$widx}"; at="$at_w${pidx:+.$pidx}"
    case " $live " in *" $sid "*) echo "– $at_w ${tname:-$wname}: already running"; k=$((k + 1)); continue ;; esac
    # A record from before the account was written down is looked for on the login this runs on.
    if [ "$hascfg" = 1 ]; then root=${cfgd:-$HOME/.claude}; else root=${CLAUDE_CONFIG_DIR:-$HOME/.claude}; fi
    if ! resurrect_has_transcript "$root" "$sid"; then
      echo "– $at_w ${tname:-$wname}: transcript gone — skipped"; k=$((k + 1)); continue
    fi
    [ -d "$dir" ] || { note="$note; $(tilde_of "$dir") is gone, resumed in ~"; dir=$HOME; }
    prof=$(resume_profile "$cfgd" "$hascfg" "$dir" "$sess")
    [ "$prof" = ask ] && { prof=""; note="$note; account not recorded, default login"; }
    tree_env "$sid"
    cmd=$(agent_cmd "$prof" resume "$sid") || { echo "! $at_w: no profile \"$prof\" — skipped"; k=$((k + 1)); continue; }
    # --resume brings back the permission mode but not a model picked with
    # --model or /model; the status line recorded that one. Effort only exists
    # on the command line it was started with.
    [ -n "$model" ] && cmd="$cmd --model $(cfg_quote "$model")"
    # Both spellings, `--effort high` and `--effort=high`; a flag, not `exit` (resurrect_pane says why).
    eff=$(printf '%s\n' "$argv" | LC_ALL=C awk '{ for (i = 1; i <= NF && !d; i++)
      if ($i == "--effort" && i < NF) { print $(i + 1); d = 1 }
      else if ($i ~ /^--effort=/) { sub(/^--effort=/, "", $i); print $i; d = 1 } }')
    [ -n "$eff" ] && cmd="$cmd --effort $(cfg_quote "$eff")"
    # The pane drops the record its previous chat left under this pane number before claude starts, so nothing reads the old session id there in between. Inside the pane, because only there is the pane number known on every path — a respawned pane, a new window, a new session.
    cmd="rm -f $(cfg_quote "$STATE_DIR")/\"\${TMUX_PANE#%}\".tsv $(cfg_quote "$STATE_DIR")/\"\${TMUX_PANE#%}\".tools; exec $cmd"
    if [ "$dry" = 1 ]; then
      echo "✓ would resume $at ${tname:-$wname} [$sid]${note}"; echo "    $cmd"
      n=$((n + 1)); continue
    fi
    pane=$(resurrect_place "$sess" "$widx" "$pidx" "$dir" "$cmd" "$kind") && [ -n "$pane" ] ||
      { echo "! $at_w: could not open a pane — skipped"; k=$((k + 1)); continue; }
    # tagents' own name is stamped again so the naming sweep keeps it; a typed
    # one goes back plain, and only when the window had to be made anew.
    wid=$(tmux display -p -t "$pane" '#{window_id}' 2>/dev/null)
    [ -n "$firstwin" ] || firstwin=$wid
    if [ -n "$tname" ]; then rename_win "$wid" "$tname"
    elif [ -n "$wname" ] && [ "$(tmux display -p -t "$pane" '#{window_name}' 2>/dev/null)" != "$wname" ]; then rename_win "$wid" "$wname" plain; fi
    [ "$notes" = 1 ] && notes_panes="$notes_panes $pane"
    echo "✓ $at ${tname:-$wname} → $pane${prof:+ ($prof)}${model:+ $model}${note}"; n=$((n + 1))
  done < <(LC_ALL=C awk -F"$TAB" -v OFS="$US" '$1 == "A" { $1 = $1; print }' "$file" | sort -t"$US" -k5,5 -k6,6n -k7,7n)
  if [ "$dry" != 1 ]; then
    # A leftover dashboard (cockpit_leftover) is neither a taken name nor shells to sweep: it is rebuilt before the dashboard step, which then finds the cockpit up.
    cockpit_leftover >/dev/null && cockpit_leftover_rebuild
    resurrect_dashboard "$file" "$firstwin" && echo "✓ dashboard"
    resurrect_notes $notes_panes
    resurrect_sweep
    unlock_dir "$RESURRECT_LOCK"
    # Every capture was held off while the chats were placed, and the newest snapshot still predates them: take it again once their records are written.
    [ "$n" -gt 0 ] && resurrect_soon "$RESURRECT_RETAKE"
  fi
  echo "tagents: $n resumed, $k skipped, $total recorded ($(tilde_of "$file"))"
  [ "$auto" = 1 ] && notice "tagents: resurrected $n agents, $k skipped — $(tilde_of "$RESURRECT_LOG")"
  return 0
}

# The parking session of an older version after a restore: an editor in it that no chat links (a reboot drops every pane option) is an orphan and goes; one that still names its chat is live, with buffers nobody saved, and stays, with the holder window, until tnotes sync has brought it back. The session is wound up, as tnotes does itself, once nothing but the holder is left in it. The names are tnotes' own (tests/resurrect.sh pins them). |@| like every other format here: a window name with a space in it, or none at all, would shift space-separated fields.
resurrect_orphan_editors() {
  local w left
  tmux has-session -t '=ta-notes' 2>/dev/null || return 0
  tmux list-panes -s -t '=ta-notes:' -F '#{window_id}|@|#{@ta_notes_for}|@|#{window_name}' 2>/dev/null |
    LC_ALL=C awk -F'\\|@\\|' '$3 != "hold" && $2 == "" { print $1 }' | LC_ALL=C sort -u |
    while IFS= read -r w; do tmux kill-window -t "$w" 2>/dev/null; done
  left=$(tmux list-panes -s -t '=ta-notes:' -F '#{window_name}' 2>/dev/null | LC_ALL=C awk '$0 != "hold" { n++ } END { print n + 0 }')
  [ "$left" = 0 ] && tmux kill-session -t '=ta-notes' 2>/dev/null
  return 0
}

# The tnotes editor of every restored chat that had one beside it, opened again once the chats are up — best-effort, and anything but `off` in resurrect.notes is reopen, as --check says. Editors tmux-resurrect brought back hold the notes files open with no @ta_notes_for to link them to a chat: orphans, closed first — in each restored chat's window the pane in the notes directory that no chat links to, and the whole session ta-notes when a save of an older version brought it back. tnotes is looked up on PATH first, then beside this script the way the refresher finds it (refresh.sh): a hook's PATH may not hold ~/.local/bin.
resurrect_notes() {  # <restored panes whose editor was beside them…> — after the agents are up
  local mode tn p w
  mode=$(cfg_get resurrect.notes) || mode=reopen
  [ "$mode" = off ] && return 0
  tn=$(command -v tnotes 2>/dev/null) || tn="${SELF%/*}/tnotes"
  [ -x "$tn" ] || return 0
  resurrect_orphan_editors
  [ $# -gt 0 ] || return 0
  for p in "$@"; do
    tmux list-panes -t "$p" -F '#{pane_id}|@|#{@ta_notes_for}|@|#{pane_current_path}' 2>/dev/null |
      LC_ALL=C awk -F'\\|@\\|' -v p="$p" '$1 != p && $2 == "" && $3 ~ /\/\.claude\/notes$/ { print $1 }' |
      while IFS= read -r w; do tmux kill-pane -t "$w" 2>/dev/null; done
  done
  sleep 1   # tnotes recognises a chat by its command name or its record; both need a moment
  for p in "$@"; do
    if "$tn" toggle "$p" >/dev/null 2>&1; then echo "✓ notes beside $p"
    else echo "! notes for $p did not reopen — prefix C-t"; fi
  done
  return 0
}
