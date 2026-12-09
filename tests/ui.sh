#!/usr/bin/env bash
#
# tests/ui.sh — what a row actually looks like: the account badge before the
# name, the columns ctrl-w can hide, the ? window that RUNS the key you pick,
# and the one-line header.
#
# NOTHING HERE MAY TOUCH THE DEFAULT TMUX SOCKET. The server is created with
# `tmux -L tatest-$$ -f /dev/null` and torn down in the trap, and tagents is
# pointed at it by exporting $TMUX in the test process — never by putting a
# `tmux` shim on $PATH, which has already once let a test relocate a real pane
# when the shim went missing.
#
# The dashboard is a REAL list: `tagents` running in a pane of the session
# `tagents` of that server, marked as the cockpit and claiming the pane, as the
# cockpit's list does. The session tatest-dash is the user's terminal: one window
# with nothing in it, which the keeper client is attached to. The agents
# are a copy of /bin/sleep named `claude`, so the process walk in live_panes
# counts them — a #!/bin/sh stub would be an `sh` to ps and never an agent.
#
# fzf is driven with --filter, which prints the matching rows and exits instead
# of drawing anything: the only way to pick a row of a picker from a script.
#
# bash 3.2, runnable from any cwd, non-zero exit on any failing check.

set -uo pipefail

# The keeper client below attaches through `script`, and a tmux client with no
# $TERM cannot open its terminal: a worker started without one (a launchd job,
# an `env -i`) would run every check against a server nobody is attached to.
# bash sets an unexported TERM=dumb when it starts without one, so "dumb" is
# the missing case too: ${TERM:-...} kept it, and the keeper failed with
# "open terminal failed: terminal does not support clear".
[ "${TERM:-dumb}" = dumb ] && TERM=xterm-256color
export TERM

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# A suite that is not run against a scratch default server aborts here, before it can reach the live one (tests/scratch-guard.sh).
. "$HERE/scratch-guard.sh" && scratch_guard ui.sh || exit 1
TA="$HERE/../tagents"

command -v tmux >/dev/null 2>&1 || { echo "ui.sh: no tmux"; exit 1; }
command -v fzf  >/dev/null 2>&1 || { echo "ui.sh: no fzf"; exit 1; }

S=tatest-$$
SOCK=""
ROOT=$(mktemp -d "${TMPDIR:-/tmp}/tagents-ui.XXXXXX") || exit 1
ROOT=$(cd "$ROOT" && pwd -P) || exit 1
# The keeper sleep is reaped by pid: `script` and the attach both die with the
# server, but a `sleep` feeding the pipe never writes to it, so it never takes
# SIGPIPE and would sit there for its full five minutes after the run.
# The socket FILE goes too: kill-server takes the server down and leaves the
# socket behind, and a directory of dead tatest-<pid> sockets is what every run
# of these suites used to add to.
trap 'tmux -L "$S" kill-server >/dev/null 2>&1
      [ -s "$ROOT/keeper.pid" ] && kill "$(cat "$ROOT/keeper.pid")" 2>/dev/null
      [ -n "$SOCK" ] && rm -f "$SOCK"
      rm -rf "$ROOT"' EXIT INT TERM

pass=0; fail=0
ok()   { if [ "$2" = "$3" ]; then pass=$((pass+1)); printf '  ok   %s\n' "$1"
         else fail=$((fail+1)); printf '  FAIL %s\n       expected: [%s]\n       actual:   [%s]\n' "$1" "$2" "$3"; fi; }
has()  { case "$3" in *"$2"*) pass=$((pass+1)); printf '  ok   %s\n' "$1" ;;
         *) fail=$((fail+1)); printf '  FAIL %s\n       expected to contain: %s\n       actual: %s\n' "$1" "$2" "$3" ;; esac; }
hasnt(){ case "$3" in *"$2"*) fail=$((fail+1)); printf '  FAIL %s\n       must not contain: %s\n       actual: %s\n' "$1" "$2" "$3" ;;
         *) pass=$((pass+1)); printf '  ok   %s\n' "$1" ;; esac; }
t()    { printf '\n%s\n' "$1"; }

# ---------------------------------------------------------------------------
# fixtures
# ---------------------------------------------------------------------------
BIN="$ROOT/bin";      mkdir -p "$BIN"
STATE="$ROOT/state";  mkdir -p "$STATE"
# The default order is the windows; sections 1 to 10 pin the order of the last message, which the marker asks for. Section 10c switches it off for its own checks and puts it back.
: >"$STATE/.order-recent"
REPO="$ROOT/repo";    mkdir -p "$REPO/.git"

# An agent is a process ps calls "claude" — that is the whole of what live_panes
# asks, and a #!/bin/sh script would not do: macOS ps reports the INTERPRETER,
# so a script called claude is an `sh` to everything that looks. Hence a copy of
# /bin/sleep under that name, re-signed because a copy of a system binary is
# killed on sight on arm64.
cp /bin/sleep "$BIN/claude" || exit 1
codesign --remove-signature "$BIN/claude" >/dev/null 2>&1
codesign -f -s - "$BIN/claude" >/dev/null 2>&1
"$BIN/claude" 0 >/dev/null 2>&1 ||
  { echo "ui.sh: cannot build a stub agent (codesign?)"; exit 1; }

# tusage, stubbed to one session so the money columns have something to show and
# something to hide. The field order is the one list() reads: sid, cost, reqs,
# ctx, last, slug, subagent cost, live subagents, cost 5h, model, $, $ 5h,
# $ subagents, unpriced requests.
cat >"$BIN/tusage" <<'EOF'
#!/bin/sh
# --windows adds three columns to the session row (dollars inside the window,
# the subagent part of them, the account) from $TA_STATE_DIR/wcols, and the
# account window rows from $TA_STATE_DIR/wrow.
for a in "$@"; do
  if [ "$a" = --sessions ]; then
    printf 'sid-p\t0\t1\t150000\t0\tslug\t0\t0\t0\tclaude-opus-5\t12.34\t3.5\t1.25\t0'
    case " $* " in
      *" --windows "*) printf '\t'; cat "$TA_STATE_DIR/wcols" 2>/dev/null || printf '0\t0\t\n'; cat "$TA_STATE_DIR/wrow" 2>/dev/null ;;
      *) printf '\n' ;;
    esac
    exit 0
  fi
done
exit 0
EOF
chmod +x "$BIN/claude" "$BIN/tusage"

# personal has a config_dir, work has none — so an empty recorded account is
# work's, and a dir nobody claims is nobody's. The directory exists and has
# been used, because a profile pointing nowhere is a config problem now, and a
# problem puts an extra item in the header these checks measure the width of.
LOGIN="$ROOT/claude-personal"
mkdir -p "$LOGIN"; : >"$LOGIN/.claude.json"
CFG="$ROOT/config.toml"
cat >"$CFG" <<EOF
[claude.profiles.personal]
config_dir = "$LOGIN"

[claude.profiles.work]
EOF
# ...and the same two with a badge written out by hand, two characters wide.
CFG2="$ROOT/config-badge.toml"
cat >"$CFG2" <<EOF
[claude.profiles.personal]
config_dir = "$LOGIN"
badge = "PP"

[claude.profiles.work]
EOF

# ...and one that ignores the one-or-two-character promise outright.
CFG3="$ROOT/config-long.toml"
cat >"$CFG3" <<EOF
[claude.profiles.personal]
config_dir = "$LOGIN"
badge = "personal!"

[claude.profiles.work]
EOF

# ...and the first one with usage.watch set, for the checks about the cost
# column only: without a watch there is no column to show or hide. The list in
# the throwaway server keeps $CFG, since a watch also puts a footer under it and
# that needs an fzf new enough for --footer.
CFGW="$ROOT/config-watch.toml"
{ cat "$CFG"; printf '\n[usage]\nwatch = "personal"\n'; } >"$CFGW"

# EXPORTED BEFORE THE SERVER EXISTS. A tmux server keeps the environment it was
# started with and hands it to every command it runs, so anything the list or an
# agent pane needs has to be in place now.
export PATH="$BIN:$PATH"
export TA_STATE_DIR="$STATE"
export TA_SESSION=tatest-dash
export TA_CONFIG="$CFG"
export TA_COUNTS_EVERY=0   # --counts is cached for 5 s by default; these checks expect fresh numbers
unset TMUX TMUX_PANE TA_MODE TA_FLAT TA_COLS TA_NEW_CMD TA_RESUME_CMD TA_HOME
unset TA_HIDE_COLS CLAUDE_CONFIG_DIR FZF_DEFAULT_OPTS

tm() { tmux -L "$S" "$@"; }

tm -f /dev/null new-session -d -s tatest-dash -x 200 -y 50 "exec sleep 600" || exit 1
tm set -g default-shell /bin/sh >/dev/null 2>&1
tm set -g default-command '' >/dev/null 2>&1
tm new-session -d -s tatest-work -c "$REPO" >/dev/null 2>&1
# THE MARK IS SET BEFORE THE LIST STARTS: a list started outside a cockpit does what --ensure-dash does for its client and ends, so the pane is made with something else in it and the list replaces that.
tm new-session -d -s tagents -x 200 -y 50 "exec sleep 600" >/dev/null 2>&1
tm set -t =tagents: @tagents_cockpit 1 >/dev/null 2>&1
tm respawn-pane -k -t =tagents:0.0 "exec '$TA'" >/dev/null 2>&1

SOCK=$(tm display -p '#{socket_path}' 2>/dev/null)
[ -n "$SOCK" ] || { echo "ui.sh: no socket for $S"; exit 1; }
TMUXV="$SOCK,0,0"

# A client on a pty, so the focus hooks have somewhere to fire and select-pane
# means something. Its stdin is a sleep, so it never reads EOF and detaches on
# its own; the whole thing is orphaned deliberately, which is why the sleep
# writes its pid down for the trap rather than being a job to wait on.
( { sleep 300 & printf '%s\n' "$!" >"$ROOT/keeper.pid"; wait; } |
    script -q /dev/null tmux -L "$S" attach -t tatest-dash >/dev/null 2>&1 & ) >/dev/null 2>&1
sleep 0.5

run() { env TMUX="$TMUXV" bash "$TA" "$@"; }

ESC=$(printf '\033')
strip() { sed "s/${ESC}\[[0-9;]*m//g"; }

# Every environment variable a check needs is handed to `env` here rather than
# prefixed onto the run() call: bash leaves an assignment made in front of a
# FUNCTION set in the shell afterwards, and a TA_HIDE_COLS left behind would
# quietly hide a column in every check after it.
rows_at() {  # <cols> [VAR=value ...] -> the list at that width, without colour
  local cols=$1
  shift
  env TMUX="$TMUXV" TA_COLS="$cols" TA_MARKS=0 "$@" bash "$TA" --list | strip
}

# A row of the list by pane id — never the group header, which carries the pane
# id of the row directly under it as well.
row_of() {
  printf '%s\n' "${2:-}" |
    awk -F'\t' -v p="${1:-}" 'index($2, "\342\226\276") == 0 && $1 == p { print $2; exit }'
}
hdr_named() {  # <rows> <group name> — the header line of that group
  printf '%s\n' "${1:-}" | awk -F'\t' -v n="$(printf '\342\226\276 ')${2:-}" 'index($2, n) > 0 { print $2; exit }'
}
# WHAT SITS BETWEEN THE AGE AND THE NAME — the badge cell, padding and all, so a
# missing column and a blank one are told apart rather than both reading as "no
# badge". There is exactly one m:ss on a row and the name appears once.
cell() {  # <pane> <rows> <name>
  row_of "$1" "$2" | sed -n "s/.*[0-9]:[0-9][0-9]  \(.*\)$3 .*/\1/p"
}

# HOW MANY TIMES a word is on a row. The flat project column and the name are
# both the basename of the repo here, so "is the project still there" cannot be
# asked with `has` — only by counting.
occurs() { printf '%s' "${2:-}" | awk -v w="${1:-}" '{ print gsub(w, "") + 0 }'; }

where() { tm display -p -t "${1:-}" '#{window_id}' 2>/dev/null; }
sess_of() { tm display -p -t "${1:-}" '#{session_name}' 2>/dev/null; }
lives() { tm list-panes -a -F '#{pane_id}' 2>/dev/null |
            awk -v p="${1:-}" '$1 == p { f = 1 } END { print f ? "yes" : "no" }'; }

# The records the badge is read off. Pane ids nothing owns, so these are closed
# rows: what the account column says has nothing to do with whether a Claude is
# running, and a closed row renders every column a live one does.
mkrec() {  # <pane key> <session id> <recorded account, or - for a 6-field record>
  if [ "$3" = - ]; then
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
      "$(date +%s)" done "$2" "$REPO" "" "waiting" >"$STATE/$1.tsv"
  else
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
      "$(date +%s)" done "$2" "$REPO" "" "waiting" "$3" >"$STATE/$1.tsv"
  fi
}
mkrec 8001 sid-p "$LOGIN"                   # claims the personal profile
mkrec 8002 sid-w ""                         # unset: the one profile with no dir
mkrec 8003 sid-u "/tmp/.claude-nobody"      # a dir no profile has heard of
mkrec 8004 sid-o -                          # written before the account was

# The list claims the pane it runs in; the ? window and the actions find it by that claim.
LIST=""
i=0
while [ "$i" -lt 80 ]; do
  LIST=$(tm list-panes -a -F '#{pane_id} #{@tagents_list}' 2>/dev/null |
           awk '$2 != "" { print $1; exit }')
  [ -n "$LIST" ] && break
  i=$((i + 1)); sleep 0.25
done
[ -n "$LIST" ] || { echo "ui.sh: the list never claimed a pane"; exit 1; }
# The window on screen: the one the keeper client shows, in the session of the user's terminal.
DWIN=$(where "=tatest-dash:")

# One live agent, for the columns that only exist for a pane that is really
# there. Its own session id, and NOT one of the closed records above: a session
# that is running right now is never also offered as a closed one, so sharing an
# id would take that closed row off the list entirely.
A=$(tm new-window -d -t tatest-work: -P -F '#{pane_id}' -c "$REPO" \
      "exec '$BIN/claude' 600" 2>/dev/null)
# A title of its own. Nothing here sets one, and tmux then shows the machine
# name — the FULL one, alex-MacBook-Pro.local on a Mac — which names nothing
# and is exactly what the name rule drops. The no-config check below compares
# this tree byte for byte, so the name of this row must not depend on what the
# machine is called.
tm select-pane -T "live agent" -t "$A"
AHOME=$(sess_of "$A")
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
  "$(date +%s)" working sid-live "$REPO" "" "on it" "$LOGIN" \
  >"$STATE/${A#%}.tsv"
sleep 0.3

# ---------------------------------------------------------------------------
t "1. the badge column"
# ---------------------------------------------------------------------------
WIDE=$(rows_at 140)
NARROW=$(rows_at 60)

ok "a record claiming personal is p (wide)"   "p " "$(cell %8001 "$WIDE" repo)"
ok "...and p on a narrow pane too"            "p " "$(cell %8001 "$NARROW" repo)"
ok "an unset account is the profile that has none" "w " "$(cell %8002 "$WIDE" repo)"
ok "...also at 60 columns"                    "w " "$(cell %8002 "$NARROW" repo)"
ok "a dir no profile claims is ?"             "? " "$(cell %8003 "$WIDE" repo)"
ok "a six-field record says nothing, in the column width" \
   "  " "$(cell %8004 "$WIDE" repo)"

BADGED=$(rows_at 140 TA_CONFIG="$CFG2")
ok "an explicit badge is rendered as written" "PP " "$(cell %8001 "$BADGED" repo)"
ok "...and every other badge is padded to it" "w  " "$(cell %8002 "$BADGED" repo)"

# A LONGER ONE IS CLIPPED, and the reason is not tidiness: the column is as wide
# as the widest badge at EVERY breakpoint, so `badge: personal!` widened every
# row by eight columns and took the detail column off a narrow list entirely.
LONG=$(rows_at 140 TA_CONFIG="$CFG3")
ok "a badge longer than two characters is clipped to two" "pe " "$(cell %8001 "$LONG" repo)"
ok "...so the column is still two wide for everybody else" "w  " "$(cell %8002 "$LONG" repo)"
ok "...at the width where it did the damage, too" "pe " \
   "$(cell %8001 "$(rows_at 45 TA_CONFIG="$CFG3")" repo)"

# With nothing configured there is no column at all — not an empty one.
NOCFG=$(rows_at 140 TA_CONFIG=/nonexistent/config.toml)
ok "no profiles, no column"       "" "$(cell %8001 "$NOCFG" repo)"
ok "...at every width"            "" "$(cell %8001 "$(rows_at 60 TA_CONFIG=/nonexistent/config.toml)" repo)"

# ...and nothing else is on the rows either. With no profiles there is no badge
# column, and with no usage watched there is no context, cost or model column
# and no room kept for one. What is left is as wide as the widest value in it:
# the location four (`:1.0` in the tree, which leaves its
# session to the header), the account ten at most, so claude-personal is cut,
# and the name as wide as the longest name, ten for "live agent". The age is the
# one field that moves between two runs, so it is normalised away, and so is the
# temp dir. The group of the user's terminal is left out: its row names the
# directory the suite was started in.
agenorm() { sed -e 's/[0-9]*:[0-9][0-9]/AGE/g' -e "s|$REPO|REPO|g"; }
W0=$(where tatest-work:0)
want=$(printf '%b' "$(cat <<EOF
$A\t▾ tatest-work  REPO  \tworking\tsid-live\tREPO
$A\t  ├─   AGE  live agent claude-pe… :1.0 on it\tworking\tsid-live\tREPO
$W0\t  └─ bash\tnone\t\tREPO
%8001\t▾ no window  \tdead\tsid-p\tREPO
%8001\t  ├─   AGE  repo       claude-pe… —    closed — enter resumes it\tdead\tsid-p\tREPO
%8002\t  ├─   AGE  repo       default    —    closed — enter resumes it\tdead\tsid-w\tREPO
%8003\t  ├─   AGE  repo       claude-no… —    closed — enter resumes it\tdead\tsid-u\tREPO
%8004\t  └─   AGE  repo                  —    closed — enter resumes it\tdead\tsid-o\tREPO
EOF
)")
ok "no config: no badge, context, cost or model column, and the others as wide as their widest value" \
   "$want" "$(rows_at 140 TA_CONFIG=/nonexistent/config.toml | awk -F'\t' -v k="$DWIN" '$1 != k' | agenorm)"

# THE CASE THE WIDTH TABLE GOT WRONG: a narrow pane with no usage tracked, pinned at 63 columns, the narrowest width at which this row still has both its account and its location. The table dropped the location below its breakpoint and kept six columns for a context figure that never comes, so the row lost the one thing that says where the agent is and spent the room on blanks. Now nothing is reserved for a column with no values in it, and the location stays.
NOUSAGE=$(row_of "$A" "$(rows_at 63 TA_CONFIG="$CFG")" | agenorm)
has "63 columns, no usage tracked: the location column is kept" " :1.0 " "$NOUSAGE"
ok  "...and the room goes to what is there, not to empty context and cost columns" \
    "  ├─   AGE  p live agent personal   :1.0 on it" "$NOUSAGE"

# ---------------------------------------------------------------------------
t "1b. a pane wider than the table"
# ---------------------------------------------------------------------------
# From here to the end of the picker checks every row is drawn with the cost
# column on, which is what the widths and the hiding are measured against.
export TA_CONFIG="$CFGW"

# A record of its own, with a label far longer than the 24 columns the width
# table used to stop at, torn down again at the end of the section so nothing
# after it sees an extra agent in the tree.
LONG=abcdefghij-klmnopqrst-uvwxyz-0123456789
mkrec 8009 sid-wide ""
printf 'sid-wide\t%s\n' "$LONG" >>"$STATE/labels.tsv"

WIDE=$(rows_at 230)
# THE NAME COLUMN GROWS INTO WHATEVER THE DETAIL DOES NOT NEED. With every
# column shown, 100 columns leave the name no room and it is cut; hide the
# columns and the same 100 spell it out — the freed width goes to the name
# before it goes to the detail. At 140 the detail already has spare columns,
# and at 230 there is room for anything.
hasnt "at 100 columns with every column shown the long name is cut" "$LONG" "$(row_of %8009 "$(rows_at 100)")"
has   "...but with the columns hidden it is spelled out" "$LONG" \
      "$(row_of %8009 "$(rows_at 100 TA_HIDE_COLS=ctx,cost,model,acct,loc)")"
has   "at 140 columns the detail has spare room, so it is spelled out too" "$LONG" "$(row_of %8009 "$(rows_at 140)")"
# A 61-column list with the columns hidden: the tier would give the name 18;
# the names get everything but the columns the detail needs.
has   "on a 61-column list with the columns hidden the name gets the width" "${LONG:0:30}" \
      "$(row_of %8009 "$(rows_at 61 TA_HIDE_COLS=ctx,cost,model,acct,loc)")"
has   "...and at 230 it is spelled out in full"   "$LONG" "$(row_of %8009 "$WIDE")"

# A ROW SHOWS ITS STATE BY THE GLYPH ALONE. No state word is drawn at any width, so a long name keeps the room the word used to take.
HIDE5=ctx,cost,model,acct,loc
has   "at 70 columns the long name is spelled out in full" "$LONG" "$(row_of %8009 "$(rows_at 70 TA_HIDE_COLS=$HIDE5)")"
has   "at 80 columns the name is whole" "$LONG" "$(row_of %8009 "$(rows_at 80 TA_HIDE_COLS=$HIDE5)")"
hasnt "...and no state word is drawn" "✗ closed" "$(row_of %8009 "$(rows_at 80 TA_HIDE_COLS=$HIDE5)")"

# THE DETAIL KEEPS AS MANY COLUMNS AS ITS WIDEST LINE, up to ten, and the name takes the rest. With one row whose detail is `on it`, five columns, a 66-column list spells the long name out; a floor of ten for the detail would have cut it at 37.
ONE="$ROOT/state-one"; mkdir -p "$ONE"; cp "$STATE/${A#%}.tsv" "$ONE/"
printf 'sid-live\t%s\n' "$LONG" >"$ONE/labels.tsv"
has   "a detail of five columns leaves the long name its room" "$LONG" "$(row_of "$A" "$(rows_at 66 TA_STATE_DIR="$ONE" TA_HIDE_COLS=$HIDE5)")"

# The rows have to grow into the pane, not past it: fzf wraps anything wider and
# a wrapped row is two rows.  Counted in characters, not bytes — the tree and the
# badges are multibyte.
WIDEST=$(printf '%s\n' "$WIDE" | cut -f2 |
           while IFS= read -r l; do
             printf '%s' "$l" | LC_ALL=en_US.UTF-8 wc -m
           done | sort -n | tail -1 | tr -d ' ')
ok "...and no row overflows the pane it was built for" \
   yes "$([ "${WIDEST:-999}" -le 228 ] && echo yes || echo no)"

# The other half of the same bargain: a column is dropped because the detail
# needs the room, so where the detail does not need it the column stays.
has "87 columns still have room for the model" "opus5" "$(row_of %8001 "$(rows_at 87)")"

rm -f "$STATE/8009.tsv"
grep -v '^sid-wide	' "$STATE/labels.tsv" >"$STATE/labels.new" 2>/dev/null
mv "$STATE/labels.new" "$STATE/labels.tsv" 2>/dev/null

# ---------------------------------------------------------------------------
t "2. hiding columns"
# ---------------------------------------------------------------------------
# The money first: hiding cost has to take every dollar figure with it, and
# leave the ⑂ subagent COUNT alone, which is not money.
FULL=$(rows_at 140)
has "the cost column is there to begin with" '$12.3' "$(row_of %8001 "$FULL")"
hasnt "...and the subagent share is not drawn by default" '⑂$' "$(row_of %8001 "$FULL")"
SUBON=$(rows_at 140 TA_HIDE_COLS=none)
has "...but it is, once the sub column is shown" '⑂$1.25' "$(row_of %8001 "$SUBON")"
hasnt "...and cost hidden takes it away again" '⑂$' "$(row_of %8001 "$(rows_at 140 TA_HIDE_COLS=cost)")"
has "...and the group total in the header" "/5h"      "$(hdr_named "$FULL" "no window")"

NOCOST=$(rows_at 140 TA_HIDE_COLS=cost)
hasnt "hiding cost takes the column"          '$12.3'  "$(row_of %8001 "$NOCOST")"
hasnt "...the subagent share"                 '⑂$'     "$(row_of %8001 "$NOCOST")"
hasnt "...and the /5h total off the header"   "/5h"    "$(hdr_named "$NOCOST" "no window")"
has   "...while the context is untouched"     "150k"   "$(row_of %8001 "$NOCOST")"
has   "...and so is the model"                "opus5"  "$(row_of %8001 "$NOCOST")"

hasnt "hiding ctx takes the token figure"   "150k"     "$(row_of %8001 "$(rows_at 140 TA_HIDE_COLS=ctx)")"
hasnt "hiding model takes the model"        "opus5"    "$(row_of %8001 "$(rows_at 140 TA_HIDE_COLS=model)")"
hasnt "hiding acct takes the account name"  "personal" "$(row_of %8001 "$(rows_at 140 TA_HIDE_COLS=acct)")"
ok    "hiding badge takes the indicator"    ""         "$(cell %8001 "$(rows_at 140 TA_HIDE_COLS=badge)" repo)"
# loc is asked of the live agent: a closed row has no pane to name.
has   "the location column is there"        " :1.0 " "$(row_of "$A" "$(rows_at 140)")"
hasnt "...without the session, which the header names" "tatest-work:" "$(row_of "$A" "$(rows_at 140)")"
hasnt "hiding loc takes it"                 ":1.0"   "$(row_of "$A" "$(rows_at 140 TA_HIDE_COLS=loc)")"
# AND IT TAKES NOTHING ELSE WITH IT. Flat mode has no group headers, so the
# 14-wide group column (the session, or "no window") is the only thing on the row
# that says which group an agent belongs to — and it was drawn under the location
# column's own width, so `loc` quietly took it away too. Counted rather than
# grepped: a closed row is in "no window".
FLAT=$(rows_at 140 TA_FLAT=1)
FLATNOLOC=$(rows_at 140 TA_FLAT=1 TA_HIDE_COLS=loc)
ok    "flat rows name the group as well as the agent" 1 \
      "$(occurs 'no window' "$(row_of %8001 "$FLAT")")"
ok    "...and hiding loc leaves the group where it was" 1 \
      "$(occurs 'no window' "$(row_of %8001 "$FLATNOLOC")")"
has   "...a live agent's group is its session" "tatest-work" "$(row_of "$A" "$FLATNOLOC")"
hasnt "...while the pane column really is gone" "tatest-work:" "$(row_of "$A" "$FLATNOLOC")"
# Two at once, and the detail column gets the width — nothing is reordered.
NOBOTH=$(rows_at 140 TA_HIDE_COLS=cost,model)
hasnt "several at once: no cost"  '$12.3' "$(row_of %8001 "$NOBOTH")"
hasnt "...and no model"           "opus5" "$(row_of %8001 "$NOBOTH")"
has   "...and the name is still there" "repo" "$(row_of %8001 "$NOBOTH")"

# ---------------------------------------------------------------------------
t "2b. a subscription login reads in percent of its week"
# ---------------------------------------------------------------------------
# The window row is what tusage --windows prints for an account with a status-line
# record: 7d at 40% and $100 priced over the window up to that record make $2.50 a
# percent. The session priced $5 inside the window (its $12.34 all-time is not what
# counts), so it is 2.0%, its $1 of subagents 0.4%, and the $3.5 of the last five
# hours 1.4%. The ratelimit file only has to exist: it is what tells the collector
# to ask, and the stub answers.
wrow() {  # <7d percent> <window usd>
  printf '@w\tpersonal\t1\t%s\t9999999999\t23\t9999999999\t%s\n' "$1" "$2" >"$STATE/wrow"
}
mkdir -p "$STATE/ratelimit"; : >"$STATE/ratelimit/default.tsv"
wrow 40 100
printf '5\t1\tpersonal\n' >"$STATE/wcols"
PCT=$(rows_at 140 TA_HIDE_COLS=none)
has   "the session is a share of the week, always marked as an estimate" '~2.0%' "$(row_of %8001 "$PCT")"
hasnt "...and not dollars"                                               '$12.3' "$(row_of %8001 "$PCT")"
has   "...the subagent share converts the same way"                      '⑂0.4%' "$(row_of %8001 "$PCT")"
has   "...and so does the five-hour total on the header"                 '1.4%/5h' "$(hdr_named "$PCT" "no window")"
hasnt "hiding cost takes the percent with it" '2.0%' "$(row_of %8001 "$(rows_at 140 TA_HIDE_COLS=cost)")"
hasnt "...and the header's"                   '/5h'  "$(hdr_named "$(rows_at 140 TA_HIDE_COLS=cost)" "no window")"

CFGU="$ROOT/config-usd.toml"
{ cat "$CFGW"; printf 'display = "usd"\n'; } >"$CFGU"
has "display = usd forces dollars" '$12.3' "$(row_of %8001 "$(rows_at 140 TA_CONFIG="$CFGU")")"
CFGP="$ROOT/config-percent.toml"
{ cat "$CFGW"; printf 'display = "percent"\n'; } >"$CFGP"
has "display = percent is the same as auto" '~2.0%' "$(row_of %8001 "$(rows_at 140 TA_CONFIG="$CFGP")")"

wrow 0.5 100
has "under 1% of the week the quotient is noise, so dollars" '$12.3' "$(row_of %8001 "$(rows_at 140)")"
wrow 40 0
has "a window with nothing priced in it falls back to dollars" '$12.3' "$(row_of %8001 "$(rows_at 140)")"
printf '5\t1\t\n' >"$STATE/wcols"; wrow 40 100
has "a session in no account window (no account on its row) stays in dollars" '$12.3' "$(row_of %8001 "$(rows_at 140)")"
rm -f "$STATE/wrow" "$STATE/wcols" "$STATE/ratelimit/default.tsv"
has "an Enterprise login, with no record, stays in dollars" '$12.3' "$(row_of %8001 "$(rows_at 140)")"

# The picker itself. No port: there is no list listening for this one, which
# must degrade to "the toggle happens, nothing reloads".
ok "only sub is hidden to start with" "sub" "$(run --hidden-cols)"
env TMUX="$TMUXV" FZF_DEFAULT_OPTS=--filter=cost bash "$TA" --ask-columns
ok "the picker hides the column it was given" $'cost\nsub' "$(run --hidden-cols)"
has "...and says so in its own rows" "[ ] cost" "$(run --col-rows)"
hasnt "...and the list drawn after it has no money on it" '$12.3' \
      "$(row_of %8001 "$(rows_at 140)")"
env TMUX="$TMUXV" FZF_DEFAULT_OPTS=--filter=cost bash "$TA" --ask-columns
ok "and shows it again on the second pass" "sub" "$(run --hidden-cols)"
has "...with the checkmark back" "[x] cost" "$(run --col-rows)"
# A KEY IS A STRING. The membership test used to be a regular expression, so
# `co.t` matched `cost`, passed the "is this a real column" guard and was written
# into the state file as a hidden column nothing renders and the picker cannot
# offer back. --toggle-col is a documented entry point and takes its key from a
# human.
run --toggle-col 'co.t' >/dev/null 2>&1
ok "a key that merely matches a column as a regex is not a column" "sub" "$(run --hidden-cols)"
run --toggle-col '.*' >/dev/null 2>&1
ok "...nor is one that matches all of them"                        "sub" "$(run --hidden-cols)"
run --toggle-col zzz >/dev/null 2>&1
ok "...and an ordinary unknown key is still refused"               "sub" "$(run --hidden-cols)"
# The share is a column of its own that starts hidden: turning it on is written as `+sub`, which survives a restart, and turning it off again removes the line.
run --toggle-col sub >/dev/null 2>&1
ok "the sub column is shown by the picker's toggle: nothing is hidden" "" "$(run --hidden-cols)"
ok "...and that is written down as +sub" "+sub" "$(cat "$STATE/cols")"
has "...and the list draws the share" '⑂$1.25' "$(row_of %8001 "$(rows_at 140)")"
run --toggle-col sub >/dev/null 2>&1
ok "toggled again it is hidden once more" "sub" "$(run --hidden-cols)"
ok "...and the state file is empty" "" "$(cat "$STATE/cols")"
# The environment override is exactly that — an override, not a second file.
ok "TA_HIDE_COLS wins over the state file" "model" \
   "$(env TMUX="$TMUXV" TA_HIDE_COLS=model bash "$TA" --hidden-cols)"

# THE BINDING ITSELF. Everything above drove the picker with --filter, which
# never reaches a binding at all — so the picker is run in a pane of the
# throwaway server here and the key is actually pressed. What is being checked
# is the half of the design that only exists in the binding: enter toggles, the
# picker STAYS OPEN with the checkmark flipped, and the cursor is where it was.
PICK=$(tm new-window -d -t tatest-dash: -P -F '#{pane_id}' \
         "exec env TA_CONFIG='$CFGW' '$TA' --ask-columns" 2>/dev/null)
sleep 1
tm send-keys -t "$PICK" Down Down Enter; sleep 1    # third row down is cost
ok  "enter in the picker hides the row under the cursor" $'cost\nsub' "$(run --hidden-cols)"
has "...and the picker is still up, checkmark flipped"   "[ ] cost" \
    "$(tm capture-pane -p -t "$PICK" 2>/dev/null)"
tm send-keys -t "$PICK" Enter; sleep 1
ok  "...with the cursor still on it, so enter puts it back" "sub" "$(run --hidden-cols)"
tm send-keys -t "$PICK" Escape; sleep 0.7
ok  "esc closes the picker" no "$(lives "$PICK")"
export TA_CONFIG="$CFG"

# ---------------------------------------------------------------------------
t "3. the ? window"
# ---------------------------------------------------------------------------
# The table against the bindings is checked at the bottom of this file, against
# the argv fzf was really handed — the keys are configurable now, so the source
# of dash() is no longer an answer to "what is bound".
TABLE=$(run --keys | cut -f1 | sort)
has "the two that cannot be run from here are still listed" "ctrl-q" "$TABLE"
has "...both of them"                                       "esc"    "$TABLE"
# The verb column exactly as the spec has it (dashboard-keys, "Table of keys"): the spec's order, a leading colon on what the list runs itself, :none on the ? line and :quit on the esc line.
ok "the verbs come in the spec's order, then the esc line" \
   "open beside new pick shell goto send rename undock kill :tree :preview :refresh :columns :usage :closed :none :quit :order dir :collapse project lead :none :quit" \
   "$(run --keys | cut -f2 | paste -s -d ' ' -)"

ok "the new-lead verb is on ctrl-z, a key that needs no Alt" "ctrl-z" "$(run --keys | LC_ALL=C awk -F'\t' '$2 == "lead" { print $1 }')"
ok "the right-click row is listed, with no verb to run" ":none" "$(run --keys | LC_ALL=C awk -F'\t' '$1 == "right-click" { print $2 }')"
ok "U1 the new-project verb is on +, after every other verb" "+" "$(run --keys | LC_ALL=C awk -F'\t' '$2 == "project" { print $1 }')"
# A Mac's terminal sends Option as a character unless it is set to send it as Alt, so a default on alt- is a key its owner cannot press.
ok "U1 no default is an alt- key" "" "$(run --keys | LC_ALL=C awk -F'\t' '$1 ~ /^alt-/ { print $2 }' | paste -s -d ' ' -)"
has "the ? line describes the cockpit's keys" "cockpit" "$(run --keys | LC_ALL=C awk -F'\t' '$2 == ":none"')"

# AND IT REALLY RUNS THE KEY. Undock, end to end: a chat joined beside another
# window's chat is broken out into its home session, exactly as ctrl-u would do.
run --act beside "$A" live sid-live "$REPO" >/dev/null 2>&1; sleep 0.5
ok "the agent is joined into the window on screen" "$DWIN" "$(where "$A")"
# The picker searches the description column, where undock reads "break a joined chat out into a window of its own".
env TMUX="$TMUXV" FZF_DEFAULT_OPTS="--exact --filter=break" bash "$TA" \
  --ask-keys "" "$A" live sid-live "$REPO" >/dev/null 2>&1
sleep 0.5
ok "picking undock in the ? window breaks it out into its home session" "$AHOME" "$(sess_of "$A")"
ok "...and the agent is still alive"              yes      "$(lives "$A")"

# AND IT RUNS THE KEYS THAT ASK A QUESTION. Every check above runs --ask-keys as
# a plain process, which is the one shape that cannot see this: the ? window is
# the body of a display-popup, and a display-popup issued from inside one returns
# rc=0 and does nothing at all. So rename, send, kill and ctrl-p each returned
# from prompt() believing they had asked, and the key was a silent no-op. Run
# here as a real popup body, with the answer on stdin — the prompt reads the
# popup's own tty, which is what a pipe into it stands in for.
KST="$ROOT/keys-state"; mkdir -p "$KST"
tm display-popup -E -w 60% -h 20 -t "$LIST" \
  sh -c "printf 'zzname\n' | env TMUX='$TMUXV' TA_STATE_DIR='$KST' \
           FZF_DEFAULT_OPTS=--filter=rename bash '$TA' --ask-keys '' $A working sid-pop '$REPO'" \
  >/dev/null 2>&1
ok "picking rename inside the popup really asks, and the name lands" \
   "$(printf 'sid-pop\tzzname')" "$(cat "$KST/labels.tsv" 2>/dev/null)"

# The two listed keys do nothing at all from here, which is the whole of what
# they promise: no error, and nothing killed.
wins=$(tm list-windows -a -F x 2>/dev/null | wc -l | tr -d ' ')
env TMUX="$TMUXV" FZF_DEFAULT_OPTS=--filter=quit bash "$TA" \
  --ask-keys "" "$A" live sid-live "$REPO" >/dev/null 2>&1
ok "picking quit exits cleanly"       0    "$?"
ok "...and kills nothing"             yes  "$(lives "$A")"
ok "...and closes no window"          "$wins" "$(tm list-windows -a -F x 2>/dev/null | wc -l | tr -d ' ')"
ok "...and the list is still running" yes  "$(lives "$LIST")"

# ---------------------------------------------------------------------------
t "4. the header is one line"
# ---------------------------------------------------------------------------
H=$(run --header 100 'open here' 'ctrl-q quit')
ok  "one line at 100 columns" 1 "$(printf '%s\n' "$H" | awk 'END { print NR }')"
has "...naming the ? window"  "? keys" "$H"
has "...and enter"            "enter open here" "$H"
HP=$(run --header 100 'open in sidebar' '')
ok  "one line in popup mode too" 1 "$(printf '%s\n' "$HP" | awk 'END { print NR }')"
hasnt "...without the quit key" "ctrl-q" "$HP"
# keyhdr still packs: three items do not fit a pane this narrow, and a truncated
# header is a key nobody can see.
ok "a very narrow pane still gets every item, on more lines" 2 \
   "$(run --header 34 'open here' 'ctrl-q quit' | awk 'END { print NR }')"

# ---------------------------------------------------------------------------
t "5. the header comment IS the help"
# ---------------------------------------------------------------------------
# The usage block is what --help prints, so an entry point missing from it is an
# entry point nobody can find. The --ask-* bodies are deliberately not in there;
# these two are not internals — they are the picker, taken apart.
HELP=$(run --help)
has "--col-rows is documented"   "--col-rows"   "$HELP"
has "--toggle-col is documented" "--toggle-col" "$HELP"
# ...and a key taken off fzf says what it cost, the way ? already does.
has "the ctrl-w entry says what it takes from the filter query" \
    "delete-the-word" "$HELP"
has "--preview-popup is documented"  "--preview-popup" "$HELP"
has "--sync-names is documented"     "--sync-names"    "$HELP"
has "--check is documented"          "--check"         "$HELP"

# ---------------------------------------------------------------------------
t "6. ctrl-v is a modal, not a column off the list"
# ---------------------------------------------------------------------------
# THE BODY. Driven with a pipe, which is what a test has instead of the popup
# tty: less renders to a pipe the way cat does, so what comes out is exactly
# what the popup would have shown.
PV=$(env TMUX="$TMUXV" bash "$TA" --ask-preview %8001 done </dev/null 2>/dev/null | strip)
has "the modal renders the preview"        "session sid-p" "$PV"
has "...the state and the detail with it"  "waiting"       "$PV"
has "...names the agent on the first line" "repo"          "$PV"
has "...and says how to close it"          "q closes"      "$PV"

# AND WITHOUT A PAGER. `less` is what makes the tusage table and the transcript
# tail scrollable, and it is also what a stripped-down machine has not got — so
# the text is printed and any key closes it instead. The PATH here is built by
# hand rather than emptied: everything the body reaches for is on it except the
# one thing being taken away.
NOLESS="$ROOT/noless"; mkdir -p "$NOLESS"
# bash is on it because `env PATH=… bash` looks the interpreter up in the NEW
# PATH, so leaving it out is a test that runs nothing and reports no output.
for b in awk bash basename cat cut date dirname find grep head hostname jq \
         mkdir rm sed sort tail tmux tr wc; do
  bp=$(command -v "$b" 2>/dev/null) && ln -sf "$bp" "$NOLESS/$b"
done
PVNL=$(env TMUX="$TMUXV" PATH="$BIN:$NOLESS" bash "$TA" --ask-preview %8001 done \
         </dev/null 2>/dev/null | strip)
has "with no less on PATH the same text is printed" "session sid-p" "$PVNL"
has "...and the hint says what closes it now"       "any key closes" "$PVNL"

# THE HEADING IS THE AGENT'S NAME — ALL OF IT. The checks above reach the
# basename fallback (%8001 is a pane that does not exist), so no title was ever
# resolved by them: what the heading used to do to a real one was drop the first
# WORD, `Search index rebuild` announced as `index rebuild`, while
# the row and the window name for the same agent kept all three. Only a leading
# glyph comes off, which is the rule the list and the sweep both apply.
heading() {  # <pane> -> the modal's first line, without the hint after it
  env TMUX="$TMUXV" bash "$TA" --ask-preview "${1:-}" working </dev/null 2>/dev/null |
    strip | sed -n '1s/  q closes$//p'
}
tm select-pane -T 'Search index rebuild' -t "$A"
ok "the heading names the agent, whole" "Search index rebuild" "$(heading "$A")"
tm select-pane -T '✳ Search index rebuild' -t "$A"
ok "...with Claude's spinner glyph off it" "Search index rebuild" "$(heading "$A")"
# A one-letter non-ASCII first word is a word, not a glyph: the list row keeps it.
tm select-pane -T 'я иду' -t "$A"
has "the list row keeps a one-letter Cyrillic first word" "я иду" "$(row_of "$A" "$(rows_at 140)")"
tm select-pane -T '✳ Search index rebuild' -t "$A"
# ...and it agrees with the two other places the same agent is named.
tm select-pane -T 'Search index rebuild' -t "$A"
run --sync-names >/dev/null 2>&1
ok "...and with the name its window gets" "$(heading "$A")" \
   "$(tm display -p -t "$A" '#{window_name}')"

# THE ? WINDOW'S OWN ROUTE TO IT. In the popup list ctrl-v is still fzf's own
# toggle, so :preview POSTs it — captured with a curl of our own, since what is
# being checked is the request and not what fzf does with it.
CURLBIN="$ROOT/curlbin"; mkdir -p "$CURLBIN"
cat >"$CURLBIN/curl" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >>"$ROOT/curl.log"
EOF
chmod +x "$CURLBIN/curl"
: >"$ROOT/curl.log"
env TMUX="$TMUXV" PATH="$CURLBIN:$PATH" TA_MODE=popup FZF_DEFAULT_OPTS=--filter=preview \
  bash "$TA" --ask-keys 4242 "$A" working sid-live "$REPO" >/dev/null 2>&1
has "in the popup list :preview posts fzf's own toggle" \
    "toggle-preview" "$(cat "$ROOT/curl.log" 2>/dev/null)"

# ...while in a sidebar the ? window is itself a popup, and a popup cannot open
# a second one. It asks the tmux server to open the modal instead, once this
# popup has closed — so nothing is posted and a preview body turns up shortly
# after. The state is a token of this run so the process it is looked for by
# cannot be anybody else's.
PVSTATE="zzpv$$"
: >"$ROOT/curl.log"
env TMUX="$TMUXV" PATH="$CURLBIN:$PATH" FZF_DEFAULT_OPTS=--filter=preview \
  bash "$TA" --ask-keys 4242 "$A" "$PVSTATE" sid-live "$REPO" >/dev/null 2>&1
ok "in a sidebar :preview posts nothing at all" "" "$(cat "$ROOT/curl.log" 2>/dev/null)"
PVPID=""
i=0
while [ "$i" -lt 24 ]; do
  PVPID=$(ps -eo pid=,args= 2>/dev/null |
            awk -v k="--ask-preview $A $PVSTATE" 'index($0, k) > 0 { print $1; exit }')
  [ -n "$PVPID" ] && break
  i=$((i + 1)); sleep 0.25
done
ok "...and opens the modal through the tmux server instead" \
   yes "$([ -n "$PVPID" ] && echo yes || echo no)"
tm display-popup -C >/dev/null 2>&1
[ -n "$PVPID" ] && kill "$PVPID" 2>/dev/null
sleep 0.3

# THE FZF COMMAND LINE ITSELF, from a real run: a fake fzf that writes its
# arguments down and then sits there, because dash() restarts fzf every time it
# exits and a fake that returned would respawn itself for ever. The list is
# started in a window of the throwaway server, which is the only way it gets a
# TMUX_PANE to claim and a tty to measure — this is the last section for that
# reason, since claiming makes it the sidebar in place of the real list above.
FZFBIN="$ROOT/fzfbin"; mkdir -p "$FZFBIN"
cat >"$FZFBIN/fzf" <<'EOF'
#!/bin/sh
for a in "$@"; do printf '%s\n' "$a"; done >"$FZFDUMP"
exec sleep 300
EOF
chmod +x "$FZFBIN/fzf"

dumpargs() {  # <dump file> <extra env for the list> -> the argv, one per line
  local out=$1 envs=$2 w
  rm -f "$out"
  w=$(tm new-window -d -t =tagents: -P -F '#{window_id}' \
        "PATH='$FZFBIN':\$PATH FZFDUMP='$out' $envs exec '$TA'" 2>/dev/null)
  i=0
  while [ "$i" -lt 40 ]; do
    [ -s "$out" ] && break
    i=$((i + 1)); sleep 0.25
  done
  tm kill-window -t "$w" >/dev/null 2>&1
  cat "$out" 2>/dev/null
}

# $SELF is the path tagents resolves for itself, which is the one written into
# every binding — never the $HERE/../tagents this suite calls it by.
SELF=$(cd "$(dirname "$TA")" && pwd)/$(basename "$TA")
TAB=$'\t'

SIDEBAR=$(dumpargs "$ROOT/fzf-sidebar" '')
ok "the sidebar list asks fzf for no preview at all" 0 \
   "$(printf '%s\n' "$SIDEBAR" | grep -c -e '^--preview=' -e '^--preview-window=' | tr -d ' ')"
has "...and ctrl-v opens the modal instead" \
    "--bind=ctrl-v:execute-silent($SELF --act preview {1} {3})" "$SIDEBAR"

POPUP=$(dumpargs "$ROOT/fzf-popup" 'TA_MODE=popup')
ok "the popup list still gets its preview" 1 \
   "$(printf '%s\n' "$POPUP" | grep -c '^--preview=' | tr -d ' ')"
has "...beside the list, as before"        "--preview-window=right,55%,border-left,wrap" "$POPUP"
has "...where ctrl-v is fzf's own toggle"  "--bind=ctrl-v:toggle-preview" "$POPUP"
# A right click on a row: the sidebar draws tmux's menu for the row under the cursor; a popup cannot show one, so there it opens the ? window like the key does.
has "the sidebar's right click draws the menu of the clicked row" "--bind=right-click:execute-silent($SELF --menu {1} {3} {4} {5} {2})" "$SIDEBAR"
has "the popup's right click opens the ? window" "--bind=right-click:execute($SELF --act keys {1} {3} {4} {5})+abort" "$POPUP"
has "the sidebar binds the new-lead key to the verb" "--bind=ctrl-z:execute-silent($SELF --act lead {1} {3} {4} {5})" "$SIDEBAR"
# ctrl-a in the popup closes the list after the shell window is made; in the sidebar the list stays. Whole-line matches, so the sidebar's line cannot satisfy the popup check and the other way round.
SHELLBIND="--bind=ctrl-a:execute-silent($SELF --act shell {1} {3} {4} {5})"
printf '%s\n' "$POPUP" | grep -x -F -q -e "$SHELLBIND+abort"
ok "the popup's ctrl-a closes the list" 0 "$?"
printf '%s\n' "$SIDEBAR" | grep -x -F -q -e "$SHELLBIND"
ok "...the sidebar's ctrl-a is the same binding without the abort" 0 "$?"

# THE TABLE AND THE BINDINGS CANNOT DRIFT, and this is the only honest place to
# say so: every key comes out of the config now, so what is bound is whatever
# fzf was handed above — never what the source of dash() looks like. Both shapes
# are checked, because the popup builds its own set. The exceptions are the ones
# they always were: the two that are listed and cannot be run from the ? window
# (ctrl-q arrives through --expect, esc through the abort binding), and the
# aliases nobody needs a row for — start and resize are fzf hooks rather than
# keys, double-click is enter, f2 is the rename key.
binds_of() {  # <argv dump> -> the key of every --bind, one per line
  printf '%s\n' "$1" | sed -n 's/^--bind=\([^:]*\):.*/\1/p' |
    grep -v -e '^start$' -e '^resize$' -e '^double-click$' -e '^f2$' | sort -u
}
# read, not `for k in $BOUND`: two of these keys are $ and ?, and an unquoted ?
# is a glob that would match any one-character file next to the suite.
drift() {  # <where> <bound keys>
  local where=$1 bound=$2 k
  while IFS= read -r k; do
    [ -n "$k" ] || continue
    case "$TABLE" in *"$k"*) pass=$((pass+1)); printf '  ok   %s: %s is bound and listed\n' "$where" "$k" ;;
      *) fail=$((fail+1)); printf '  FAIL %s: %s is bound and has no row in keys_table\n' "$where" "$k" ;;
    esac
  done <<EOF
$bound
EOF
  while IFS= read -r k; do
    case $k in ''|ctrl-q|esc) continue ;; esac
    case "$bound" in *"$k"*) pass=$((pass+1)); printf '  ok   %s: %s is listed and bound\n' "$where" "$k" ;;
      *) fail=$((fail+1)); printf '  FAIL %s: %s has a row in keys_table and nothing is bound to it\n' "$where" "$k" ;;
    esac
  done <<EOF
$TABLE
EOF
}
drift sidebar "$(binds_of "$SIDEBAR")"
drift popup   "$(binds_of "$POPUP")"

# ---------------------------------------------------------------------------
t "7. every key comes out of the config"
# ---------------------------------------------------------------------------
# A key moved in the config is the key fzf is handed and the key the ? window
# lists — one answer, arrived at once, in both places. The config also holds a key of a verb that is gone (borrow): it is ignored, neither an error nor bound.
KCFG="$ROOT/keys-good.toml"
cat >"$KCFG" <<'YEOF'
[keys]
closed = "ctrl-o"
borrow = "ctrl-y"
YEOF
KDUMP=$(dumpargs "$ROOT/fzf-keys" "TA_CONFIG='$KCFG'")
has "a configured key is the one fzf binds" \
    "--bind=ctrl-o:execute-silent($SELF --act closed {1})" "$KDUMP"
hasnt "a borrow key left in the config binds nothing" "act borrow" "$KDUMP"
ok "closed on ctrl-o leaves ctrl-o bound once" 1 "$(printf '%s\n' "$KDUMP" | /usr/bin/grep -c '^--bind=ctrl-o:' | tr -d ' ')"
has "...and --keys says the order verb is unbound" "# keys.order: ctrl-o is taken already — order is unbound" \
    "$(env TMUX="$TMUXV" TA_CONFIG="$KCFG" bash "$TA" --keys)"
KT=$(env TMUX="$TMUXV" TA_CONFIG="$KCFG" bash "$TA" --keys)
has "...and --keys says the same"     "ctrl-o${TAB}:closed" "$KT"
hasnt "...and lists no borrow"        "borrow" "$KT"

# A NEW DEFAULT NEVER TAKES A KEY SOMEBODY CONFIGURED: dir and order come after quit in the defaults, so a config that gives their key to quit keeps it there.
for QK in ctrl-d ctrl-o; do
  printf '[keys]\nquit = "%s"\n' "$QK" >"$ROOT/keys-quit.toml"
  KQ=$(env TMUX="$TMUXV" TA_CONFIG="$ROOT/keys-quit.toml" bash "$TA" --keys); KQRC=$?
  ok "quit = $QK: --keys succeeded and printed" 1 "$([ "$KQRC" = 0 ] && [ -n "$KQ" ] && echo 1 || echo 0)"
  has "quit = $QK: $QK is the quit key" "$QK${TAB}:quit" "$KQ"
  case $QK in ctrl-d) V=dir ;; *) V=order ;; esac
  has "quit = $QK: --keys says $V is unbound" "# keys.$V: $QK is taken already — $V is unbound" "$KQ"
  hasnt "quit = $QK: $V has no line" "${TAB}$V${TAB}" "$KQ"
  hasnt "quit = $QK: $V has no line either as :$V" "${TAB}:$V${TAB}" "$KQ"
done

# A KEY FZF DOES NOT KNOW WOULD STOP IT STARTING, so it never reaches fzf: the
# default is kept and the reason is said out loud.
BCFG="$ROOT/keys-bogus.toml"
printf '[keys]\nclosed = "bogus"\n' >"$BCFG"
BDUMP=$(dumpargs "$ROOT/fzf-bogus" "TA_CONFIG='$BCFG'")
has "an unusable key falls back to the default" \
    "--bind=ctrl-y:execute-silent($SELF --act closed {1})" "$BDUMP"
ok  "...and nothing is bound to the name itself" 0 \
    "$(printf '%s\n' "$BDUMP" | grep -c '^--bind=bogus:' | tr -d ' ')"
has "...and --keys says why" \
    "# keys.closed: 'bogus' is not a key fzf knows — using ctrl-y" \
    "$(env TMUX="$TMUXV" TA_CONFIG="$BCFG" bash "$TA" --keys)"

# THE SHELL KEY MOVED: ctrl-a is its default, and a config that gives it alt-s leaves ctrl-a bound to nothing.
SCFG="$ROOT/keys-shell.toml"
printf '[keys]\nshell = "alt-s"\n' >"$SCFG"
SDUMP=$(dumpargs "$ROOT/fzf-shell" "TA_CONFIG='$SCFG'")
has "shell: alt-s binds alt-s to a shell window" \
    "--bind=alt-s:execute-silent($SELF --act shell {1} {3} {4} {5})" "$SDUMP"
ok  "...and nothing is bound to ctrl-a" 0 \
    "$(printf '%s\n' "$SDUMP" | grep -c '^--bind=ctrl-a:' | tr -d ' ')"
has "...and --keys lists alt-s for shell" "alt-s${TAB}shell" \
    "$(env TMUX="$TMUXV" TA_CONFIG="$SCFG" bash "$TA" --keys)"
has "the default binds ctrl-a" "--bind=ctrl-a:execute-silent($SELF --act shell {1} {3} {4} {5})" \
    "$(dumpargs "$ROOT/fzf-shell0" "TA_CONFIG='$ROOT/none.toml'")"

# TWO VERBS ON ONE KEY IS ONE VERB GONE — fzf keeps the last --bind silently, so
# the collision is settled here instead: the verb that owns the key by the
# table's order keeps it, and the late one goes back to its own default.
CCFG="$ROOT/keys-clash.toml"
printf '[keys]\nsend = "ctrl-g"\n' >"$CCFG"
CDUMP=$(dumpargs "$ROOT/fzf-clash" "TA_CONFIG='$CCFG'")
has "the verb that had the key keeps it" \
    "--bind=ctrl-g:execute-silent($SELF --act goto {1} {3} {4} {5} {2})" "$CDUMP"
has "...and the one that asked for it stays on its default" \
    "--bind=ctrl-e:execute-silent($SELF --act send {1})" "$CDUMP"
ok  "...so the key is bound exactly once" 1 \
    "$(printf '%s\n' "$CDUMP" | grep -c '^--bind=ctrl-g:' | tr -d ' ')"
has "...and --keys says which" \
    "# keys.send: ctrl-g is taken already — using ctrl-e" \
    "$(env TMUX="$TMUXV" TA_CONFIG="$CCFG" bash "$TA" --keys)"

# ---------------------------------------------------------------------------
t "8. the dialogs draw — fzf paints on stderr, and nothing may silence it"
# ---------------------------------------------------------------------------
# On fzf 0.52 the UI goes to fd 2; an fzf run with 2>/dev/null is a blank modal
# that still takes keys. The account picker was exactly that for a whole
# session. Two guards: a static scan of every fzf call, and the picker itself
# rendered in a pane and read back.
ok "no fzf dialog throws its stderr away" "" \
   "$(awk 'FNR==1 {s=0}
           /\| *fzf |^[[:space:]]*fzf --/{s=FNR}
           s && FNR-s<8 && /2>\/dev\/null\)/ {print FILENAME":"FNR; s=0}' \
        "$TA" "$HERE"/../lib/tagents/*.sh)"
PWIN=$(tm new-window -d -t tatest-work: -P -F '#{pane_id}' -c "$REPO" \
         "exec bash --noprofile --norc" 2>/dev/null)
sleep 0.4
tm send-keys -t "$PWIN" "clear; env TA_CONFIG='$CFG' '$TA' --ask-profile pick '$REPO' tatest-dash" Enter
i=0; while [ "$i" -lt 40 ]; do
  case "$(tm capture-pane -p -t "$PWIN" 2>/dev/null)" in *"account>"*) break ;; esac
  sleep 0.1; i=$((i+1))
done
SCREEN=$(tm capture-pane -p -t "$PWIN" 2>/dev/null)
has "the account picker has its prompt on screen"  "account>"           "$SCREEN"
has "...and the profile rows"                       "default (~/.claude)" "$SCREEN"
has "...and its header"                             "start a new agent"   "$SCREEN"
tm send-keys -t "$PWIN" Escape 2>/dev/null; sleep 0.3
tm kill-window -t "$PWIN" 2>/dev/null

# ---------------------------------------------------------------------------
t "9. a wrong config is on the dashboard, and in the status bar"
# ---------------------------------------------------------------------------
# The reported bug: a profile whose config_dir is not on this machine, and a
# dashboard that looked fine while the agent it started was logged out. The
# list is drawn for real in a pane — popup mode, so it claims no sidebar and esc
# closes it — and read back. A session of its own, 220 columns wide: popup mode
# gives 55% of the pane to the preview, and at 80 columns the header is
# truncated to ".." before the item under test. Sized by hand, because with the
# keeper client attached on an 80x24 pty, window-size=latest makes every new
# window 80 wide whatever -x asks for. Last, so the list it draws disturbs
# nothing above.
BROKEN="$ROOT/config-broken.toml"
cat >"$BROKEN" <<EOF
[claude.profiles.personal]
config_dir = "$ROOT/claude-nowhere"

[claude.profiles.work]
EOF
tm new-session -d -s tatest-cfg -x 220 -y 50 -c "$REPO" "exec bash --noprofile --norc" 2>/dev/null
tm set -w -t tatest-cfg: window-size manual 2>/dev/null
tm resize-window -t tatest-cfg: -x 220 -y 50 2>/dev/null
CWIN=$(tm display -p -t tatest-cfg: '#{pane_id}' 2>/dev/null)
sleep 0.4
tm send-keys -t "$CWIN" "clear; env TA_CONFIG='$BROKEN' TA_MODE=popup '$TA'" Enter
i=0; while [ "$i" -lt 60 ]; do
  case "$(tm capture-pane -p -t "$CWIN" 2>/dev/null)" in *"agents>"*) break ;; esac
  sleep 0.1; i=$((i+1))
done
SCREEN=$(tm capture-pane -p -t "$CWIN" 2>/dev/null)
has "the header says how many problems, and where to look" \
    "config: 1 problem (tagents --check)" "$SCREEN"
tm send-keys -t "$CWIN" Escape 2>/dev/null; sleep 0.3
tm kill-session -t tatest-cfg 2>/dev/null
has   "the status bar carries it too" "cfg!1" \
      "$(env TMUX="$TMUXV" TA_CONFIG="$BROKEN" bash "$TA" --counts 2>/dev/null)"
hasnt "...and says nothing for the good one" "cfg!" "$(run --counts 2>/dev/null)"
hasnt "...nor does the header"               "config:" "$(run --header 100 'open here' 'ctrl-q quit')"

# The count the bar shows is remembered against the config's own mtime rather
# than recomputed on every tick, so two things have to hold: a second call
# agrees with the first, and fixing the file clears the marker at once instead
# of when a timer allows.
has "a second call agrees with the first" "cfg!1" \
    "$(env TMUX="$TMUXV" TA_CONFIG="$BROKEN" bash "$TA" --counts 2>/dev/null)"
mkdir -p "$ROOT/claude-nowhere"; : >"$ROOT/claude-nowhere/.claude.json"
sleep 1   # mtime is the key and it is kept in seconds
cat >"$BROKEN" <<EOF
[claude.profiles.personal]
config_dir = "$ROOT/claude-nowhere"

[claude.profiles.work]
EOF
hasnt "fixing the config clears it on the next call" "cfg!" \
      "$(env TMUX="$TMUXV" TA_CONFIG="$BROKEN" bash "$TA" --counts 2>/dev/null)"
# And a problem fixed WITHOUT touching the config — the directory appearing —
# is picked up when the verdict ages out, which TA_CFG_CHECK_EVERY=0 forces.
rm -rf "$ROOT/claude-nowhere"
has "a problem that returns is seen again once the verdict ages out" "cfg!1" \
    "$(env TMUX="$TMUXV" TA_CONFIG="$BROKEN" TA_CFG_CHECK_EVERY=0 bash "$TA" --counts 2>/dev/null)"

# ---------------------------------------------------------------------------
t "10. the order — groups keep their place, rows follow when you last typed"
# ---------------------------------------------------------------------------
# WHAT THIS IS FOR. The list used to be sorted by state: a project climbed to the
# top the moment one of its agents blocked and dropped back when you answered it,
# and inside a project a row jumped as its agent went working → idle → working.
# Nothing you can read that way stays where you left it. The order is now the
# name for groups (the tmux sessions) and "when did I last type into it" for rows — the one clock
# that does not move during a turn.
mkdir -p "$STATE/prompt"
said() { printf '%s\n' "$(( $(date +%s) - $2 ))" >"$STATE/prompt/${1#%}"; }

# A second project, in a session whose name sorts AFTER the first's — the point of the checks
# below is that nothing it does moves it off that place.
REPO2="$ROOT/repo-z"; mkdir -p "$REPO2/.git"
# ...and a third with nothing but a closed agent in it: a row with no window is in the last group.
REPO3="$ROOT/repo-aaa"; mkdir -p "$REPO3/.git"
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
  "$(date +%s)" done sid-cold "$REPO3" "" "over" "$LOGIN" >"$STATE/8010.tsv"
said %8010 45

agent() {  # <dir> [session] — a live claude in its own window, in a session of its own when one is named
  if [ -n "${2:-}" ]; then
    tm new-session -d -s "$2" -P -F '#{pane_id}' -c "$1" "exec '$BIN/claude' 600" 2>/dev/null
  else
    tm new-window -d -t tatest-work: -P -F '#{pane_id}' -c "$1" \
      "exec '$BIN/claude' 600" 2>/dev/null
  fi
}
live() {  # <pane> <state> <sid> <dir>
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$(date +%s)" "$2" "$3" "$4" "" "on it" "$LOGIN" >"$STATE/${1#%}.tsv"
}
A2=$(agent "$REPO")
B=$(agent "$REPO2" tatest-zeta)
live "$A2" working sid-live2 "$REPO"
live "$B"  working sid-liveZ "$REPO2"
# A is the live agent of section 0, and is the older conversation of the two.
said "$A"  600
said "$A2"  60
said "$B"   60
said %8001  90
said %8002 300
said %8003 900
said %8004  30
sleep 0.3
# The dimmed row of the session's other window (no chat in it), drawn below the chats of its group.
WROW=$(tm display -p -t tatest-work:0 '#{window_id}')

groups() { rows_at 140 | awk -F'\t' 'index($2, "\342\226\276") > 0 { split($2, a, " "); print a[2] }' | tr '\n' ' '; }
order()  { rows_at 140 | awk -F'\t' 'index($2, "\342\226\276") == 0 { print $1 }' | tr '\n' ' '; }
ok "groups sort by name, and the one with no window is last" \
   "tatest-dash tatest-work tatest-zeta no " "$(groups)"
ok "inside a group the newest conversation is on top, the window row below it, and the closed ones are the last group" \
   "$DWIN $A2 $A $WROW %8004 %8010 %8001 %8002 %8003 " \
   "$(order | sed "s/$B //")"

# THE CHECK THIS EXISTS FOR. Everything above moved only because a timestamp
# said so; here nothing moves at all, because a state change is not one.
live "$B" blocked sid-liveZ "$REPO2"
ok "a blocked agent does not drag its group up the list" \
   "tatest-dash tatest-work tatest-zeta no " "$(groups)"
live "$A" blocked sid-live "$REPO"
ok "...nor its own row up its group" \
   "$DWIN $A2 $A $WROW %8004 %8010 %8001 %8002 %8003 " "$(order | sed "s/$B //")"
live "$A" working sid-live "$REPO"

# ...and typing into it IS one: the only thing that reorders the list is you.
said "$A" 1
ok "answering it puts it on top, where you just left off" \
   "$DWIN $A $A2 $WROW %8004 %8010 %8001 %8002 %8003 " "$(order | sed "s/$B //")"
said "$A" 600

# The header is a stand-in for the row under it, which is now the newest one
# rather than the most urgent — enter on a header and enter on its first row
# must still mean the same agent.
ok "the header carries the pane id of the row below it" "$A2" \
   "$(rows_at 140 | awk -F'\t' 'index($2, "\342\226\276") > 0 { split($2, a, " "); if (a[2] == "tatest-work") { print $1; exit } }')"


# ---------------------------------------------------------------------------
t "10a. the window on screen is marked"
# ---------------------------------------------------------------------------
# The red pointer is fzf's cursor and goes wherever you browse, so it cannot say which session is open. The mark is a ▸ in the slot of the dash the tree draws, on the row of every chat (and every dimmed window) whose window the viewport shows: the global option @tagents_viewport_window, which the cockpit keeps and unsets when it ends.
MK=$(printf '\342\226\270')
HDR=$(printf '\342\226\276')
marked() { rows_at 140 "$@" | awk -F'\t' -v m="$MK" -v h="$HDR" 'index($2, h) == 0 && index($2, m) > 0 { print $1 }' | sort | tr '\n' ' '; }
rawlist() { env TMUX="$TMUXV" TA_COLS=140 "$@" bash "$TA" --list; }
W_A=$(where "$A"); W_A2=$(where "$A2")
tm set -gu @tagents_viewport_window
UNMARKED=$(rows_at 140); ru=$?
# list() ends with the status of collect, which is 1 when the last probe finds nothing, with or without a mark; so "produced" means rows came out and both runs ended alike, not that the status is 0.
ok "the unmarked list has rows" 1 "$([ "$(printf '%s\n' "$UNMARKED" | wc -l | tr -d ' ')" -gt 5 ] && echo 1 || echo 0)"
ok "with the option unset no row is marked" "" "$(marked)"
tm set -g @tagents_viewport_window "$W_A2"
ok "the chat row of the window on screen is marked, and no other row" "$A2 " "$(marked)"
ok "a header is never marked" 0 \
   "$(rows_at 140 | awk -F'\t' -v m="$MK" -v h="$HDR" 'index($2, h) > 0 && index($2, m) > 0' | wc -l | tr -d ' ')"
ok "flat mode marks the same row" "$A2 " "$(marked TA_FLAT=1)"

# THE MARK TAKES THE SLOT OF THE DASH, so nothing moves: put the dash back and the list is byte for byte what it was.
MARKED=$(rows_at 140); rm=$?
ok "the marked list has rows and ended with the same status" "$ru" "$rm"
ok "the marked list differs from the unmarked one" 1 "$([ "$MARKED" != "$UNMARKED" ] && echo 1 || echo 0)"
# (the age column is a clock, so two runs a second apart differ in it: it is masked on both sides)
ok "a marked row is as wide as it was, and nothing else changed" \
   "$(printf '%s\n' "$UNMARKED" | sed 's/[0-9]*:[0-9][0-9]/T/g')" "$(printf '%s\n' "$MARKED" | sed "s/$MK/─/" | sed 's/[0-9]*:[0-9][0-9]/T/g')"
# ...and in flat mode, where the dash is a space and the mark takes the place of that.
tm set -gu @tagents_viewport_window
UNMARKED_F=$(rows_at 140 TA_FLAT=1)
tm set -g @tagents_viewport_window "$W_A2"
MARKED_F=$(rows_at 140 TA_FLAT=1)
ok "flat mode: the unmarked list has rows" 1 "$([ "$(printf '%s\n' "$UNMARKED_F" | wc -l | tr -d ' ')" -gt 5 ] && echo 1 || echo 0)"
ok "flat mode: a marked row is as wide as it was, and nothing else changed" \
   "$(printf '%s\n' "$UNMARKED_F" | sed 's/[0-9]*:[0-9][0-9]/T/g')" "$(printf '%s\n' "$MARKED_F" | sed "s/$MK/ /" | sed 's/[0-9]*:[0-9][0-9]/T/g')"
tm set -gu @tagents_viewport_window
TL0=$(env TMUX="$TMUXV" TA_COLS=140 TA_TALLY=1 bash "$TA" --list); r0=$?
tm set -g @tagents_viewport_window "$W_A2"
TL1=$(env TMUX="$TMUXV" TA_COLS=140 TA_TALLY=1 bash "$TA" --list); r1=$?
ok "both tally runs ended with the same status" "$r0" "$r1"
ok "the tally is not empty" 1 "$([ -n "$TL0" ] && echo 1 || echo 0)"
ok "the tally is the same with the mark and without it" "$TL0" "$TL1"

# WITH COLOUR LEFT IN the marked row starts bold, and bold comes back after every reset inside it, so the whole row is bold and the others are not.
RAWL=$(rawlist); rr=$?
ok "the raw list has rows" 1 "$([ "$(printf '%s\n' "$RAWL" | wc -l | tr -d ' ')" -gt 5 ] && echo 1 || echo 0)"
RAW=$(printf '%s\n' "$RAWL" | awk -F'\t' -v p="$A2" -v h="$HDR" '$1 == p && index($2, h) == 0 { print $2; exit }')
has "the marked row has a coloured mark and then bold" "$MK$(printf '\033[0m') $(printf '\033[1m')" "$RAW"
ok "bold follows every reset inside the body of the marked row (the mark's own reset is followed by the space)" "ok" \
   "$(printf '%s' "$RAW" | awk -v m="$MK" '{ b = substr($0, index($0, m)); r = gsub(/\033\[0m/, "&", b); k = gsub(/\033\[0m\033\[1m/, "&", b); print (r == k + 2) ? "ok" : r " resets, " k " followed by bold" }')"
hasnt "a row that is not marked has no bold in it" "$(printf '\033[1m')" \
      "$(printf '%s\n' "$RAWL" | awk -F'\t' -v p="$A" -v h="$HDR" '$1 == p && index($2, h) == 0 { print $2; exit }')"

# ANOTHER CHAT IN THE SAME WINDOW is on screen too, and so is a dimmed window.
C2=$(tm split-window -d -t "$A2" -P -F '#{pane_id}' -c "$REPO" "exec '$BIN/claude' 600" 2>/dev/null)
live "$C2" working sid-live3 "$REPO"; said "$C2" 120
sleep 0.3
ok "a window holding two chats marks both" "$(printf '%s\n' "$A2" "$C2" | sort | tr '\n' ' ')" "$(marked)"
tm set -g @tagents_viewport_window "$WROW"
ok "a dimmed window on screen is marked" "$WROW " "$(marked)"
tm set -g @tagents_viewport_window "$W_A2"

# A CHILD HANGS UNDER ITS PARENT and is not on screen because the parent is.
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
  "$(date +%s)" working sid-kid "$REPO" "" "kid" "" "$$" "" "" "${A2#%}" sid-live2 >"$STATE/s-kid.tsv"
said %s-kid 30
ok "a child row is listed" 1 "$(rows_at 140 | awk -F'\t' '$1 == "%s-kid"' | wc -l | tr -d ' ')"
ok "...and it is not marked: its parent is, and the pair of chats of the window stays as it was" "$(printf '%s\n' "$A2" "$C2" | sort | tr '\n' ' ')" "$(marked)"
ok "...in flat mode neither" "$(printf '%s\n' "$A2" "$C2" | sort | tr '\n' ' ')" "$(marked TA_FLAT=1)"
rm -f "$STATE/s-kid.tsv" "$STATE/prompt/s-kid"

# THE MARK STAYS ON THE SAME CHAT when the group is reordered under it.
tm kill-pane -t "$C2" 2>/dev/null; rm -f "$STATE/${C2#%}.tsv" "$STATE/prompt/${C2#%}"
before=$(order)
said "$A" 1
ok "answering the other chat reorders the group" 1 "$([ "$(order)" != "$before" ] && echo 1 || echo 0)"
ok "...and the mark stays on its chat" "$A2 " "$(marked)"
said "$A" 600
tm set -gu @tagents_viewport_window

# THE MARK COMES FROM THE VIEWPORT'S CLIENT WHEN THERE IS ONE: a list that starts after a window switch and before --follow has written the option must not draw the old window's mark. The keeper client stands for the viewport and is moved to the window of $A2 while the option still holds another window.
VCL=$(tm list-clients -F '#{client_name}' | head -1)
WORK_WAS=$(where "=tatest-work:")
# The follow hooks the list's refresher installed fire on every switch below and, with the viewport's tty set, write the option themselves: the tty is set only once the client has settled, and the option after it.
# A follow of this suite's own program is running: the hooks of a switch start one, and one that is late writes the option under a check. Looks at the command lines that name this tree's tagents and nothing else, so another dashboard on the machine is no business of the suite.
follow_idle() {  # waits, bounded, until none is left
  local k=0 real; real=$(cd "$HERE/.." && pwd -P)/tagents
  /bin/sleep 0.3
  while [ "$k" -lt 100 ] && ps -A -o command= | grep -F -e "$TA" -e "$real" | grep -F -- ' --follow' | grep -qv 'grep'; do k=$((k + 1)); /bin/sleep 0.1; done
}
follow_hooks_off() { tm set-hook -gu 'session-window-changed[43]'; tm set-hook -gu 'client-session-changed[43]'; }   # a slow pass of the refresher puts them back: off again before each switch, so a switch starts no follow that could be late
follow_hooks_off
tm select-window -t "$A2"
tm switch-client -c "$VCL" -t "=tatest-work:"
follow_idle
tm set -g @tagents_viewport_tty "$VCL"
tm set -g @tagents_viewport_window "$W_A"
ok "a stale option: the window the viewport's client shows is the one marked" "$A2 " "$(marked)"
ok "a stale option: ...and in a flat list" "$A2 " "$(marked TA_FLAT=1)"
tm set -gu @tagents_viewport_tty
ok "no viewport client: the option decides" "$A " "$(marked)"
follow_hooks_off
tm switch-client -c "$VCL" -t "=tagents:"
follow_idle
tm set -g @tagents_viewport_tty "$VCL"
tm set -g @tagents_viewport_window "$W_A"
ok "a client on the session tagents is not a viewport: the option decides" "$A " "$(marked)"
tm set -gu @tagents_viewport_tty
tm switch-client -c "$VCL" -t "=tatest-dash:"
tm select-window -t "$WORK_WAS"
tm set -gu @tagents_viewport_window

# ---------------------------------------------------------------------------
t "10c. the order — a switch to the number of the window"
# ---------------------------------------------------------------------------
# The window order is the default and the last message is the switch: sections up to 10 pin the last-message order with the marker file present (ctrl-o flips it), and this one the default, where a row sits at its window's number, a dimmed window at its own, and typing into a chat moves nothing, so the place of an agent can be learned.
gkeys() {  # <group name> [VAR=value ...] — the pane keys of the rows of one group, in the order they are listed
  local g=$1; shift
  rows_at 140 "$@" | awk -F'\t' -v h="$HDR" -v n="$HDR $g" 'index($2, h) > 0 { on = (index($2, n) == 1); next } on { print $1 }' | tr '\n' ' '
}
ONW="$STATE/.order-recent"
: >"$ONW"
ok "fixture: the window of $A is numbered below the window of $A2" 1 \
   "$([ "$(tm display -p -t "$A" '#{window_index}')" -lt "$(tm display -p -t "$A2" '#{window_index}')" ] && echo 1 || echo 0)"
DEF=$(gkeys tatest-work)
rm -f "$ONW"
BYW=$(gkeys tatest-work)
ok "the marker changes the order of the group" 1 "$([ "$DEF" != "$BYW" ] && echo 1 || echo 0)"
ok "marker: rows follow the numbers of their windows, the dimmed one among them" "$WROW $A $A2 " "$BYW"
said "$A" 1
ok "...and answering a chat moves nothing" "$BYW" "$(gkeys tatest-work)"
said "$A" 600
ok "...nor does the group order change" "tatest-dash tatest-work tatest-zeta no " "$(groups)"
: >"$ONW"
ok "...and the marker removed leaves the groups where they were" "tatest-dash tatest-work tatest-zeta no " "$(groups)"
ok "the marker removed: the order is the one from before" "$DEF" "$(gkeys tatest-work)"
rm -f "$ONW"

# A DIMMED WINDOW sits between the chats by its number, and a chat that exits does not move it: window 3 a chat, 5 a dimmed window, 7 a chat.
WM=$(tm new-window -d -t tatest-work:5 -n mid -P -F '#{window_id}' "exec sleep 600" 2>/dev/null)
CX=$(tm new-window -d -t tatest-work:3 -P -F '#{pane_id}' -c "$REPO" "exec '$BIN/claude' 600" 2>/dev/null)
live "$CX" working sid-livecx "$REPO"; said "$CX" 2000
sleep 0.3
K1=$(gkeys tatest-work)
inseq() { case "$1" in *"$2"*"$3"*) echo yes ;; *) echo "$1" ;; esac; }
ok "a dimmed window numbered between two chats sits between them" "yes" "$(inseq "$K1" "$CX " "$WM ")"
tm kill-pane -t "$CX" 2>/dev/null; rm -f "$STATE/${CX#%}.tsv" "$STATE/prompt/${CX#%}"
sleep 0.3
K2=$(gkeys tatest-work)
ok "a chat that exits leaves the dimmed row where it was, relative to the others" "$(printf '%s' "$K1" | sed "s/$CX //")" "$K2"

# CLOSED ROWS stay below every open one and keep their own order (the age), whatever their window is numbered; two chats of a window go by pane index, and a child stays under its parent.
Z1=$(tm new-window -d -t tatest-work:8 -P -F '#{pane_id}' "exec sleep 600" 2>/dev/null)
Z2=$(tm new-window -d -t tatest-work:9 -P -F '#{pane_id}' "exec sleep 600" 2>/dev/null)
live "$Z1" done sid-z1 "$REPO"; said "$Z1" 500
live "$Z2" done sid-z2 "$REPO"; said "$Z2" 100
C2=$(tm split-window -d -t "$A2" -P -F '#{pane_id}' -c "$REPO" "exec '$BIN/claude' 600" 2>/dev/null)
live "$C2" working sid-live3 "$REPO"; said "$C2" 1
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
  "$(date +%s)" working sid-kid "$REPO" "" "kid" "" "$$" "" "" "${A2#%}" sid-live2 >"$STATE/s-kid.tsv"
said %s-kid 3000
sleep 0.3
K3=$(gkeys tatest-work)
ok "two chats of one window go by pane index, a child stays right under its parent" "yes" \
   "$(inseq "$K3" "$A2 %s-kid " "$C2 ")"
rm -f "$STATE/s-kid.tsv" "$STATE/prompt/s-kid"

# FLAT MODE has no groups, so the session has to be in the key or two windows with one number tie: the zeta session's window is still after the work session's.
FL=$(rows_at 140 TA_FLAT=1 | awk -F'\t' -v h="$HDR" 'index($2, h) == 0 { print $1 }' | tr '\n' ' ')
ok "flat mode: windows of different sessions do not tie, the sessions stay together" "yes" \
   "$(inseq "$FL" "$A " "$B ")"

# THE SESSIONS OF THE FLAT LIST COME IN THE ORDER OF THEIR NAMES, and a pane that exits does not shuffle the others: the session is not numbered by the order awk happens to walk its table in. Five sessions, created out of order, so a walk in any order that is not the name order shows.
FLS=""
for fn in d b e a c; do
  FP=$(agent "$REPO" "tatest-fl-$fn")
  live "$FP" working "sid-fl-$fn" "$REPO"; said "$FP" 100
  FLS="$FLS$FP "
done
sleep 0.3
flsess() {  # the sessions of the five panes above, in the order the flat list prints their rows
  rows_at 140 TA_FLAT=1 | awk -F'\t' -v h="$HDR" -v ps="$FLS" 'BEGIN { n = split(ps, a, " "); for (i = 1; i <= n; i++) in_[a[i]] = 1 } index($2, h) == 0 && ($1 in in_) { print $1 }' |
    while read -r k; do sess_of "$k"; done | tr '\n' ' '
}
FLALL=$(flsess)
ok "flat mode, window order: the sessions come in the order of their names" "tatest-fl-a tatest-fl-b tatest-fl-c tatest-fl-d tatest-fl-e " "$FLALL"
tm kill-session -t =tatest-fl-a 2>/dev/null; tm kill-session -t =tatest-fl-c 2>/dev/null
for fp in $FLS; do [ "$(lives "$fp")" = yes ] || rm -f "$STATE/${fp#%}.tsv" "$STATE/prompt/${fp#%}"; done   # the records go with the panes: a closed row has no session to name
sleep 0.3
ok "...and they keep that order when two of them exit" "tatest-fl-b tatest-fl-d tatest-fl-e " "$(flsess)"
for fn in b d e; do tm kill-session -t "=tatest-fl-$fn" 2>/dev/null; done
for fp in $FLS; do rm -f "$STATE/${fp#%}.tsv" "$STATE/prompt/${fp#%}"; done

# THE HEADER STANDS FOR THE FIRST PRINTED ROW in window order too: the lowest window among the open chats and the dimmed windows, not the chat typed into last. A session with an older chat in window 0 and the newest in window 1; and a session whose window 0 is a shell and window 1 a chat.
HDA_1=$(agent "$REPO" tatest-hd-a)
HDA_2=$(tm new-window -d -t =tatest-hd-a: -P -F '#{pane_id}' -c "$REPO2" "exec '$BIN/claude' 600" 2>/dev/null)
live "$HDA_1" working sid-hda1 "$REPO";  said "$HDA_1" 500
live "$HDA_2" working sid-hda2 "$REPO2"; said "$HDA_2" 10
tm new-session -d -s tatest-hd-b -c "$REPO3" "exec sleep 600" 2>/dev/null
HDB_W=$(tm display -p -t =tatest-hd-b: '#{window_id}')
HDB_C=$(tm new-window -d -t =tatest-hd-b: -P -F '#{pane_id}' -c "$REPO" "exec '$BIN/claude' 600" 2>/dev/null)
live "$HDB_C" working sid-hdb "$REPO"; said "$HDB_C" 10
sleep 0.3
hline() {  # <group> [VAR=value ...] — key|state|session id|directory of the header, in the fields a key on it is handed
  local g=$1; shift
  rows_at 140 "$@" | awk -F'\t' -v n="$HDR $g  " 'index($2, n) == 1 { print $1 "|" $3 "|" $4 "|" $5; exit }'
}
fline() {  # <group> [VAR=value ...] — the same fields of the first row printed beneath that header
  local g=$1; shift
  rows_at 140 "$@" | awk -F'\t' -v h="$HDR" -v n="$HDR $g  " 'index($2, n) == 1 { on = 1; next } on && index($2, h) == 0 { print $1 "|" $3 "|" $4 "|" $5; exit }'
}
rm -f "$ONW"
ok "window order: the first row of a session is the chat in its lowest window" "$HDA_1" "$(fline tatest-hd-a | cut -d'|' -f1)"
ok "window order: the header carries the key, state, session id and directory of that row" "$(fline tatest-hd-a)" "$(hline tatest-hd-a)"
ok "...so it is not the chat typed into last, which is in the higher window" 1 "$([ "$(hline tatest-hd-a | cut -d'|' -f1)" != "$HDA_2" ] && echo 1 || echo 0)"
ok "ctrl-n on that header takes the directory of the first printed row" "$REPO" "$(hline tatest-hd-a | cut -d'|' -f4)"
ok "window order: a dimmed window printed first is what its header carries, with state none and no session id" "$HDB_W|none||$REPO3" "$(hline tatest-hd-b)"
ok "...the same fields as the row beneath it" "$(fline tatest-hd-b)" "$(hline tatest-hd-b)"
: >"$ONW"
ok "the default order: the header carries the chat typed into last" "$HDA_2|working|sid-hda2|$REPO2" "$(hline tatest-hd-a)"
ok "...and a chat before a dimmed window of its session" "$HDB_C|working|sid-hdb|$REPO" "$(hline tatest-hd-b)"
rm -f "$ONW"
tm kill-session -t =tatest-hd-a 2>/dev/null; tm kill-session -t =tatest-hd-b 2>/dev/null
rm -f "$STATE/${HDA_1#%}.tsv" "$STATE/${HDA_2#%}.tsv" "$STATE/${HDB_C#%}.tsv" "$STATE"/prompt/"${HDA_1#%}" "$STATE"/prompt/"${HDA_2#%}" "$STATE"/prompt/"${HDB_C#%}"

# ROWS WITH NO WINDOW (headless, running) tie at the end of their group and do not trade places when one of them is answered.
hl() {  # <key> <label>
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$(date +%s)" working "sid-$1" "$REPO" "" "hl" "" "$$" "" "$2" >"$STATE/$1.tsv"
}
hl s-h1 one; hl s-h2 two
said %s-h1 300; said %s-h2 400
NW0=$(gkeys no)
said %s-h2 1
ok "rows of the no-window group keep their order when one gets a new prompt" "$NW0" "$(gkeys no)"
: >"$ONW"
ok "...which the last-message order does not" "no" "$([ "$(gkeys no)" = "$NW0" ] && echo yes || echo no)"
rm -f "$STATE/s-h1.tsv" "$STATE/s-h2.tsv" "$STATE/prompt/s-h1" "$STATE/prompt/s-h2"

# THE KEY. ctrl-o is in the table; :order flips the marker from the ? window and rings the list.
OST="$ROOT/order-state"; mkdir -p "$OST"
env TMUX="$TMUXV" TA_STATE_DIR="$OST" bash "$TA" --toggle-order >/dev/null 2>&1; rt=$?
ok "--toggle-order exits 0" 0 "$rt"
ok "...and creates the marker" yes "$([ -e "$OST/.order-recent" ] && echo yes || echo no)"
env TMUX="$TMUXV" TA_STATE_DIR="$OST" bash "$TA" --toggle-order >/dev/null 2>&1; rt=$?
ok "...a second run exits 0" 0 "$rt"
ok "...and removes it" no "$([ -e "$OST/.order-recent" ] && echo yes || echo no)"
KT=$(run --keys); rk=$?
ok "the key table was printed" 1 "$([ -n "$KT" ] && echo 1 || echo 0)"
has "ctrl-o is in the ? window: rows by your last message, or back in window order" "ctrl-o	:order	rows by your last message, or back in window order" "$KT"

# PICKING :order IN THE ? WINDOW flips the marker and rings the list: the curl of CURLBIN records the request, and the pick is made with fzf's --filter as for :preview above.
pick_order() {
  env TMUX="$TMUXV" PATH="$CURLBIN:$PATH" TA_STATE_DIR="$OST" TA_MODE=popup FZF_DEFAULT_OPTS="--exact --filter='back in window'" \
    bash "$TA" --ask-keys 4242 "$A" working sid-live "$REPO" >/dev/null 2>&1
}
: >"$ROOT/curl.log"
pick_order
ok "picking :order in the ? window creates the marker" yes "$([ -e "$OST/.order-recent" ] && echo yes || echo no)"
has "...and rings the list" "reload-sync(" "$(cat "$ROOT/curl.log" 2>/dev/null)"
pick_order
ok "picking it again removes the marker" no "$([ -e "$OST/.order-recent" ] && echo yes || echo no)"

# PICKING dir IN THE ? WINDOW asks for a directory on the popup's own terminal, saves it for the session of the row and rings the list.
DSESS=$(tm display-message -p -t "$A" '#{session_name}')
DDIR="$ROOT/dir-saved"; mkdir -p "$DDIR"
: >"$ROOT/curl.log"; rm -f "$OST/session-dirs.tsv"
printf '%s\n' "$DDIR" | env TMUX="$TMUXV" PATH="$CURLBIN:$PATH" TA_STATE_DIR="$OST" TA_MODE=popup FZF_DEFAULT_OPTS="--exact --filter=directory" \
  bash "$TA" --ask-keys 4242 "$A" working sid-live "$REPO" >/dev/null 2>&1
ok "picking dir in the ? window saves the directory for the session of the row" "$(printf '%s\t%s' "$DSESS" "$DDIR")" "$(cat "$OST/session-dirs.tsv" 2>/dev/null)"
has "...and rings the list" "reload-sync(" "$(cat "$ROOT/curl.log" 2>/dev/null)"
has "the ? window lists ctrl-d" "ctrl-d	dir	the directory new agents of this session start in" "$KT"
rm -f "$OST/session-dirs.tsv"

: >"$ONW"
tm kill-pane -t "$C2" 2>/dev/null; tm kill-window -t "$Z1" 2>/dev/null; tm kill-window -t "$Z2" 2>/dev/null
tm kill-window -t "$WM" 2>/dev/null
rm -f "$STATE/${C2#%}.tsv" "$STATE/${Z1#%}.tsv" "$STATE/${Z2#%}.tsv" "$STATE"/prompt/"${C2#%}" "$STATE"/prompt/"${Z1#%}" "$STATE"/prompt/"${Z2#%}"
# ---------------------------------------------------------------------------
t "10b. the age column is time since YOUR last message"
# ---------------------------------------------------------------------------
# The record is rewritten on every tool call, so an age taken from it read 0:00
# for every working agent — useless for the one question it is asked: how long
# since I last said anything, i.e. how much of the one-hour prompt cache is left.
live "$A2" working sid-live2 "$REPO"     # record timestamp: now
# The age is taken against `date +%s` in the list's own awk, which a test cannot set,
# so a second that ticks between the setup and the render makes it 30:01 (it did, in
# two gate runs). The clock is read before the setup and after the render, and the age
# may be any whole second of 30:00 up to the seconds those two reads are apart: what
# is pinned is still the thirty minutes since the prompt, and never the record's time.
T0=$(date +%s)
said "$A2" 1800                          # ...but the last prompt was 30m ago
row=$(row_of "$A2" "$(rows_at 140)")
T1=$(date +%s)
want=" 30:00  "
for s in $(seq 0 $(( T1 - T0 ))); do
  d=$(( 1800 + s )); w=$(printf ' %d:%02d  ' $(( d / 60 )) $(( d % 60 )))
  case $row in *"$w"*) want=$w; break ;; esac
done
has "a working agent says how long its turn has been running (30:00, plus the seconds the clock moved on the way)" "$want" "$row"
said "$A2" 3660
has "past the hour it reads in hours, which is the cache gone" " 1h01  " \
    "$(row_of "$A2" "$(rows_at 140)")"
# A session recorded before the hook ever wrote one of these files has nothing
# but its event time, and must still render an age rather than 1970.
rm -f "$STATE/prompt/${A2#%}"
hasnt "a session with no prompt file yet does not fall back to the epoch" "h" \
      "$(row_of "$A2" "$(rows_at 140)" | sed 's/[^0-9h:].*//')"

# ---------------------------------------------------------------------------------------------------------------------------------
# A COLLAPSED LIST: below 34 columns the rows are a mark, the state glyph and the title, nothing else, and every one fits the pane
# fzf shows cols - 3 columns of a line (a 2-column gutter and one spare), and a longer one is cut to "··", so that is the budget.
# ---------------------------------------------------------------------------------------------------------------------------------
for cw in 12 20 24; do
  CR=$(rows_at "$cw")
  worst=$(printf '%s\n' "$CR" | awk -F'\t' 'NF > 1 { print $2 }' | perl -CS -ne 'chomp; my $l = length($_); print "$l\n"' | sort -n | tail -1)
  [ -n "$worst" ] && [ "$worst" -le $((cw - 3)) ]; fits=$?
  ok "at $cw columns every row fits the $((cw - 3)) that fzf shows (widest: ${worst:-none})" 0 "$fits"
  hasnt "at $cw columns no row carries a tree glyph" "├" "$CR"
  hasnt "at $cw columns no row carries a tree glyph (corner)" "└" "$CR"
  rowA=$(row_of "$A2" "$CR")
  has "at $cw columns a row still shows the session name" "repo" "$rowA"
  hasnt "at $cw columns no dash stands in the mark column" "─" "$rowA"
done
# At 12 columns the group name is longer than the room it has, and the header is no wider than a row: the marker and the cut name, nothing after it.
ok "a compact group header is cut with its name and nothing after it" "▾ tatest…" "$(rows_at 12 | awk -F'\t' 'index($2, "▾") == 1 && index($2, "tatest") { print $2; exit }' | sed 's/ *$//')"
# A nested child is one column further in than its parent, a window on screen keeps its ▸, and 33 columns is compact while 34 is not.
tm set -g @tagents_viewport_window "$W_A2"
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
  "$(date +%s)" working sid-kid "$REPO" "" "kid" "" "$$" "" "" "${A2#%}" sid-live2 >"$STATE/s-kid.tsv"
said %s-kid 30
CK=$(rows_at 20 TA_MARKS=1)
indent() { printf '%s' "$1" | awk '{ match($0, /^ */); print RLENGTH }'; }
ok "a compact child is indented two columns, mark slot and one more" 2 "$(indent "$(row_of %s-kid "$CK")")"
ok "...and a compact row that is not marked is indented by its mark slot alone" 1 "$(indent "$(row_of "$B" "$CK")")"
has "the window on screen keeps its mark in a compact list" "$MK" "$(row_of "$A2" "$CK")"
ok "...and the marked row still fits the 17 columns" 1 "$(printf '%s' "$(row_of "$A2" "$CK")" | perl -CS -ne 'print((length($_) <= 17) ? 1 : 0)')"
ok "the child row fits too" 1 "$(printf '%s' "$(row_of %s-kid "$CK")" | perl -CS -ne 'print((length($_) <= 17) ? 1 : 0)')"
hasnt "33 columns is compact: no tree glyph" "├" "$(rows_at 33)"
has "34 columns is not: the tree is drawn" "├" "$(rows_at 34)"
rm -f "$STATE/s-kid.tsv" "$STATE/prompt/s-kid"
# THE RESIZE SCRIPT: the dashboard writes it, and one header per band of widths, when it starts. A fzf that quits at once is enough to start it; the script is then run the way the resize bind runs it, with the width in FZF_COLUMNS.
RZ="$ROOT/rz-state"; RZBIN="$ROOT/rz-bin"; mkdir -p "$RZ" "$RZBIN"
printf '#!/bin/sh\nexit 130\n' >"$RZBIN/fzf"; chmod +x "$RZBIN/fzf"
env TMUX="$TMUXV" PATH="$RZBIN:$PATH" TA_STATE_DIR="$RZ" TA_COLS=80 bash "$TA" >/dev/null 2>&1
ok "the dashboard wrote its resize script under a fixed name" yes "$([ -s "$RZ/.resize.dash0.sh" ] && echo yes || echo no)"
RH40=$(env FZF_COLUMNS=40 sh "$RZ/.resize.dash0.sh")
ok "at 40 columns the script prints a header" 1 "$([ -n "$RH40" ] && echo 1 || echo 0)"
ok "...no line of it wider than 36 (cols - 4), and the quit hint is still in it" "0 1" \
   "$(printf '%s\n' "$RH40" | perl -CS -ne 'chomp; $w = 1 if length($_) > 36; $q = 1 if /quit/; END { print(($w ? 1 : 0) . " " . ($q ? 1 : 0)) }')"
ok "at 33 columns the script prints nothing" "" "$(env FZF_COLUMNS=33 sh "$RZ/.resize.dash0.sh")"
RZN=$(ls -A "$RZ" | wc -l | tr -d ' ')
env TMUX="$TMUXV" PATH="$RZBIN:$PATH" TA_STATE_DIR="$RZ" TA_COLS=80 bash "$TA" >/dev/null 2>&1
ok "starting again adds no file" "$RZN" "$(ls -A "$RZ" | wc -l | tr -d ' ')"

# THE ORDER MARKER MIGRATION: the start removes the .order-window an earlier version left and keeps the .order-recent of this one.
OM="$ROOT/om-state"; mkdir -p "$OM"; : >"$OM/.order-window"; : >"$OM/.order-recent"
env TMUX="$TMUXV" PATH="$RZBIN:$PATH" TA_STATE_DIR="$OM" TA_COLS=80 bash "$TA" >/dev/null 2>&1
ok "a leftover .order-window is gone after a start" no "$([ -e "$OM/.order-window" ] && echo yes || echo no)"
ok "...and .order-recent survives it" yes "$([ -e "$OM/.order-recent" ] && echo yes || echo no)"
ok "a header below the compact threshold is empty, there is no room for key hints" "" "$(env TMUX="$TMUXV" bash "$TA" --header 20)"
has "a header at 34 columns still carries the keys" "keys" "$(env TMUX="$TMUXV" bash "$TA" --header 34)"

# ---------------------------------------------------------------------------
t "3. the detail: an MCP tool under its own name, and a cell that can be hidden"
# ---------------------------------------------------------------------------
# A copy of the live agent's record with another detail, and the long label of section 1b, so a check can tell how much of the name a width leaves it.
detail_state() {  # <detail> -> a state dir whose live agent says that
  local d="$ROOT/state-det.$$.$RANDOM"
  mkdir -p "$d"
  awk -F'\t' -v OFS='\t' -v x="$1" '{ $6 = x; print }' "$STATE/${A#%}.tsv" >"$d/${A#%}.tsv"
  printf 'sid-live\t%s\n' "$LONG" >"$d/labels.tsv"
  printf '%s' "$d"
}
det_row() {  # <detail> <cols> [VAR=value ...] -> the live agent's row
  local d=$1 c=$2
  shift 2
  row_of "$A" "$(rows_at "$c" TA_STATE_DIR="$(detail_state "$d")" "$@")"
}
has   "L1 an MCP tool is drawn under its own name" "add_comment" "$(det_row 'mcp__team-tasks__add_comment' 140)"
hasnt "L1 ...without the server in front of it" "mcp__" "$(det_row 'mcp__team-tasks__add_comment' 140)"
has   "L1 a finished MCP call keeps its mark" "knowledge_search ✓" "$(det_row 'mcp__plugin_tagents_knowledge__knowledge_search ✓' 140)"
hasnt "L1 ...and loses the server and the plugin" "mcp__" "$(det_row 'mcp__plugin_tagents_knowledge__knowledge_search ✓' 140)"
has   "F3 mcp__srv__a__b is drawn a__b" "a__b" "$(det_row 'mcp__srv__a__b ✓' 140)"
hasnt "F3 ...without the server" "mcp__" "$(det_row 'mcp__srv__a__b ✓' 140)"
has   "L1 an MCP call keeps its argument" "knowledge_search ✓ tagents" "$(det_row 'mcp__plugin_tagents_knowledge__knowledge_search ✓ tagents' 140)"
has   "L1 a first word that only starts with mcp__ is drawn as stored" "mcp__broken ✓" "$(det_row 'mcp__broken ✓' 140)"
has   "L1 ...and so is mcp__ with an empty tool" "mcp__srv__ ✓" "$(det_row 'mcp__srv__ ✓' 140)"
has   "L1 mcp__ later in the text is not a tool name" "Bash mcp__a__b" "$(det_row 'Bash mcp__a__b' 140)"

LONGDET="Read ✓ some/deep/dir/with/a/very/long/path/to/the/file.ts"
has   "L2 with the detail shown it is on the row" "file.ts" "$(det_row "$LONGDET" 140)"
hasnt "L2 with detail hidden the row carries none of its text" "Read" "$(det_row "$LONGDET" 140 TA_HIDE_COLS=detail)"
hasnt "L2 ...nor the argument" "file.ts" "$(det_row "$LONGDET" 140 TA_HIDE_COLS=detail)"
hasnt "L2 at 60 columns with the detail shown the long name is cut" "$LONG" "$(det_row "$LONGDET" 60 TA_HIDE_COLS=ctx,cost,model,acct,loc)"
has   "L2 ...and with it hidden the name takes the room" "$LONG" "$(det_row "$LONGDET" 60 TA_HIDE_COLS=ctx,cost,model,acct,loc,detail)"
# A column that the detail keeps out at a width comes in at the same width once the detail is hidden: the room goes to the other columns.
has   "L2 the location is not admitted at 62 columns with a long detail shown" "NOLOC" "$(r=$(det_row "$LONGDET" 62 TA_HIDE_COLS=ctx,cost,model,acct); case "$r" in *:1.0*) echo LOC ;; *) echo NOLOC ;; esac)"
has   "L2 ...and is admitted at the same width with the detail hidden" ":1.0" "$(det_row "$LONGDET" 62 TA_HIDE_COLS=ctx,cost,model,acct,detail)"

# HIDING THE DETAIL HIDES THE WHOLE CELL: the tool or prompt text, the subagent prefix and the directory prefix of a nested row. A nested row pays its extra tee out of its name, so no row is wider than the pane. A parent with a live child and a subagent file is the row with a subagent count; the child is the nested row.
mkdir -p "$STATE/sub"
printf '%s\tBash x\n' "$(date +%s)" >"$STATE/sub/${A2#%}.a1"
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
  "$(date +%s)" working sid-kid "$REPO" "" "mcp__team-tasks__add_comment" "" "$$" "" "" "${A2#%}" sid-live2 >"$STATE/s-kid.tsv"
said %s-kid 30
# A worker under a lead under a main chat is two levels down: its tee is three columns deeper.
mkdir -p "$STATE/tree"
for pr in "s-tmain:main:pj:" "s-tlead:lead:pj-a:pj" "s-tworker:worker:pj-a-b:pj-a"; do
  IFS=: read -r pk prole paddr ppar <<<"$pr"
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$(date +%s)" working "sid-$pk" "$REPO" "" "work of $pk" >"$STATE/$pk.tsv"
  printf '%s\t%s\t%s\t%s\t%s\n' "$prole" pj "$paddr" "$ppar" "" >"$STATE/tree/sid-$pk"
  said "%$pk" 30
done
has   "F3 an MCP call on a nested row keeps the directory prefix and the short name" "$(basename "$REPO")  add_comment" "$(row_of %s-kid "$(rows_at 140)")"
hasnt "F3 ...without the server" "mcp__" "$(row_of %s-kid "$(rows_at 140)")"
has   "F1 with the detail shown the parent says how many subagents it has" "⑂" "$(row_of "$A2" "$(rows_at 80)")"
for cw in 61 80; do
  for hide in detail ctx,cost,model,acct,loc,detail; do
    HR=$(rows_at "$cw" TA_HIDE_COLS=$hide)
    for who in "$A2" %s-kid %s-tworker; do
      r=$(row_of "$who" "$HR")
      n=$(printf '%s' "$r" | perl -CS -ne 'print length($_)')
      ok  "F1 at $cw columns, hidden $hide: the row of $who fits the pane (is $n)" yes "$([ "${n:-999}" -le $((cw - 3)) ] && echo yes || echo no)"
      hasnt "F1 ...and carries no subagent prefix" "⑂" "$r"
    done
  done
done
rm -rf "$STATE/sub" "$STATE/s-kid.tsv" "$STATE/s-tmain.tsv" "$STATE/s-tlead.tsv" "$STATE/s-tworker.tsv" "$STATE/tree" "$STATE/prompt/s-kid" "$STATE/prompt/s-tmain" "$STATE/prompt/s-tlead" "$STATE/prompt/s-tworker"

has   "L4 the columns dialog lists detail" "detail" "$(run --col-rows)"
ok    "F4 every description of the dialog starts in the same column" 1 \
      "$(run --col-rows | awk -F'\t' '{ d = $2; sub(/^\[.\] [^ ]+ +/, "", d); print length($2) - length(d) }' | sort -u | wc -l | tr -d ' ')"
ok    "L4 ...last" "detail" "$(run --col-rows | tail -1 | cut -f1)"
hasnt "L4 detail is shown by default" "detail" "$(run --hidden-cols)"

tm kill-pane -t "$A2" 2>/dev/null
tm kill-pane -t "$B" 2>/dev/null

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
