#!/usr/bin/env bash
#
# tests/launch.sh — starting and resuming agents, end to end, against a tmux
# server of its own.
#
# NOTHING HERE MAY TOUCH THE DEFAULT TMUX SOCKET. The server is created with
# `tmux -L tatest-$$ -f /dev/null` and torn down in the trap, and tagents is
# pointed at it by exporting $TMUX in the test process — never by putting a
# `tmux` shim on $PATH, which has already once let a test relocate a real pane
# when the shim went missing.
#
# `claude` is a stub, first on $PATH BEFORE the server starts, because a window
# opened by the server inherits the server's environment and nothing later can
# change it. The stub records the account it was started on, its arguments and
# its cwd into a file named after its pane, then sleeps: that file is the whole
# assertion surface.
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
. "$HERE/scratch-guard.sh" && scratch_guard launch.sh || exit 1
TA="$HERE/../tagents"
HOOK="$HERE/../hooks/tmux-agent-state.sh"

command -v tmux >/dev/null 2>&1 || { echo "launch.sh: no tmux"; exit 1; }
command -v fzf  >/dev/null 2>&1 || { echo "launch.sh: no fzf"; exit 1; }
command -v jq   >/dev/null 2>&1 || { echo "launch.sh: no jq"; exit 1; }

S=tatest-$$
SOCK=""
ROOT=$(mktemp -d "${TMPDIR:-/tmp}/tagents-run.XXXXXX") || exit 1
# ...resolved, because tmux reports a pane cwd with the symlinks already gone
# (/var/folders is /private/var/folders on macOS) and session_for_dir compares
# the two as strings.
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
TAB=$'\t'
ok()   { if [ "$2" = "$3" ]; then pass=$((pass+1)); printf '  ok   %s\n' "$1"
         else fail=$((fail+1)); printf '  FAIL %s\n       expected: %s\n       actual:   %s\n' "$1" "$2" "$3"; fi; }
has()  { case "$3" in *"$2"*) pass=$((pass+1)); printf '  ok   %s\n' "$1" ;;
         *) fail=$((fail+1)); printf '  FAIL %s\n       expected to contain: %s\n       actual: %s\n' "$1" "$2" "$3" ;; esac; }
hasnt(){ case "$3" in *"$2"*) fail=$((fail+1)); printf '  FAIL %s\n       must not contain: %s\n       actual: %s\n' "$1" "$2" "$3" ;;
         *) pass=$((pass+1)); printf '  ok   %s\n' "$1" ;; esac; }
t()    { printf '\n%s\n' "$1"; }

# ---------------------------------------------------------------------------
# fixtures
# ---------------------------------------------------------------------------
BIN="$ROOT/bin";   mkdir -p "$BIN"
OUT="$ROOT/out";   mkdir -p "$OUT"
STATE="$ROOT/state"; mkdir -p "$STATE"
PERS="$ROOT/personal/repo"; mkdir -p "$PERS/.git"
NOR="$ROOT/elsewhere/repo"; mkdir -p "$NOR/.git"

cat >"$BIN/claude" <<'EOF'
#!/bin/bash
# The account, the arguments and the directory — the three things a launch is
# supposed to get right — then stay alive so the pane counts as a live agent.
out="$TA_STUB_OUT/$(printf '%s' "${TMUX_PANE#%}").out"
{
  printf 'CFG=%s\n' "${CLAUDE_CONFIG_DIR-<unset>}"
  printf 'ARGS=%s\n' "$*"
  # One line per argument, so a test can tell one argument with spaces from several.
  printf 'NARGS=%s\n' "$#"
  i=0; for a in "$@"; do i=$((i + 1)); printf 'ARG%s=%s\n' "$i" "$a"; done
  printf 'PWD=%s\n' "$PWD"
  printf 'TA_ROLE=%s\n' "${TA_ROLE-<unset>}"
  printf 'TA_PROJECT=%s\n' "${TA_PROJECT-<unset>}"
  printf 'TA_ADDR=%s\n' "${TA_ADDR-<unset>}"
  printf 'TA_PARENT=%s\n' "${TA_PARENT-<unset>}"
  printf 'TA_TITLE=%s\n' "${TA_TITLE-<unset>}"
} >"$out"
# Hung up by kill-pane: say which pane, so the order of two closes can be read from the file. A file of its own: the .out files are what waitout waits for.
# exec -a keeps a process alive whose name is this file's path, which is what the liveness walk takes for Claude.
exec -a "$0" /bin/bash -c 'trap "printf \"%s\\n\" \"\$TMUX_PANE\" >>\"\$TA_STUB_OUT/killed.log\"; exit 0" HUP TERM; sleep 600 & wait' "$0"
EOF
# tusage is real and reads the real usage index; stubbed to nothing so the
# dashboard under test stays hermetic and fast.
printf '#!/bin/sh\nexit 0\n' >"$BIN/tusage"
chmod +x "$BIN/claude" "$BIN/tusage"

CFG="$ROOT/config.toml"
cat >"$CFG" <<EOF
[claude]
args = "--dangerously-skip-permissions"

[claude.profiles.personal]
config_dir = "~/.claude-personal"

[claude.profiles.work]

[claude.profiles.pt]
config_dir = "$ROOT/cfg-pt"

[[claude.rules]]
dir = "$ROOT/personal"
profile = "personal"
EOF

# EXPORTED BEFORE THE SERVER EXISTS. A tmux server keeps the environment it was
# started with and hands it to every command it runs, so anything the stub or a
# pane-side tagents needs has to be in place now.
export PATH="$BIN:$PATH"
export TA_STUB_OUT="$OUT"
export TA_STATE_DIR="$STATE"
export TA_SESSION=tatest-dash
export TA_CONFIG="$CFG"
unset TMUX TMUX_PANE TA_MODE TA_FLAT TA_COLS TA_NEW_CMD TA_RESUME_CMD TA_HOME
unset CLAUDE_CONFIG_DIR
# The suite runs inside a real Claude session, which exports this; the hook
# reads it as "the claude I am running inside" and would classify these runs
# against that session's ancestry.
unset CLAUDE_PID

tm() { tmux -L "$S" "$@"; }

tm -f /dev/null new-session -d -s tatest-dash -x 200 -y 50 'sleep 600' || exit 1
tm set -g default-shell /bin/sh >/dev/null 2>&1
tm set -g default-command '' >/dev/null 2>&1
# The session that owns the personal project: session_for_dir votes on the live
# panes sitting in a directory, so a new agent for it must land here.
tm new-session -d -s tatest-proj -c "$PERS" >/dev/null 2>&1
tm new-session -d -s tatest-other -c "$NOR" >/dev/null 2>&1

SOCK=$(tm display -p '#{socket_path}' 2>/dev/null)
[ -n "$SOCK" ] || { echo "launch.sh: no socket for $S"; exit 1; }

# A client on a pty, so display-popup and display-message have somewhere to go.
# Its stdin is a sleep, so it never reads EOF and detaches on its own. The whole
# thing is orphaned deliberately (the subshell exits at once), which is why the
# sleep writes its pid down for the trap rather than being a job to wait on.
( { sleep 300 & printf '%s\n' "$!" >"$ROOT/keeper.pid"; wait; } |
    script -q /dev/null tmux -L "$S" attach -t tatest-dash >/dev/null 2>&1 & ) >/dev/null 2>&1
sleep 0.5

run() { env TMUX="$SOCK,0,0" bash "$TA" "$@"; }

clear_out() { rm -f "$OUT"/*.out 2>/dev/null; return 0; }

# A call that would wait for a person (a dialog) is cut off after ~10s with 124 instead of holding the suite: its stderr lands in $BOUNDED_ERR.
BOUNDED_ERR=""
run_bounded() {
  local i=0 pid
  BOUNDED_ERR=$OUT/bounded.err
  run "$@" >/dev/null 2>"$BOUNDED_ERR" &
  pid=$!
  while kill -0 "$pid" 2>/dev/null && [ "$i" -lt 40 ]; do i=$((i + 1)); sleep 0.25; done
  if kill -0 "$pid" 2>/dev/null; then kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; return 124; fi
  wait "$pid"
}

waitout() {  # -> path of the first stub file to appear, or 1 after ~6s
  local i f
  i=0
  while [ "$i" -lt 24 ]; do
    for f in "$OUT"/*.out; do
      [ -e "$f" ] && { printf '%s' "$f"; return 0; }
    done
    i=$((i + 1)); sleep 0.25
  done
  return 1
}

field() { awk -F= -v k="$1" '$1 == k { sub(/^[^=]*=/, ""); print; exit }' "$2"; }

sess_of_out() {  # which tmux session the pane that wrote this file is in
  local n=${1##*/}; n=${n%.out}
  tm list-panes -a -F '#{pane_id} #{session_name}' 2>/dev/null |
    awk -v p="%$n" '$1 == p { print $2; exit }'
}

# Where an agent LIVES: the session of the window its pane is in.
home_sess_of() {  # <stub .out file> -> session name of the agent's window
  sess_of_out "$1"
}

# ---------------------------------------------------------------------------
t "1. --new with an explicit profile"
# ---------------------------------------------------------------------------
clear_out
run --new "$PERS" personal
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "the account is the profile's config dir" "$HOME/.claude-personal" "$(field CFG "$f")"
ok "the arguments are the configured ones" "--dangerously-skip-permissions" "$(field ARGS "$f")"
ok "it starts in the project directory" "$PERS" "$(field PWD "$f")"
ok "the agent's home is the session that owns the project" tatest-proj "$(home_sess_of "$f")"

# ---------------------------------------------------------------------------
t "2. a profile with no config_dir unsets an inherited one"
# ---------------------------------------------------------------------------
clear_out
CLAUDE_CONFIG_DIR=/leak run --new "$PERS" work
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "unset, not empty and not inherited" "<unset>" "$(field CFG "$f")"

# ---------------------------------------------------------------------------
t "2b. --new with a profile that does not exist"
# ---------------------------------------------------------------------------
# One letter short of "personal". Unchecked, this used to start an agent on the
# DEFAULT account — the silent wrong login the whole config exists to end.
clear_out
before=$(tm list-windows -a -F x 2>/dev/null | wc -l | tr -d ' ')
run --new "$PERS" personl >/dev/null 2>&1; rc=$?
sleep 1
ok "a misspelt profile is refused"  1 "$rc"
ok "...and starts nothing"          0 "$(ls "$OUT" 2>/dev/null | wc -l | tr -d ' ')"
ok "...and opens no window"         "$before" "$(tm list-windows -a -F x 2>/dev/null | wc -l | tr -d ' ')"

# ---------------------------------------------------------------------------
t "3. --new with no profile goes through the rules"
# ---------------------------------------------------------------------------
clear_out
run --new "$PERS"
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "the dir rule picks personal" "$HOME/.claude-personal" "$(field CFG "$f")"

# ---------------------------------------------------------------------------
t "4. the account dialog"
# ---------------------------------------------------------------------------
# --filter makes fzf print the match and exit instead of drawing anything, which
# is the only way to drive a picker from a script.
clear_out
FZF_DEFAULT_OPTS='--filter=work' TA_MODE=popup \
  run --ask-profile new "$NOR" tatest-other
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "choosing work starts on the default account" "<unset>" "$(field CFG "$f")"
ok "...in the directory it was asked about" "$NOR" "$(field PWD "$f")"

clear_out
FZF_DEFAULT_OPTS='--filter=zzz' TA_MODE=popup \
  run --ask-profile new "$NOR" tatest-other
sleep 1
n=$(ls "$OUT" 2>/dev/null | wc -l | tr -d ' ')
ok "choosing nothing starts nothing" 0 "$n"

# ---------------------------------------------------------------------------
t "5. the hook records the account"
# ---------------------------------------------------------------------------
PN=9101
hookrun() {  # <config dir or ->
  local cd=$1
  printf '%s' "{\"hook_event_name\":\"SessionStart\",\"session_id\":\"sid-$PN\",\"cwd\":\"$PERS\",\"transcript_path\":\"\",\"source\":\"startup\"}" |
    if [ "$cd" = - ]; then
      env -u CLAUDE_CONFIG_DIR TMUX="$SOCK,0,0" TMUX_PANE="%$PN" sh "$HOOK"
    else
      env TMUX="$SOCK,0,0" TMUX_PANE="%$PN" CLAUDE_CONFIG_DIR="$cd" sh "$HOOK"
    fi
}
hookrun "$HOME/.claude-personal"
ok "the record has seven fields" 7 \
   "$(awk -F'\t' 'NR==1 { print NF }' "$STATE/$PN.tsv" 2>/dev/null)"
ok "the seventh is the account" "$HOME/.claude-personal" \
   "$(awk -F'\t' 'NR==1 { print $7 }' "$STATE/$PN.tsv" 2>/dev/null)"
has "the preview names the profile" "account: personal" "$(run --preview "%$PN" dead)"

hookrun -
ok "an unset account still writes seven fields" 7 \
   "$(awk -F'\t' 'NR==1 { print NF }' "$STATE/$PN.tsv" 2>/dev/null)"
ok "...with the seventh empty" "" \
   "$(awk -F'\t' 'NR==1 { print $7 }' "$STATE/$PN.tsv" 2>/dev/null)"
has "the preview says which account that is" "account: work" "$(run --preview "%$PN" dead)"

hookrun "$HOME/.claude-personal"
# Read the row for that pane alone: the group header carries the project path,
# which contains the word "personal" and would pass a grep over the whole list.
row=$(TA_COLS=130 run --list | awk -F'\t' -v p="%$PN" '$1 == p && index($2, "\342\226\276") == 0 { print $2; exit }' |
        sed 's/\033\[[0-9;]*m//g')
has "the list shows the account column" "personal" "$row"

# The hook records whatever CLAUDE_CONFIG_DIR held, trailing slash and all,
# while the profile side has already had one stripped. Unmatched, the basename
# fallback then ate the whole string and the column went blank — which in this
# column means "the record predates it", a different answer entirely.
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
  "$(date +%s)" done "sid-slash" "$PERS" "" closed "$HOME/.claude-personal/" \
  >"$STATE/9102.tsv"
row=$(TA_COLS=130 run --list | awk -F'\t' '$1 == "%9102" && index($2, "\342\226\276") == 0 { print $2; exit }' |
        sed 's/\033\[[0-9;]*m//g')
has "a trailing slash still names the profile" "personal" "$row"
rm -f "$STATE/9102.tsv" "$STATE/$PN.tsv"

# ---------------------------------------------------------------------------
t "6. resuming keeps the account the session ran on"
# ---------------------------------------------------------------------------
# A pane sitting at a shell with the WRONG account exported: this is the path
# where an inherited value could win, since the command is typed into that very
# shell rather than started by the tmux server.
clear_out
RP=$(tm new-window -d -t tatest-proj: -P -F '#{pane_id}' -c "$PERS" 2>/dev/null)
tm send-keys -t "$RP" 'export CLAUDE_CONFIG_DIR=/leak' Enter
sleep 0.4
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
  "$(date +%s)" done "sid-resume" "$PERS" "" "closed" "$HOME/.claude-personal" \
  >"$STATE/${RP#%}.tsv"
run --act open "$RP" dead sid-resume "$PERS"
f=$(waitout) || { echo "  FAIL nothing resumed"; fail=$((fail+1)); f=/dev/null; }
ok "the recorded account wins over the exported one" \
   "$HOME/.claude-personal" "$(field CFG "$f")"
has "and it really is a resume" "--resume sid-resume" "$(field ARGS "$f")"

# A record from before the account was recorded has six fields and no opinion,
# so the rules answer instead.
clear_out
RP2=$(tm new-window -d -t tatest-proj: -P -F '#{pane_id}' -c "$PERS" 2>/dev/null)
sleep 0.3
printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
  "$(date +%s)" done "sid-old" "$PERS" "" "closed" >"$STATE/${RP2#%}.tsv"
run --act open "$RP2" dead sid-old "$PERS"
f=$(waitout) || { echo "  FAIL nothing resumed"; fail=$((fail+1)); f=/dev/null; }
ok "a six-field record falls back to the rules" \
   "$HOME/.claude-personal" "$(field CFG "$f")"

# A NAME IS NOT AN ACCOUNT. profile_of_cfg prints "default" when nothing claims
# an empty recorded value, because the column has to say something; a config
# with a profile actually NAMED default must not have that label handed back to
# it as a match, or the session comes back on a login it never ran on.
cat >"$ROOT/collide.toml" <<EOF
[claude.profiles.default]
config_dir = "~/.claude-work"

[claude.profiles.personal]
config_dir = "~/.claude-personal"
EOF
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
  "$(date +%s)" done "sid-collide" "$PERS" "" closed "" >"$STATE/9103.tsv"
line=$(TA_CONFIG="$ROOT/collide.toml" run --preview %9103 dead 2>/dev/null |
         sed 's/\033\[[0-9;]*m//g' | tail -1)
hasnt "a profile named default is not the unset account" "CLAUDE_CONFIG_DIR=" "$line"
has "...it resumes on the account it ran on" "env -u CLAUDE_CONFIG_DIR" "$line"
rm -f "$STATE/9103.tsv"

# ---------------------------------------------------------------------------
t "7. no config file at all changes nothing"
# ---------------------------------------------------------------------------
clear_out
TA_CONFIG=/nonexistent/config.toml run --new "$PERS"
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "the environment is inherited, as it always was" "<unset>" "$(field CFG "$f")"
ok "and the arguments are the old default" "--dangerously-skip-permissions" "$(field ARGS "$f")"

clear_out
before=$(tm list-windows -a -F x 2>/dev/null | wc -l | tr -d ' ')
TA_CONFIG=/nonexistent/config.toml run --act pick "$PERS" '' '' "$PERS"
sleep 0.6
after=$(tm list-windows -a -F x 2>/dev/null | wc -l | tr -d ' ')
ok "ctrl-p with nothing configured opens no window" "$before" "$after"
ok "...and starts nothing" 0 "$(ls "$OUT" 2>/dev/null | wc -l | tr -d ' ')"

# ---------------------------------------------------------------------------
t "8. prompts work in popup mode"
# ---------------------------------------------------------------------------
# A popup cannot open a popup, so the whole prefix+a mode used to have no
# working prompt at all: the key ran, nothing was asked, nothing changed.
printf 'newname\n' | TA_MODE=popup run --act rename "%$PN" dead sid-rename >/dev/null 2>&1
ok "rename reads its answer inline" "newname" \
   "$(awk -F'\t' '$1 == "sid-rename" { print $2; exit }' "$STATE/labels.tsv" 2>/dev/null)"

# ---------------------------------------------------------------------------
t "9. a new agent gets the cursor"
# ---------------------------------------------------------------------------
# The window is still opened with -d in the project's session, but the new window
# is then selected like enter would do: the viewport shows it and its pane is the
# active one, so ctrl-n leaves you looking at the agent you just asked for. The
# popup of section 4 started an agent with no dashboard up, which brings the
# cockpit up first, so from here on the dashboard is the cockpit and the window
# on screen is the one its viewport shows.
clear_out
ok "the cockpit is up, brought by the popup of section 4" 1 "$(tm show -qv -t '=tagents:' @tagents_cockpit 2>/dev/null)"
run --act new "%$PN" dead sid-focus "$PERS"
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
sleep 0.8
n=${f##*/}; n=${n%.out}
vt=$(tm show -gqv @tagents_viewport_tty 2>/dev/null)
vw=$(tm list-clients -F '#{client_name} #{window_id}' 2>/dev/null | awk -v c="$vt" '$1 == c { print $2 }')
ok "the viewport shows the window of the agent it just started" \
   "$(tm display -p -t "%$n" '#{window_id}' 2>/dev/null)" "$vw"
ok "...and the agent's pane is the active one there" \
   "%$n" "$(tm display -p -t "$vw" '#{pane_id}' 2>/dev/null)"

# ---------------------------------------------------------------------------
t "10. the hook records when you last typed, and nothing else touches it"
# ---------------------------------------------------------------------------
# One file per session holding one epoch second, and the ONLY event that writes
# it is UserPromptSubmit: the list is ordered on it and the age column is read
# off it, so a clock that moved on every tool call would put both back where
# they were — a working agent forever at 0:00 and rows trading places mid-turn.
PP=9301
ev() {  # <json body>
  printf '%s' "$1" |
    env TMUX="$SOCK,0,0" TMUX_PANE="%$PP" sh "$HOOK"
}
ev "{\"hook_event_name\":\"UserPromptSubmit\",\"session_id\":\"sid-$PP\",\"cwd\":\"$PERS\",\"transcript_path\":\"\",\"prompt\":\"go\"}"
typed=$(cat "$STATE/prompt/$PP" 2>/dev/null)
ok "a prompt writes the second it was sent" yes \
   "$([ -n "$typed" ] && [ "$typed" -ge $(( $(date +%s) - 5 )) ] && echo yes || echo no)"

sleep 1
ev "{\"hook_event_name\":\"PreToolUse\",\"session_id\":\"sid-$PP\",\"cwd\":\"$PERS\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"ls\"}}"
ev "{\"hook_event_name\":\"Stop\",\"session_id\":\"sid-$PP\",\"cwd\":\"$PERS\"}"
ok "a whole turn of events leaves it alone" "$typed" \
   "$(cat "$STATE/prompt/$PP" 2>/dev/null)"
ok "...while the record itself has moved on" yes \
   "$(awk -F'\t' -v w="$typed" 'NR==1 { print ($1 > w) ? "yes" : "no" }' "$STATE/$PP.tsv")"

ev "{\"hook_event_name\":\"SessionEnd\",\"session_id\":\"sid-$PP\",\"cwd\":\"$PERS\"}"
ok "and the session ending takes it with the record" no \
   "$([ -e "$STATE/prompt/$PP" ] && echo yes || echo no)"

# ---------------------------------------------------------------------------
t "A click on a notice names the chat by its session id"
# ---------------------------------------------------------------------------
# The notice was posted for a pane that has since been killed; the click still
# says "live" and carries that pane. The record is what remains, and the session
# id in it is what the click is about.
clear_out
GP=$(tm new-window -d -t tatest-proj: -P -F '#{pane_id}' -c "$PERS" 2>/dev/null)
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
  "$(date +%s)" working "sid-gone" "$PERS" "" "closed" "$HOME/.claude-personal" \
  >"$STATE/${GP#%}.tsv"
tm kill-pane -t "$GP" 2>/dev/null; sleep 0.3
run --act open "$GP" live sid-gone "$PERS"
f=$(waitout) || { echo "  FAIL nothing resumed"; fail=$((fail+1)); f=/dev/null; }
ok "a live click for a pane that is gone resumes from its record" \
   "$HOME/.claude-personal" "$(field CFG "$f")"
has "...as a resume of that session" "--resume sid-gone" "$(field ARGS "$f")"
ok "no select lock is left behind" no "$([ -e "$STATE/.select.lock" ] && echo yes || echo no)"

# A session no record names: nothing is resumed, and the click still succeeds.
clear_out
run --act open "%9998" live sid-nobody "$PERS"; rc=$?
sleep 1.5
ok "a session no record names exits 0" 0 "$rc"
ok "...and resumes nothing" 0 "$(ls "$OUT" 2>/dev/null | wc -l | tr -d ' ')"
rm -f "$STATE/${GP#%}.tsv"

t "11. a session marked @tagents_cockpit never owns a project"
CPD="$ROOT/personal/cp-project"; mkdir -p "$CPD/.git"
tm new-session -d -s tatest-cpv -c "$CPD" 'sleep 600' >/dev/null 2>&1
tm new-session -d -s tatest-cpd -c "$CPD" 'sleep 600' >/dev/null 2>&1
tm split-window -d -t '=tatest-cpd:' -c "$CPD" 'sleep 600' >/dev/null 2>&1
tm set -t '=tatest-cpd:' @tagents_cockpit 1 >/dev/null 2>&1
clear_out
run --new "$CPD" >/dev/null 2>&1
f=$(waitout)
ok "a new chat for the project goes to the session that is not the dashboard" tatest-cpv "$(sess_of_out "$f")"
tm kill-session -t '=tatest-cpd:' >/dev/null 2>&1; tm kill-session -t '=tatest-cpv:' >/dev/null 2>&1


t "12. --window opens a plain window running a command"
# The twin of --new for anything that is not an agent: the command is the window's own, the window lands in the session that owns the directory, and the line it prints says where.
WD="$ROOT/personal/window-project"; mkdir -p "$WD/.git"
tm new-session -d -s tatest-winowner -c "$WD" 'sleep 600' >/dev/null 2>&1
clear_out
rm -f "$OUT/win.txt"
before=$(tm list-windows -a -F x 2>/dev/null | wc -l | tr -d ' ')
line=$(run --window "$WD" "pwd > $OUT/win.txt; sleep 600" 2>/dev/null); rc=$?
i=0; while [ ! -s "$OUT/win.txt" ] && [ "$i" -lt 24 ]; do i=$((i + 1)); sleep 0.25; done
ok "it succeeds" 0 "$rc"
ok "the command ran in the directory it was given" "$WD" "$(cat "$OUT/win.txt" 2>/dev/null)"
ok "exactly one window was opened" "$((before + 1))" "$(tm list-windows -a -F x 2>/dev/null | wc -l | tr -d ' ')"
wpane=${line%%	*}
ok "it prints the new pane first" "$(tm list-panes -a -F '#{pane_id}' 2>/dev/null | grep -Fx "$wpane")" "$wpane"
ok "the window is in the session that owns the directory" tatest-winowner \
   "$(tm display -p -t "$wpane" '#{session_name}' 2>/dev/null)"
ok "it prints where the window is, after the pane" \
   "$(tm display -p -t "$wpane" '#{session_name}:#{window_index}' 2>/dev/null)" "${line#*	}"
ok "it runs no agent: the claude stub never started" 0 "$(ls "$OUT"/*.out 2>/dev/null | wc -l | tr -d ' ')"
ok "the new window is the one selected in its session, as enter on a row would leave it" 1 \
   "$(tm display -p -t "$wpane" '#{window_active}' 2>/dev/null)"

# A relative directory is the caller's, not the tmux server's.
rm -f "$OUT/rel.txt"
( cd "$ROOT/personal" && run --window window-project "pwd > $OUT/rel.txt; sleep 600" >/dev/null 2>&1 )
i=0; while [ ! -s "$OUT/rel.txt" ] && [ "$i" -lt 24 ]; do i=$((i + 1)); sleep 0.25; done
ok "a relative directory is resolved where the command was typed" "$WD" "$(cat "$OUT/rel.txt" 2>/dev/null)"

# A name that is a symlink comes out as the physical path, the one tmux reports as the pane's path and the session lookup compares: the window of the line --window prints is in the real directory, in the session that owns it. That session is not the one the client is in (the calls above followed it into tatest-winowner), because a window opened with the logical path finds no owner and falls back to the client's session: with one and the same session the assertion could not tell the two apart.
LD="$ROOT/personal/link-target"; mkdir -p "$LD/.git"
tm new-session -d -s tatest-linkowner -c "$LD" 'sleep 600' >/dev/null 2>&1
ln -s link-target "$ROOT/personal/window-link"
sline=$( cd "$ROOT/personal" && run --window --detach window-link "sleep 600" 2>/dev/null ); rc=$?
spane=${sline%%	*}
ok "a relative symlink to a directory is accepted" 0 "$rc"
ok "...and the window it prints is in the physical directory" "$LD" "$(tm display -p -t "$spane" '#{pane_current_path}' 2>/dev/null)"
ok "...in the session that owns the physical directory" tatest-linkowner "$(tm display -p -t "$spane" '#{session_name}' 2>/dev/null)"
tm kill-session -t '=tatest-linkowner:' >/dev/null 2>&1

before=$(tm list-windows -a -F x 2>/dev/null | wc -l | tr -d ' ')
err=$(run --window "$WD" 2>&1 >/dev/null); rc=$?
ok "a missing command is a usage error" 2 "$rc"
has "...that says what it needs" "--window takes a directory and one command, quoted" "$err"
err=$(run --window 2>&1 >/dev/null); rc=$?
ok "a missing directory is a usage error too" 2 "$rc"
# A command typed without quotes arrives as several words; the extra ones used to be dropped and a different command run.
err=$(run --window "$WD" echo hello 2>&1 >/dev/null); rc=$?
ok "a command in more than one word is a usage error" 2 "$rc"
has "...that says to quote it" "--window takes a directory and one command, quoted" "$err"
err=$(run --window "$WD" "sleep 600" extra 2>&1 >/dev/null); rc=$?
ok "so is one word too many after a quoted command" 2 "$rc"
err=$(run --window "$ROOT/no-such-dir" "sleep 600" 2>&1 >/dev/null); rc=$?
ok "a directory that is not there is refused" 1 "$rc"
has "...by name" "$ROOT/no-such-dir" "$err"
ok "none of the refusals opened a window" "$before" "$(tm list-windows -a -F x 2>/dev/null | wc -l | tr -d ' ')"

# A directory that exists but cannot be entered (no search permission) is refused like one that is not there, by --window and by --new, whether it is named by an absolute path or by a relative one: handed on as typed, a relative name would reach tmux relative. Root can enter it, so there is nothing to refuse.
if [ "$(id -u)" -eq 0 ]; then
  printf '  SKIP a directory without search permission can be entered as root\n'
else
  mkdir "$ROOT/locked-dir" && chmod 600 "$ROOT/locked-dir"
  for kind in absolute relative; do
    case $kind in absolute) name=$ROOT/locked-dir ;; *) name=locked-dir ;; esac
    before=$(tm list-windows -a -F x 2>/dev/null | wc -l | tr -d ' ')
    err=$( cd "$ROOT" && run --window "$name" "sleep 600" 2>&1 >/dev/null ); rc=$?
    ok "a directory that cannot be entered is refused ($kind name)" 1 "$rc"
    has "...saying it is not a directory" "is not a directory" "$err"
    ok "...opening no window" "$before" "$(tm list-windows -a -F x 2>/dev/null | wc -l | tr -d ' ')"
    pushd "$ROOT" >/dev/null && { run_bounded --new --detach "$name"; rc=$?; popd >/dev/null; }
    err=$(cat "$BOUNDED_ERR")
    ok "--new --detach refuses it too ($kind name)" 1 "$rc"
    has "...saying it is not a directory" "is not a directory" "$err"
    ok "...opening no window" "$before" "$(tm list-windows -a -F x 2>/dev/null | wc -l | tr -d ' ')"
  done
  chmod 700 "$ROOT/locked-dir"
fi

# A command that starts with a dash is the command, not a flag of tmux: without `--` before it tmux refuses with "unknown flag" and no window opens. What the window's shell then makes of it is the shell's own business, so only the opening is checked.
dashline=$(run --window "$WD" "-zzz-not-a-command" 2>/dev/null); rc=$?
ok "a command that starts with a dash is not read as a tmux flag" 0 "$rc"
has "...and the window it opened is printed" "%" "$dashline"

# CDPATH is the caller's, and a relative name is looked up where the caller stands: with CDPATH set `cd` would take the same name from there and print where it went, into the very value the directory is read from.
mkdir -p "$ROOT/cdp/window-project"
rm -f "$OUT/cdp.txt"
cdline=$(cd "$ROOT/personal" && CDPATH="$ROOT/cdp" run --window window-project "pwd > $OUT/cdp.txt; sleep 600" 2>/dev/null)
i=0; while [ ! -s "$OUT/cdp.txt" ] && [ "$i" -lt 24 ]; do i=$((i + 1)); sleep 0.25; done
ok "a CDPATH does not move a relative directory" "$WD" "$(cat "$OUT/cdp.txt" 2>/dev/null)"
cdpane=${cdline%%	*}
ok "...and what is printed is one line: the pane and where it is" "$(tm display -p -t "$cdpane" '#{session_name}:#{window_index}' 2>/dev/null)" "${cdline#*	}"
ok "...a single line" 1 "$(printf '%s\n' "$cdline" | wc -l | tr -d ' ')"
tm kill-session -t '=tatest-winowner:' >/dev/null 2>&1

t "13. --detach makes the window and leaves the screen alone"
# The default selects what it starts (open_agent), as enter on a row would; detached, the window is made where it belongs and nothing is selected or switched to, and no dialog is ever opened.
tm new-session -d -s tatest-winowner -c "$WD" 'sleep 600' >/dev/null 2>&1
active_before=$(tm display -p -t '=tatest-winowner:' '#{window_id}' 2>/dev/null)
rm -f "$OUT/det.txt"
line=$(run --window --detach "$WD" "pwd > $OUT/det.txt; sleep 600" 2>/dev/null); rc=$?
i=0; while [ ! -s "$OUT/det.txt" ] && [ "$i" -lt 24 ]; do i=$((i + 1)); sleep 0.25; done
dpane=${line%%	*}
ok "--window --detach succeeds" 0 "$rc"
ok "...runs the command in the directory" "$WD" "$(cat "$OUT/det.txt" 2>/dev/null)"
ok "...prints the pane and where it is, as without the flag" "$(tm display -p -t "$dpane" '#{session_name}:#{window_index}' 2>/dev/null)" "${line#*	}"
ok "...and the new window is not the selected one" 0 "$(tm display -p -t "$dpane" '#{window_active}' 2>/dev/null)"
ok "...the window that was selected still is" "$active_before" "$(tm display -p -t '=tatest-winowner:' '#{window_id}' 2>/dev/null)"
tm kill-session -t '=tatest-winowner:' >/dev/null 2>&1

clear_out
plain=$(run --new "$PERS" personal 2>/dev/null)
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
pane="%${f##*/}"; pane=${pane%.out}
ok "without the flag the agent's window is selected, as enter on a row leaves it" 1 "$(tm display -p -t "$pane" '#{window_active}' 2>/dev/null)"
ok "...and nothing is printed, as it always was" "" "$plain"

clear_out
nline=$(run --new --detach "$PERS" personal 2>/dev/null); rc=$?
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
pane="%${f##*/}"; pane=${pane%.out}
ok "--new --detach succeeds" 0 "$rc"
ok "...prints one line: the pane, a tab and where the window is, as --window does" "$pane	$(tm display -p -t "$pane" '#{session_name}:#{window_index}' 2>/dev/null)" "$nline"
ok "...starts the agent on the account asked for" "$HOME/.claude-personal" "$(field CFG "$f")"
ok "...in the session that owns the project" tatest-proj "$(sess_of_out "$f")"
ok "...and its window is not selected" 0 "$(tm display -p -t "$pane" '#{window_active}' 2>/dev/null)"

# No rule matches $NOR, so the config says to ask which account: a dialog needs a person, a detached start has none.
ok "the rules ask for this directory" ask "$(run --profile-for "$NOR" 2>/dev/null)"
clear_out
before=$(tm list-windows -a -F x 2>/dev/null | wc -l | tr -d ' ')
run_bounded --new --detach "$NOR"; rc=$?; err=$(cat "$BOUNDED_ERR")
sleep 1
ok "a detached start the rules cannot decide is a usage error" 2 "$rc"
has "...that names the profiles to pass" "personal work" "$err"
ok "...opens no window" "$before" "$(tm list-windows -a -F x 2>/dev/null | wc -l | tr -d ' ')"
ok "...and starts nothing" 0 "$(ls "$OUT"/*.out 2>/dev/null | wc -l | tr -d ' ')"
run_bounded --new --detach "$PERS" ask; rc=$?
ok "asking for the question by name is refused the same way" 2 "$rc"

# A refusal is read by a program: its reason is on standard error, and no window is opened for it.
clear_out
before=$(tm list-windows -a -F x 2>/dev/null | wc -l | tr -d ' ')
run_bounded --new --detach "$ROOT/no-such-directory"; rc=$?; err=$(cat "$BOUNDED_ERR")
ok "a detached start in a directory that is not there is refused" 1 "$rc"
has "...and standard error says why" "is not a directory" "$err"
has "...and names the directory" "$ROOT/no-such-directory" "$err"
ok "...opening no window" "$before" "$(tm list-windows -a -F x 2>/dev/null | wc -l | tr -d ' ')"
sout=$(run --new --detach "$ROOT/no-such-directory" 2>/dev/null)
ok "...and standard output stays empty" "" "$sout"

# The refusal when tmux cannot open the window (no server to ask and none that can be started: the socket's directory is not there). The refusal for a profile that cannot be built (start_agent's first one) is not reachable from the command line: new_agent has already refused any name the config does not hold, so no test drives it.
sout=$(env TMUX="$ROOT/no-such-socket-dir/sock,0,0" bash "$TA" --new --detach "$PERS" personal 2>"$OUT/nowin.err"); rc=$?
ok "a detached start tmux cannot open a window for is refused" 1 "$rc"
has "...and standard error says why" "could not open a window in" "$(cat "$OUT/nowin.err")"
ok "...and standard output stays empty" "" "$sout"

# A relative directory is the caller's here too. Outside a git repository the directory is used as given, and a name that is not made absolute matches no session by its path, so the agent would land in a session that does not own it (and tmux would resolve a relative `-c` against a directory of its own on a tmux that does not take the client's).
RELD="$ROOT/personal/plain-dir"; mkdir -p "$RELD"
tm new-session -d -s tatest-plain -c "$RELD" 'sleep 600' >/dev/null 2>&1
clear_out
rline=$( cd "$ROOT/personal" && run --new --detach plain-dir personal 2>/dev/null ); rc=$?
rpane=${rline%%	*}
ok "a detached start in a relative directory succeeds" 0 "$rc"
ok "...in the directory it names" "$(cd -P "$RELD" && pwd)" "$(tm display -p -t "$rpane" '#{pane_current_path}' 2>/dev/null)"
ok "...in the session that owns that directory" tatest-plain "$(tm display -p -t "$rpane" '#{session_name}' 2>/dev/null)"

# ...and through a symlink: the agent starts in the physical directory, in the session that owns it.
ln -s plain-dir "$ROOT/personal/plain-link"
clear_out
lline=$( cd "$ROOT/personal" && run --new --detach plain-link personal 2>/dev/null ); rc=$?
lpane=${lline%%	*}
ok "a detached start through a symlink succeeds" 0 "$rc"
ok "...in the physical directory" "$RELD" "$(tm display -p -t "$lpane" '#{pane_current_path}' 2>/dev/null)"
ok "...in the session that owns the physical directory" tatest-plain "$(tm display -p -t "$lpane" '#{session_name}' 2>/dev/null)"
tm kill-session -t '=tatest-plain:' >/dev/null 2>&1

# ---------------------------------------------------------------------------
t "N1. --new takes --brief, --model and --effort, and refuses what cannot carry them"
# ---------------------------------------------------------------------------
NB="$ROOT/new-brief.md"; printf 'do the thing\n' >"$NB"
nwins() { tm list-windows -a -F x 2>/dev/null | wc -l | tr -d ' '; }
clear_out
nline=$(run --new --effort=high --detach --brief "$NB" --model opus "$PERS" personal 2>/dev/null); rc=$?
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "N1 a brief, a model and an effort in any order: exit 0" 0 "$rc"
has "N1 the first prompt is the sentence with the absolute path" "Read your brief at $(cd -P "$ROOT" && pwd)/new-brief.md and carry it out." "$(field ARGS "$f")"
has "N1 the model reaches the command line" "--model opus" "$(field ARGS "$f")"
has "N1 the effort reaches the command line" "--effort high" "$(field ARGS "$f")"
ok "N1 the account and the directory are still the ones asked for" "$HOME/.claude-personal $PERS" "$(field CFG "$f") $(field PWD "$f")"
ok "N1 the brief is where it was and nothing was copied" "do the thing 0" "$(cat "$NB") $(ls "$STATE/briefs" 2>/dev/null | wc -l | tr -d ' ')"

clear_out
( cd "$ROOT" && run --new --detach --brief=new-brief.md --model=sonnet "$PERS" personal >/dev/null 2>&1 ); rc=$?
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "N1 a relative brief written with = : exit 0" 0 "$rc"
has "N1 ...is told as an absolute path" "Read your brief at $(cd -P "$ROOT" && pwd)/new-brief.md and carry it out." "$(field ARGS "$f")"
has "N1 ...and the model written with = reaches the command line" "--model sonnet" "$(field ARGS "$f")"
hasnt "N1 ...with no effort given there is none" "--effort" "$(field ARGS "$f")"

clear_out
run --new --detach "$PERS" personal >/dev/null 2>&1
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
hasnt "N1 a start with none of the three has no prompt" "Read your brief" "$(field ARGS "$f")"
ok "N1 ...and its command line is the old one" "--dangerously-skip-permissions" "$(field ARGS "$f")"

# A brief whose name holds a space, quotes, a dollar and a backtick reaches the command whole.
clear_out
WB="$ROOT/we ird'\"\$\`.md"; printf 'x\n' >"$WB"
run --new --detach --brief "$WB" "$PERS" personal >/dev/null 2>&1; rc=$?
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "N1 a brief with an odd name: exit 0" 0 "$rc"
has "N1 ...is told with its name intact" "Read your brief at $(cd -P "$ROOT" && pwd)/we ird'\"\$\`.md and carry it out." "$(field ARGS "$f")"

# --detach after the positionals counts too: the window is made and not selected.
clear_out
nline=$(run --new "$PERS" personal --detach 2>/dev/null); rc=$?
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
pane="%${f##*/}"; pane=${pane%.out}
ok "N1 --detach after the positionals: exit 0" 0 "$rc"
ok "N1 ...prints the pane line" "$pane	$(tm display -p -t "$pane" '#{session_name}:#{window_index}' 2>/dev/null)" "$nline"
ok "N1 ...and its window is not selected" 0 "$(tm display -p -t "$pane" '#{window_active}' 2>/dev/null)"

new_refused() {  # <name> <exit code> <word on stderr> <--new arguments…>
  local nm=$1 want=$2 word=$3 w rc
  shift 3
  clear_out
  w=$(nwins)
  run_bounded --new "$@"; rc=$?
  ok "N1 $nm: exit $want" "$want" "$rc"
  has "N1 $nm: the reason is on stderr" "$word" "$(cat "$BOUNDED_ERR")"
  sleep 1
  ok "N1 $nm: no window, nothing started" "$w 0" "$(nwins) $(ls "$OUT"/*.out 2>/dev/null | wc -l | tr -d ' ')"
}
new_refused "a brief that does not exist" 1 "tagents: --brief \"$ROOT/none.md\" is not a readable file" --detach --brief "$ROOT/none.md" "$PERS" personal
new_refused "a brief that is a directory" 1 "is not a readable file" --detach --brief "$ROOT" "$PERS" personal
new_refused "a brief with no value" 1 "tagents: --brief needs a value" --detach "$PERS" personal --brief
new_refused "a model with a space" 1 "\"opus extra\" is not a model" --detach --model 'opus extra' "$PERS" personal
new_refused "a model that starts with a dash" 1 "not a model" --detach --model=--evil "$PERS" personal
new_refused "an effort that is none" 1 "\"turbo\" is not an effort" --detach --effort turbo "$PERS" personal
# No rule matches $NOR: the dialog would run in a popup that loses the options, so a launch that carries one is refused, with or without --detach.
ok "N1 the rules ask for this directory" ask "$(run --profile-for "$NOR" 2>/dev/null)"
new_refused "rules that ask, and a brief" 2 "--brief, --model or --effort opens no dialog" --brief "$NB" "$NOR"
new_refused "rules that ask, and a model" 2 "--brief, --model or --effort opens no dialog" --model opus "$NOR"
new_refused "rules that ask, and an effort" 2 "--brief, --model or --effort opens no dialog" --effort max "$NOR"
new_refused "a profile that is ask, and a brief" 2 "--brief, --model or --effort opens no dialog" --brief "$NB" "$PERS" ask

# ---------------------------------------------------------------------------
t "P1. project new: a session, a main chat in exactly the directory, a record"
# ---------------------------------------------------------------------------
PJ="$ROOT/personal/repo/packages/app"; mkdir -p "$PJ"
PJF="$STATE/projects.tsv"
clear_out
pline=$(run project new "$PJ" 2>"$OUT/p1.err"); prc=$?
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
pn=${f##*/}; pn=%${pn%.out}
ok "exit 0" 0 "$prc"
ok "it starts in that directory and not at the repository root" "$PJ" "$(field PWD "$f")"
has "the chat is named after the project" "-n app" "$(field ARGS "$f")"
ok "role" main "$(field TA_ROLE "$f")"
ok "project" app "$(field TA_PROJECT "$f")"
ok "address" app "$(field TA_ADDR "$f")"
ok "a tmux session of that name exists" yes "$(tm has-session -t =app 2>/dev/null && echo yes || echo no)"
ok "the record is name, home, session, profile" "app${TAB}$PJ${TAB}app${TAB}personal" "$(cat "$PJF" 2>/dev/null)"
ok "the session's default directory is the home" "app${TAB}$PJ" "$(grep '^app'"$TAB" "$STATE/session-dirs.tsv" 2>/dev/null)"
ok "stdout is the name, the pane and where it is" \
   "app${TAB}$pn${TAB}app:$(tm display -p -t "$pn" '#{window_index}' 2>/dev/null)" "$pline"

# ---------------------------------------------------------------------------
t "P2. project new: names"
# ---------------------------------------------------------------------------
PJBEFORE=$(cat "$PJF")
nsess=$(tm list-sessions -F x | wc -l | tr -d ' ')
long=$(printf 'n%.0s' $(seq 1 41))
run project new "$PJ" 'bad name' >/dev/null 2>"$OUT/p2a.err"; rc1=$?
run project new "$PJ" "$long" >/dev/null 2>"$OUT/p2b.err"; rc2=$?
ok "a name with a space is refused" 1 "$rc1"
ok "a name of 41 characters is refused" 1 "$rc2"
ok "...and nothing was created" "$nsess $PJBEFORE" "$(tm list-sessions -F x | wc -l | tr -d ' ') $(cat "$PJF")"
run project new "$PJ" app >/dev/null 2>"$OUT/p2c.err"; rc3=$?
ok "a name that is a project already is refused" 1 "$rc3"
has "...with the reason" "app" "$(cat "$OUT/p2c.err")"
ok "...and the first project is as it was" "$PJBEFORE" "$(cat "$PJF")"
run project new "$PJ" tatest-proj >/dev/null 2>"$OUT/p2d.err"; rc4=$?
ok "a name that is a plain tmux session is refused" 1 "$rc4"
ok "...and no record was added" "$PJBEFORE" "$(cat "$PJF")"
run project new "$PJ" -x >/dev/null 2>"$OUT/p2e.err"; rc5=$?
ok "a name that starts with a dash is refused" 1 "$rc5"
has "...with a reason" "dash" "$(cat "$OUT/p2e.err")"
ok "...and no session and no record were made" "$nsess $PJBEFORE" "$(tm list-sessions -F x | wc -l | tr -d ' ') $(cat "$PJF")"
run project new "$ROOT/no-such-dir" nodir >/dev/null 2>&1
ok "a directory that does not exist is refused, and leaves no record" "$PJBEFORE" "$(cat "$PJF")"

# ---------------------------------------------------------------------------
t "P3. project new: profiles"
# ---------------------------------------------------------------------------
clear_out
run project new "$NOR" p3a work >/dev/null 2>&1; rc=$?
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "an explicit profile starts the chat on its account" "<unset>" "$(field CFG "$f")"
ok "...and the record names it" "p3a${TAB}$NOR${TAB}p3a${TAB}work" "$(grep '^p3a'"$TAB" "$PJF")"
nsess=$(tm list-sessions -F x | wc -l | tr -d ' ')
run project new "$NOR" p3b personl >/dev/null 2>"$OUT/p3b.err"; rc=$?
ok "an unknown profile is refused" 1 "$rc"
ok "...before any session exists" "$nsess no" "$(tm list-sessions -F x | wc -l | tr -d ' ') $(tm has-session -t =p3b 2>/dev/null && echo yes || echo no)"
run project new "$NOR" p3c >/dev/null 2>"$OUT/p3c.err"; rc=$?
ok "a rule that says ask, with nobody to ask, exits 2" 2 "$rc"
ok "...and creates nothing" "$nsess no" "$(tm list-sessions -F x | wc -l | tr -d ' ') $(tm has-session -t =p3c 2>/dev/null && echo yes || echo no)"
ok "...and leaves no record" 0 "$(grep -c '^p3[bc]'"$TAB" "$PJF")"

# ---------------------------------------------------------------------------
t "P4. a project named like the dashboard's own session"
# ---------------------------------------------------------------------------
tm new-session -d -s cockx -c "$NOR" 'sleep 600'
tm set -t '=cockx:' @tagents_cockpit 1 >/dev/null 2>&1
clear_out
run project new "$PJ" cockx >/dev/null 2>&1; rc=$?
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "exit 0" 0 "$rc"
ok "the session is cockx-p" yes "$(tm has-session -t =cockx-p 2>/dev/null && echo yes || echo no)"
ok "the record's third field says so" "cockx-p" "$(awk -F"$TAB" '$1 == "cockx" { print $3 }' "$PJF")"
ok "the address is the project's name" cockx "$(field TA_ADDR "$f")"
tm kill-session -t =cockx-p >/dev/null 2>&1; tm kill-session -t =cockx >/dev/null 2>&1

# ---------------------------------------------------------------------------
t "P5. a directory with a space and a letter outside ASCII"
# ---------------------------------------------------------------------------
PJ5="$ROOT/personal/repo/pa th é"; mkdir -p "$PJ5"
clear_out
pline=$(run project new "$PJ5" p5 2>/dev/null); rc=$?
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
pn=${f##*/}; pn=%${pn%.out}
ok "exit 0" 0 "$rc"
ok "it starts there" "$PJ5" "$(field PWD "$f")"
ok "role and address" "main p5" "$(field TA_ROLE "$f") $(field TA_ADDR "$f")"
ok "the record holds the directory whole" "p5${TAB}$PJ5${TAB}p5${TAB}personal" "$(grep '^p5'"$TAB" "$PJF")"
ok "stdout names the pane" "p5${TAB}$pn${TAB}p5:$(tm display -p -t "$pn" '#{window_index}' 2>/dev/null)" "$pline"

# ---------------------------------------------------------------------------
t "P6. a restart passes the role again, and no -n"
# ---------------------------------------------------------------------------
mkdir -p "$STATE/tree"
printf 'main\tapp\tapp\t\n' >"$STATE/tree/sid-main-1"
clear_out
RP6=$(tm new-window -d -t tatest-proj: -P -F '#{pane_id}' -c "$PERS" 2>/dev/null)
sleep 0.3
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
  "$(date +%s)" done "sid-main-1" "$PJ" "" "closed" "$HOME/.claude-personal" >"$STATE/${RP6#%}.tsv"
run --act open "$RP6" dead sid-main-1 "$PJ"
f=$(waitout) || { echo "  FAIL nothing resumed"; fail=$((fail+1)); f=/dev/null; }
has "a resume of that session" "--resume sid-main-1" "$(field ARGS "$f")"
hasnt "...without a new name" "-n " "$(field ARGS "$f")"
ok "...as the main chat again" "main app app" "$(field TA_ROLE "$f") $(field TA_PROJECT "$f") $(field TA_ADDR "$f")"
clear_out
RP6b=$(tm new-window -d -t tatest-proj: -P -F '#{pane_id}' -c "$PERS" 2>/dev/null)
sleep 0.3
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
  "$(date +%s)" done "sid-plain-1" "$PERS" "" "closed" "$HOME/.claude-personal" >"$STATE/${RP6b#%}.tsv"
run --act open "$RP6b" dead sid-plain-1 "$PERS"
f=$(waitout) || { echo "  FAIL nothing resumed"; fail=$((fail+1)); f=/dev/null; }
ok "a chat with no tree file is resumed without a role" "<unset>" "$(field TA_ROLE "$f")"

# ---------------------------------------------------------------------------
t "P7. a project whose session is gone: enter brings the main chat back"
# ---------------------------------------------------------------------------
PJ7="$ROOT/personal/repo/p7"; mkdir -p "$PJ7"
run project new "$PJ7" p7 pt >/dev/null 2>&1
sleep 0.5
tm kill-session -t =p7 >/dev/null 2>&1
# a transcript of a main chat of p7 on the project's account, and its tree file
mkdir -p "$ROOT/cfg-pt/projects/x"; : >"$ROOT/cfg-pt/projects/x/sid-p7-1.jsonl"
printf 'main\tp7\tp7\t\n' >"$STATE/tree/sid-p7-1"
clear_out
run --act open "p:p7" "" "" "" >/dev/null 2>&1; rc=$?
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "exit 0" 0 "$rc"
ok "the session is back" yes "$(tm has-session -t =p7 2>/dev/null && echo yes || echo no)"
has "the chat is a resume of its last session" "--resume sid-p7-1" "$(field ARGS "$f")"
ok "...as the main chat" "main p7 p7" "$(field TA_ROLE "$f") $(field TA_PROJECT "$f") $(field TA_ADDR "$f")"
ok "...in the home" "$PJ7" "$(field PWD "$f")"
# no transcript: a new main chat under the same name
tm kill-session -t =p7 >/dev/null 2>&1
rm -f "$ROOT/cfg-pt/projects/x/sid-p7-1.jsonl"
clear_out
run --act open "p:p7" "" "" "" >/dev/null 2>&1
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
has "with no transcript the chat is new and named" "-n p7" "$(field ARGS "$f")"
hasnt "...and not a resume" "--resume" "$(field ARGS "$f")"
# the home directory gone
tm kill-session -t =p7 >/dev/null 2>&1
mv "$PJ7" "$PJ7.gone"
clear_out
run --act open "p:p7" "" "" "" >/dev/null 2>"$OUT/p7.err"; rc=$?
sleep 0.5
ok "a home that is gone is refused" 1 "$rc"
ok "...and nothing was created" "no 0" "$(tm has-session -t =p7 2>/dev/null && echo yes || echo no) $(ls "$OUT"/*.out 2>/dev/null | wc -l | tr -d ' ')"
mv "$PJ7.gone" "$PJ7"

# ---------------------------------------------------------------------------
t "P8. project forget"
# ---------------------------------------------------------------------------
PJ8="$ROOT/personal/repo/p8"; mkdir -p "$PJ8"
run project new "$PJ8" p8 pt >/dev/null 2>&1
sleep 0.5
printf 'main\tp8\tp8\t\n' >"$STATE/tree/sid-p8-1"
mkdir -p "$ROOT/cfg-pt/projects/y"; : >"$ROOT/cfg-pt/projects/y/sid-p8-1.jsonl"
SDBEFORE=$(cat "$STATE/session-dirs.tsv")
run project forget p8 >/dev/null 2>"$OUT/p8.err"; rc=$?
ok "refused while the main chat runs" 1 "$rc"
ok "...and the record is still there" 1 "$(grep -c '^p8'"$TAB" "$PJF")"
tm kill-session -t =p8 >/dev/null 2>&1
run project forget p8 >/dev/null 2>&1; rc=$?
ok "forgotten once it does not" 0 "$rc"
ok "...the record is gone" 0 "$(grep -c '^p8'"$TAB" "$PJF")"
ok "...the session's directory is kept" "$SDBEFORE" "$(cat "$STATE/session-dirs.tsv")"
ok "...the tree file is kept" yes "$([ -e "$STATE/tree/sid-p8-1" ] && echo yes || echo no)"
ok "...the transcript is kept" yes "$([ -e "$ROOT/cfg-pt/projects/y/sid-p8-1.jsonl" ] && echo yes || echo no)"
run project forget nosuch >/dev/null 2>&1; rc=$?
ok "an unknown project is refused" 1 "$rc"
run project >/dev/null 2>&1; rc=$?
ok "a bare word is a usage line and exit 1" 1 "$rc"

# ---------------------------------------------------------------------------
t "D1-D5. the new-project dialog: a typed path, a picked row, a typed path that is nothing"
# ---------------------------------------------------------------------------
# No terminal: fzf runs in its filter mode (the text it is given is the query), and the name line comes on stdin.
dialog() {  # <query> <name line> — the dialog, and its exit code in $rc
  env TMUX="$SOCK,0,0" FZF_DEFAULT_OPTS="--filter=$1" bash "$TA" --ask-project "$ROOT" >/dev/null 2>"$OUT/d.err" <<<"$2"; rc=$?
  sleep 0.5
}
home_of() { awk -F"$TAB" -v n="$1" '$1 == n { print $2 }' "$PJF"; }
D1="$ROOT/personal/d1/fresh/path"; mkdir -p "$D1"
clear_out
dialog "$D1" "d1proj"
ok "D1 a typed path that is in no row makes the project" "$D1" "$(home_of d1proj)"
f=$(waitout) || f=/dev/null
ok "D1 ...and its main chat runs there" "$D1" "$(field PWD "$f")"
D2="$ROOT/personal/d2/dirname"; mkdir -p "$D2"
dialog "$D2" ""
ok "D2 an empty name is the directory's own" "$D2" "$(home_of dirname)"
# A chat whose directory is a row of the list: the main chat of this project.
D3="$ROOT/personal/d3/zqxrepo"; mkdir -p "$D3"
run project new "$D3" d3seed >/dev/null 2>&1
sleep 0.5
dialog "zqxrepo" "d3proj"
ok "D3 a typed text that is no directory picks the row it matches" "$D3" "$(home_of d3proj)"
# A typed directory that has a row under it.
D4="$ROOT/personal/d4"; mkdir -p "$D4/zqyrepo"
run project new "$D4/zqyrepo" d4seed >/dev/null 2>&1
sleep 0.5
dialog "$D4" "d4proj"
ok "D4 a typed directory wins over a row under it" "$D4" "$(home_of d4proj)"
before=$(wc -l <"$PJF" | tr -d ' '); wins=$(tm list-windows -a | wc -l | tr -d ' ')
dialog "no/such/zqwdir" "d5proj"
ok "D5 a typed text that is nothing exits 1" 1 "$rc"
has "D5 ...and the refusal names what was typed" "no/such/zqwdir is not a directory" "$(tm show-messages 2>/dev/null)"
ok "D5 ...adds no line to projects.tsv and opens no window" "$before $wins" "$(wc -l <"$PJF" | tr -d ' ') $(tm list-windows -a | wc -l | tr -d ' ')"

# ---------------------------------------------------------------------------
t "S1. spawn: a lead from the main chat"
# ---------------------------------------------------------------------------
BRIEFS="$STATE/briefs"
SPDIR="$ROOT/personal/repo/packages/feature"; mkdir -p "$SPDIR"
SPSRC="$ROOT/brief src"; mkdir -p "$SPSRC"
printf '# the brief\nDo the thing.\n' >"$SPSRC/lead.md"
SPM=$(tm list-panes -t =app -F '#{pane_id}' | head -1)
printf '%s\tworking\tsid-app-main\t%s\t\t\t%s\n' "$(date +%s)" "$PJ" "$HOME/.claude-personal" >"$STATE/${SPM#%}.tsv"
printf 'main\tapp\tapp\t\t\n' >"$STATE/tree/sid-app-main"
# <pane> <spawn arguments…>: spawn run from the shell of a chat
spawn_as() { local p=$1; shift; TMUX_PANE=$p run spawn "$@"; }
close_as() { local p=$1; shift; TMUX_PANE=$p run close "$@"; }
nwin() { tm list-windows -t "=${1:-app}:" -F x 2>/dev/null | wc -l | tr -d ' '; }
nbrief() { ls "$BRIEFS" 2>/dev/null | wc -l | tr -d ' '; }
cur_win() { tm display -p -t =app: '#{window_id}'; }
clear_out
w0=$(cur_win); n0=$(nwin)
sline=$(spawn_as "$SPM" --role lead --title 'SAL-123 report editing' --brief "$SPSRC/lead.md" --dir "$SPDIR" 2>"$OUT/s1.err"); src=$?
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
LEADP=${f##*/}; LEADP=%${LEADP%.out}
LEADA=app-sal-123-report-editing
ok "S1 exit 0" 0 "$src"
ok "S1 it starts in the directory given" "$SPDIR" "$(field PWD "$f")"
has "S1 named by its address" "-n $LEADA" "$(field ARGS "$f")"
has "S1 the first prompt points at the brief copy" "Read your brief at $STATE/briefs/$LEADA.md and carry it out." "$(field ARGS "$f")"
hasnt "S1 a lead gets no --model" "--model" "$(field ARGS "$f")"
hasnt "S1 a lead with no --effort gets none" "--effort" "$(field ARGS "$f")"
ok "S1 the prompt is exactly one argument: the flag, -n, the name, the prompt" "4 Read your brief at $STATE/briefs/$LEADA.md and carry it out." "$(field NARGS "$f") $(field ARG4 "$f")"
ok "S1 role, project, parent, title" "lead app app SAL-123 report editing" "$(field TA_ROLE "$f") $(field TA_PROJECT "$f") $(field TA_PARENT "$f") $(field TA_TITLE "$f")"
ok "S1 its address" "$LEADA" "$(field TA_ADDR "$f")"
ok "S1 the window is in the project's session" app "$(sess_of_out "$f")"
ok "S1 ...and one window was added" "$((n0 + 1))" "$(nwin)"
ok "S1 ...and the current window did not change" "$w0" "$(cur_win)"
orig=$(cat "$SPSRC/lead.md")
cp1="$BRIEFS/$LEADA.md"
ok "S1 the brief copy starts with the original" "$orig" "$(head -c ${#orig} "$cp1" 2>/dev/null)"
ok "S1 ...then a rule" 1 "$(grep -c '^---$' "$cp1" 2>/dev/null)"
ok "S1 ...and the three paragraphs of a lead" "1 1 1" "$(grep -c '^You were started by `app`, a Claude Code session on this machine, as a lead of the project `app`. Your own address is `'"$LEADA"'`.$' "$cp1") $(grep -c '^When you are done, when you have failed, or when you need a decision only `app` can make, send it one message with the SendMessage tool (to: `app`)\.' "$cp1") $(grep -c '^You may start workers of your own with `tagents spawn --role worker --title <text> --brief <file>` and end one with `tagents close <address>`\.' "$cp1")"
ok "S1 stdout is the address, the pane and where it is" \
   "$LEADA${TAB}$LEADP${TAB}app:$(tm display -p -t "$LEADP" '#{window_index}' 2>/dev/null)" "$sline"

# ---------------------------------------------------------------------------
t "S2. spawn: a worker from that lead, and its model"
# ---------------------------------------------------------------------------
printf '%s\tworking\tsid-lead\t%s\t\t\t%s\n' "$(date +%s)" "$SPDIR" "$HOME/.claude-personal" >"$STATE/${LEADP#%}.tsv"
printf 'lead\tapp\t%s\tapp\tSAL-123 report editing\n' "$LEADA" >"$STATE/tree/sid-lead"
printf '# worker brief\n' >"$SPSRC/worker.md"
clear_out
spawn_as "$LEADP" --role worker --title 'fix the toolbar' --brief "$SPSRC/worker.md" >/dev/null 2>"$OUT/s2.err"; rc=$?
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
WORKP=${f##*/}; WORKP=%${WORKP%.out}
WORKA=$LEADA-fix-the-toolbar
ok "S2 exit 0" 0 "$rc"
ok "S2 the address is the lead's plus the slug" "$WORKA" "$(field TA_ADDR "$f")"
ok "S2 the parent is the lead" "worker $LEADA" "$(field TA_ROLE "$f") $(field TA_PARENT "$f")"
has "S2 a worker runs on sonnet by default" "--model sonnet" "$(field ARGS "$f")"
ok "S2 the footer has two paragraphs" "1 1 0" "$(grep -c '^You were started by `'"$LEADA"'`' "$BRIEFS/$WORKA.md") $(grep -c '^When you are done' "$BRIEFS/$WORKA.md") $(grep -c '^You may start workers' "$BRIEFS/$WORKA.md")"
has "S2 ...and the parent in it is the lead" "send it one message with the SendMessage tool (to: \`$LEADA\`)" "$(cat "$BRIEFS/$WORKA.md")"
printf '\n[projects]\nworker_model = "haiku"\n' >>"$CFG"
clear_out
spawn_as "$LEADP" --role worker --title 'second one' --brief "$SPSRC/worker.md" >/dev/null 2>&1
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
has "S2 worker_model in the config is used" "--model haiku" "$(field ARGS "$f")"
clear_out
spawn_as "$LEADP" --role worker --title 'third one' --brief "$SPSRC/worker.md" --model opus >/dev/null 2>&1
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
has "S2 --model wins" "--model opus" "$(field ARGS "$f")"
hasnt "S2 ...alone" "haiku" "$(field ARGS "$f")"
hasnt "S2 no --effort given, none on the command line" "--effort" "$(field ARGS "$f")"
clear_out
spawn_as "$LEADP" --role worker --title 'fourth one' --brief "$SPSRC/worker.md" --effort xhigh >/dev/null 2>&1
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
has "S2 --effort xhigh reaches the command line" "--effort xhigh" "$(field ARGS "$f")"
clear_out
spawn_as "$LEADP" --role worker --title 'fifth one' --brief "$SPSRC/worker.md" --effort=max >/dev/null 2>&1
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
has "S2 --effort=max spelling reaches the command line" "--effort max" "$(field ARGS "$f")"
# the config back as it was
awk '/^\[projects\]$/ { skip = 1 } !skip { print }' "$CFG" >"$CFG.new" && mv "$CFG.new" "$CFG"

# ---------------------------------------------------------------------------
t "S3. spawn: refusals leave no window and no brief copy"
# ---------------------------------------------------------------------------
refused() {  # <name> <exit code> <word on stderr> <pane or -> <spawn arguments…>
  local nm=$1 want=$2 word=$3 pane=$4 w b rc
  shift 4
  w=$(nwin); b=$(nbrief)
  if [ "$pane" = - ]; then run spawn "$@" >/dev/null 2>"$OUT/ref.err"; rc=$?
  else spawn_as "$pane" "$@" >/dev/null 2>"$OUT/ref.err"; rc=$?; fi
  ok "S3 $nm: exit $want" "$want" "$rc"
  has "S3 $nm: the reason is on stderr" "$word" "$(cat "$OUT/ref.err")"
  ok "S3 $nm: no window, no brief copy" "$w $b" "$(nwin) $(nbrief)"
}
SPNOTREE=$(tm new-window -d -t =app: -P -F '#{pane_id}' -c "$PJ" 2>/dev/null)
printf '%s\tworking\tsid-plain\t%s\t\t\t%s\n' "$(date +%s)" "$PJ" "$HOME/.claude-personal" >"$STATE/${SPNOTREE#%}.tsv"
printf 'worker\tapp\tapp-x-y\t%s\tx\n' "$LEADA" >"$STATE/tree/sid-fakeworker"
SPWORKREC=$(tm new-window -d -t =app: -P -F '#{pane_id}' -c "$PJ" 2>/dev/null)
printf '%s\tworking\tsid-fakeworker\t%s\t\t\t%s\n' "$(date +%s)" "$PJ" "$HOME/.claude-personal" >"$STATE/${SPWORKREC#%}.tsv"
refused "no TMUX_PANE" 3 tmux - --role lead --title t --brief "$SPSRC/lead.md"
refused "a caller with no tree file" 1 "main chat or a lead" "$SPNOTREE" --role lead --title t --brief "$SPSRC/lead.md"
refused "a worker spawning" 1 "worker" "$SPWORKREC" --role worker --title t --brief "$SPSRC/lead.md"
refused "a lead asking for a lead" 1 "lead" "$LEADP" --role lead --title t --brief "$SPSRC/lead.md"
refused "a role that is neither" 1 "role" "$SPM" --role boss --title t --brief "$SPSRC/lead.md"
refused "no title" 1 "title" "$SPM" --role lead --brief "$SPSRC/lead.md"
refused "a title of blanks" 1 "title" "$SPM" --role lead --title '   ' --brief "$SPSRC/lead.md"
refused "a brief that does not exist" 1 "brief" "$SPM" --role lead --title t --brief "$SPSRC/none.md"
refused "a --dir that is no directory" 1 "$SPSRC/nodir is not a directory" "$SPM" --role lead --title t --brief "$SPSRC/lead.md" --dir "$SPSRC/nodir"
refused "a model that starts with a dash" 1 "not a model" "$SPM" --role lead --title t --brief "$SPSRC/lead.md" --model --evil
refused "a model with a space" 1 "not a model" "$SPM" --role lead --title t --brief "$SPSRC/lead.md" --model 'opus extra'
refused "a model with a semicolon" 1 "not a model" "$SPM" --role worker --title t --brief "$SPSRC/lead.md" --model 'a;b'
refused "an effort that is none" 1 "\"turbo\" is not an effort" "$SPM" --role lead --title t --brief "$SPSRC/lead.md" --effort turbo
refused "an effort given with =" 1 "\"xhigher\" is not an effort" "$SPM" --role worker --title t --brief "$SPSRC/lead.md" --effort=xhigher
tm kill-window -t "$SPNOTREE" 2>/dev/null; tm kill-window -t "$SPWORKREC" 2>/dev/null
rm -f "$STATE/${SPNOTREE#%}.tsv" "$STATE/${SPWORKREC#%}.tsv"

# ---------------------------------------------------------------------------
t "S4. spawn: the same title twice"
# ---------------------------------------------------------------------------
clear_out
spawn_as "$SPM" --role lead --title 'SAL-123 report editing' --brief "$SPSRC/lead.md" >/dev/null 2>&1; rc=$?
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
S4P=${f##*/}; S4P=%${S4P%.out}
ok "S4 exit 0" 0 "$rc"
ok "S4 the second address ends in -2" "$LEADA-2" "$(field TA_ADDR "$f")"
ok "S4 ...and has a brief copy of its own" yes "$([ -s "$BRIEFS/$LEADA-2.md" ] && echo yes || echo no)"
tm kill-pane -t "$S4P" 2>/dev/null

# ---------------------------------------------------------------------------
t "S5. spawn: a title and a path with every kind of character"
# ---------------------------------------------------------------------------
ODD='it'"'"'s a "quoted" tést #1 $HOME `x` \ end'
SPSRC5="$ROOT/brief dir ü"; mkdir -p "$SPSRC5"; printf 'odd brief\n' >"$SPSRC5/the brief.md"
clear_out
spawn_as "$SPM" --role lead --title "$ODD" --brief "$SPSRC5/the brief.md" >/dev/null 2>"$OUT/s5.err"; rc=$?
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "S5 exit 0" 0 "$rc"
ok "S5 the title arrives character for character" "$ODD" "$(field TA_TITLE "$f")"
has "S5 the prompt arrives whole" "carry it out." "$(field ARGS "$f")"
ok "S5 ...as one argument, the fourth and last" "4 yes" "$(field NARGS "$f") $([ "$(field ARG4 "$f")" = "Read your brief at $STATE/briefs/$(field TA_ADDR "$f").md and carry it out." ] && echo yes || echo no)"
ok "S5 ...with a brief copy that holds the odd brief" 1 "$(grep -l '^odd brief$' "$BRIEFS"/*.md 2>/dev/null | wc -l | tr -d ' ')"
clear_out
spawn_as "$SPM" --role lead --title "$(printf 'a\tb\nc')" --brief "$SPSRC/lead.md" >/dev/null 2>&1
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "S5 tabs and newlines in a title become spaces" "a b c" "$(field TA_TITLE "$f")"
clear_out
long=$(printf 'w%.0s' $(seq 1 100))
spawn_as "$SPM" --role lead --title "$long" --brief "$SPSRC/lead.md" >/dev/null 2>&1
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "S5 a title is cut at 80 characters" 80 "$(printf '%s' "$(field TA_TITLE "$f")" | wc -c | tr -d ' ')"
ok "S5 ...and the slug of its address at 24" "app-$(printf 'w%.0s' $(seq 1 24))" "$(field TA_ADDR "$f")"

# ---------------------------------------------------------------------------
t "ML1-ML6. the right-click menu: its items per kind of row, its labels, and New lead"
# ---------------------------------------------------------------------------
tm new-session -d -s plainml -c "$ROOT" 2>/dev/null
MLPLAIN=$(tm list-panes -t =plainml: -F '#{pane_id}' | head -1)
MLWIN=$(tm display -p -t "$SPM" '#{window_id}')
# The names of the items, one line, the runs of spaces squeezed and a separator as an empty word between two bars.
mlnames() {  # <pane> <state> <line> [env…]
  local p=$1 st=$2 ln=$3; shift 3
  env TMUX="$SOCK,0,0" "$@" bash "$TA" --menu-argv 4242 %9 "$p" "$st" sid-x "$ROOT" "$ln" | awk 'NR % 3 == 1' | tr -s ' ' | paste -sd'|' -
}
ok "ML1 a live chat of a project: its own verbs, the making verbs with New lead, kill last, the keys window" \
   "open enter|join beside ctrl-s|go to ctrl-g|send a line ctrl-e|rename ctrl-r|undock ctrl-u|preview ctrl-v||new agent ctrl-n|new agent on account ctrl-p|new lead ctrl-z|shell ctrl-a|set directory ctrl-d|new project +||kill ctrl-x||all keys ?" \
   "$(mlnames "$SPM" working '')"
ok "ML1 a live chat in no project is not offered New lead" "" "$(mlnames "$MLPLAIN" working '' | grep -o 'new lead')"
ok "ML2 a closed chat: resume, resume beside, forget" "resume enter|resume beside ctrl-s||forget ctrl-x||all keys ?" "$(mlnames "$SPM" dead '')"
ok "ML2 a headless session: preview and forget" "preview ctrl-v||forget ctrl-x||all keys ?" "$(mlnames %s-abc working '')"
ok "ML2 a dimmed window row: open, go to, close window" "open enter|go to ctrl-g||close window ctrl-x||all keys ?" "$(mlnames "$MLWIN" none '')"
ok "ML2 the header of a session in a project: no kill, New lead among the making verbs" \
   "open enter|go to ctrl-g||new agent ctrl-n|new agent on account ctrl-p|new lead ctrl-z|shell ctrl-a|set directory ctrl-d|new project +||all keys ?" \
   "$(mlnames "$SPM" working '▾ app')"
# THE HEADER OF A PROJECT STANDS FOR ITS MAIN CHAT: its key and session id are the chat's, so its menu is the chat's, with New lead, and kill is the chat's too. A header of a plain session has no kill.
mkdir -p "$STATE/tree"; printf 'main\tapp\tapp\t\n' >"$STATE/tree/sid-x"
ok "ML7 the header of a project's main chat: the menu of a live chat, with New lead and kill" \
   "$(mlnames "$SPM" working '')" "$(mlnames "$SPM" working '▾ app')"
ok "ML7 ...and a closed main chat: resume, resume beside, New lead, forget" "resume enter|resume beside ctrl-s||new lead ctrl-z||forget ctrl-x||all keys ?" "$(mlnames "$SPM" dead '▾ app')"
ok "ML7 ...its item runs the verb as on the header, told by the triangle" "yes" "$(env TMUX="$SOCK,0,0" bash "$TA" --menu-argv 4242 %9 "$SPM" working sid-x "$ROOT" '▾ app' | grep -c "'▾'" | awk '{ print ($1 > 0) ? "yes" : "no" }')"
rm -f "$STATE/tree/sid-x"
ok "ML7 the header of a plain session holds no kill, no New lead" "" "$(mlnames "$MLPLAIN" working '▾ plainml' | grep -o 'kill\|new lead')"
ok "ML2 a project with no session: start the main chat, new project, forget" "start the main chat enter||new project +||forget project ctrl-x||all keys ?" "$(mlnames p:app none '')"
printf '[keys]\nkill = "ctrl-k"\nbeside = "ctrl-n"\n' >"$ROOT/ml-keys.toml"
ml=$(mlnames "$SPM" working '' TA_CONFIG="$ROOT/ml-keys.toml")
has "ML3 a remapped key is the one the label shows" "kill ctrl-k" "$ml"
has "ML3 a verb whose key an earlier verb took is unbound and shows no key" "join beside ctrl-n|go to ctrl-g|send a line ctrl-e|rename ctrl-r|undock ctrl-u|preview ctrl-v||new agent |new agent on account" "$ml"
printf '%s\n' "$(env TMUX="$SOCK,0,0" bash "$TA" --menu-argv 4242 %9 "$SPM" working sid-x "$ROOT" '' | sed -n 3p)" >"$OUT/ml-cmd.txt"
has "ML4 an item runs the verb through --menu-act with the list's port and pane" "--menu-act '4242' '%9' open '$SPM' 'working'" "$(cat "$OUT/ml-cmd.txt")"
ODDD="$ROOT/odd dir 'x' #1 \$HOME"
# The item's command through tmux's own parser and the shell: the program is swapped for a printf so what arrives is what the program would have been given.
env TMUX="$SOCK,0,0" bash "$TA" --menu-argv 4242 %9 "$SPM" working sid-x "$ODDD" '' | sed -n 3p | sed "s~^run-shell -b \"'[^']*'~run-shell \"printf '%s|'~; s~\"\$~ >'$OUT/rt.txt'\"~" >"$OUT/rt.conf"
rm -f "$OUT/rt.txt"; tm source-file "$OUT/rt.conf" 2>"$OUT/rt.err"
i=0; while [ ! -s "$OUT/rt.txt" ] && [ "$i" -lt 30 ]; do sleep 0.1; i=$((i+1)); done
ok "ML4 a directory with a quote, a #, a \$ and spaces reaches the program as one argument" "--menu-act|4242|%9|open|$SPM|working|sid-x|$ODDD||" "$(cat "$OUT/rt.txt" 2>/dev/null)"

# New lead from a row of the project: the same chat `tagents spawn --role lead` starts from the main chat's shell.
lead_fields() { printf '%s %s %s %s %s' "$(field TA_ROLE "$1")" "$(field TA_PROJECT "$1")" "$(field TA_PARENT "$1")" "$(field TA_TITLE "$1")" "$(field PWD "$1")"; }
printf 'one line brief\n' >"$SPSRC/ml.md"
clear_out
spawn_as "$SPM" --role lead --title 'ml title' --brief "$SPSRC/ml.md" --dir "$PJ" >/dev/null 2>&1
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
REFF=$(lead_fields "$f"); REFA=$(field TA_ADDR "$f"); REFN=$(field ARGS "$f")
clear_out
env TMUX="$SOCK,0,0" bash "$TA" --ask-lead "$SPM" >/dev/null 2>"$OUT/ml.err" <<<"ml title
one line brief"
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "ML5 the lead started from the list has the role, project, parent, title and directory of one from spawn" "$REFF" "$(lead_fields "$f")"
ok "ML5 ...and a numbered address of its own under the same title" "$REFA-2" "$(field TA_ADDR "$f")"
cp1="$BRIEFS/$REFA.md"; cp2="$BRIEFS/$(field TA_ADDR "$f").md"
ok "ML5 ...and a brief copy equal to spawn's but for the address" "$(sed "s/$REFA/ADDR/g" "$cp1")" "$(sed "s/$(field TA_ADDR "$f")/ADDR/g" "$cp2")"
has "ML5 ...which holds the one-line brief" "one line brief" "$(cat "$cp2")"
ok "ML5 ...and no brief file is left under the state dir" 0 "$(ls -A "$STATE" | grep -c '^\.lead-brief')"
clear_out
w=$(nwin); b=$(nbrief)
mv "$STATE/tree/sid-app-main" "$STATE/tree/sid-app-main.away"
run_bounded --act lead "$SPM" working sid-x "$ROOT"
has "ML6 no main chat running: refused on the status line" "the main chat of app is not running" "$(tm show-messages 2>/dev/null)"
ok "ML6 ...no window, no brief copy" "$w $b" "$(nwin) $(nbrief)"
mv "$STATE/tree/sid-app-main.away" "$STATE/tree/sid-app-main"
run_bounded --act lead "$MLPLAIN" working sid-x "$ROOT"
has "ML6 a row in no project: refused" "that row is in no project" "$(tm show-messages 2>/dev/null)"
ok "ML6 ...no window, no brief copy" "$w $b" "$(nwin) $(nbrief)"
tm kill-session -t =plainml 2>/dev/null

# ---------------------------------------------------------------------------
t "S6. close"
# ---------------------------------------------------------------------------
printf '%s\tdone\tsid-w1\t%s\t\t\t%s\n' "$(date +%s)" "$SPDIR" "$HOME/.claude-personal" >"$STATE/${WORKP#%}.tsv"
printf 'worker\tapp\t%s\t%s\tfix the toolbar\n' "$WORKA" "$LEADA" >"$STATE/tree/sid-w1"
npanes() { tm list-panes -a -F x | wc -l | tr -d ' '; }
np=$(npanes)
close_as "$LEADP" app >/dev/null 2>"$OUT/c1.err"; rc=$?
ok "S6 the lead closing main: exit 1" 1 "$rc"
has "S6 ...with the reason" "only a parent can close its descendants" "$(cat "$OUT/c1.err")"
close_as "$WORKP" "$LEADA" >/dev/null 2>&1; rc=$?
ok "S6 a worker closing its own lead: exit 1" 1 "$rc"
close_as "$SPM" no-such-chat >/dev/null 2>"$OUT/c2.err"; rc=$?
ok "S6 an unknown address: exit 1" 1 "$rc"
close_as "$SPM" app >/dev/null 2>&1; rc=$?
ok "S6 main closing itself: exit 1" 1 "$rc"
ok "S6 ...and none of them closed anything" "$np" "$(npanes)"
printf '%s\tworking\tsid-w1\t%s\t\t\t%s\n' "$(date +%s)" "$SPDIR" "$HOME/.claude-personal" >"$STATE/${WORKP#%}.tsv"
close_as "$SPM" "$LEADA" >/dev/null 2>"$OUT/c3.err"; rc=$?
ok "S6 a working chat under the target: exit 1" 1 "$rc"
has "S6 ...naming the chat" "$WORKA" "$(cat "$OUT/c3.err")"
ok "S6 ...and nothing closed" "$np" "$(npanes)"
printf '%s\tdone\tsid-w1\t%s\t\t\t%s\n' "$(date +%s)" "$SPDIR" "$HOME/.claude-personal" >"$STATE/${WORKP#%}.tsv"
printf '%s\tdone\tsid-lead\t%s\t\t\t%s\n' "$(date +%s)" "$SPDIR" "$HOME/.claude-personal" >"$STATE/${LEADP#%}.tsv"
: >"$OUT/killed.log"
# The records are read in the order of their file names, so the lead's must come first for the order of the two closes to come from the depth and not from the glob.
ok "S6 fixture: the worker's pane sorts after the lead's, as a file name" yes "$([[ ${LEADP#%} < ${WORKP#%} ]] && echo yes || echo no)"
close_as "$SPM" "$LEADA" >/dev/null 2>"$OUT/c4.err"; rc=$?
ok "S6 main closes a lead that has a worker: exit 0" 0 "$rc"
i=0; while [ "$(wc -l <"$OUT/killed.log" | tr -d ' ')" -lt 2 ] && [ "$i" -lt 20 ]; do i=$((i + 1)); sleep 0.25; done
ok "S6 the worker's pane went before the lead's" "$WORKP $LEADP" "$(paste -sd' ' "$OUT/killed.log")"
ok "S6 both panes are gone" "no no" "$(tm list-panes -a -F '#{pane_id}' | grep -qx -- "$WORKP" && echo yes || echo no) $(tm list-panes -a -F '#{pane_id}' | grep -qx -- "$LEADP" && echo yes || echo no)"
ok "S6 both tree files stay" "yes yes" "$([ -s "$STATE/tree/sid-w1" ] && echo yes || echo no) $([ -s "$STATE/tree/sid-lead" ] && echo yes || echo no)"
ok "S6 both brief copies stay" "yes yes" "$([ -s "$BRIEFS/$WORKA.md" ] && echo yes || echo no) $([ -s "$BRIEFS/$LEADA.md" ] && echo yes || echo no)"
# a working target is closed with --force
clear_out
spawn_as "$SPM" --role lead --title 'force me' --brief "$SPSRC/lead.md" >/dev/null 2>&1
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
FP=${f##*/}; FP=%${FP%.out}
printf '%s\tworking\tsid-force\t%s\t\t\t%s\n' "$(date +%s)" "$SPDIR" "$HOME/.claude-personal" >"$STATE/${FP#%}.tsv"
printf 'lead\tapp\tapp-force-me\tapp\tforce me\n' >"$STATE/tree/sid-force"
close_as "$SPM" app-force-me >/dev/null 2>"$OUT/c5.err"; rc=$?
ok "S6 a target in the state working: exit 1" 1 "$rc"
has "S6 ...naming it" "app-force-me" "$(cat "$OUT/c5.err")"
ok "S6 ...and its pane is still there" yes "$(tm list-panes -a -F '#{pane_id}' | grep -qx -- "$FP" && echo yes || echo no)"
close_as "$SPM" app-force-me --force >/dev/null 2>&1; rc=$?
sleep 0.3
ok "S6 with --force: exit 0" 0 "$rc"
ok "S6 ...and its pane is gone" no "$(tm list-panes -a -F '#{pane_id}' | grep -qx -- "$FP" && echo yes || echo no)"

# ---------------------------------------------------------------------------
t "S7. a worker resumed is still the lead's worker, with its title"
# ---------------------------------------------------------------------------
clear_out
RP7=$(tm new-window -d -t tatest-proj: -P -F '#{pane_id}' -c "$PERS" 2>/dev/null)
sleep 0.3
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
  "$(date +%s)" done "sid-w1" "$SPDIR" "" "closed" "$HOME/.claude-personal" >"$STATE/${RP7#%}.tsv"
run --act open "$RP7" dead sid-w1 "$SPDIR"
f=$(waitout) || { echo "  FAIL nothing resumed"; fail=$((fail+1)); f=/dev/null; }
has "S7 a resume of that session" "--resume sid-w1" "$(field ARGS "$f")"
hasnt "S7 ...without a new name" "-n " "$(field ARGS "$f")"
ok "S7 role, address and parent come back" "worker $WORKA $LEADA" "$(field TA_ROLE "$f") $(field TA_ADDR "$f") $(field TA_PARENT "$f")"
ok "S7 ...and the title" "fix the toolbar" "$(field TA_TITLE "$f")"

# ---------------------------------------------------------------------------
t "S5b. the prompt is one argument in a state directory with a space in its name"
# ---------------------------------------------------------------------------
STATE2="$ROOT/state two"; mkdir -p "$STATE2/tree"
cp "$PJF" "$STATE2/projects.tsv"
printf '%s\tworking\tsid-app-main\t%s\t\t\t%s\n' "$(date +%s)" "$PJ" "$HOME/.claude-personal" >"$STATE2/${SPM#%}.tsv"
printf 'main\tapp\tapp\t\t\n' >"$STATE2/tree/sid-app-main"
clear_out
TA_STATE_DIR="$STATE2" spawn_as "$SPM" --role lead --title 'spaced' --brief "$SPSRC/lead.md" >/dev/null 2>"$OUT/s5b.err"; rc=$?
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "S5b exit 0" 0 "$rc"
ok "S5b the prompt is the fourth and last argument, with the path whole" "4 Read your brief at $STATE2/briefs/app-spaced.md and carry it out." "$(field NARGS "$f") $(field ARG4 "$f")"
tm kill-pane -t "%$(basename "$f" .out)" 2>/dev/null

# ---------------------------------------------------------------------------
t "S8. an address is never handed out twice"
# ---------------------------------------------------------------------------
clear_out
spawn_as "$SPM" --role lead --title 'reuse me' --brief "$SPSRC/lead.md" >/dev/null 2>&1
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
RP8=${f##*/}; RP8=%${RP8%.out}
printf '%s\tdone\tsid-reuse\t%s\t\t\t%s\n' "$(date +%s)" "$SPDIR" "$HOME/.claude-personal" >"$STATE/${RP8#%}.tsv"
printf 'lead\tapp\tapp-reuse-me\tapp\treuse me\n' >"$STATE/tree/sid-reuse"
sum8=$(cksum <"$BRIEFS/app-reuse-me.md")
close_as "$SPM" app-reuse-me >/dev/null 2>&1
sleep 0.3
clear_out
spawn_as "$SPM" --role lead --title 'reuse me' --brief "$SPSRC/worker.md" >/dev/null 2>&1
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "S8 after a close the same title gets -2" app-reuse-me-2 "$(field TA_ADDR "$f")"
ok "S8 ...and the first brief copy is as it was" "$sum8" "$(cksum <"$BRIEFS/app-reuse-me.md")"
tm kill-pane -t "%$(basename "$f" .out)" 2>/dev/null
# two spawns with no hook event between them: neither chat has a record yet
clear_out
spawn_as "$SPM" --role lead --title 'twin' --brief "$SPSRC/lead.md" >/dev/null 2>&1
f1=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f1=/dev/null; }
a1=$(field TA_ADDR "$f1")
clear_out
spawn_as "$SPM" --role lead --title 'twin' --brief "$SPSRC/lead.md" >/dev/null 2>&1
f2=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f2=/dev/null; }
ok "S8 two spawns of one title with no event between get two addresses" "app-twin app-twin-2" "$a1 $(field TA_ADDR "$f2")"
tm kill-pane -t "%$(basename "$f2" .out)" 2>/dev/null; tm kill-pane -t "%$(basename "$f1" .out)" 2>/dev/null
# an address that is another project's name
printf 'app-clash\t%s\tapp-clash\t\n' "$PJ" >>"$PJF"
clear_out
spawn_as "$SPM" --role lead --title 'clash' --brief "$SPSRC/lead.md" >/dev/null 2>&1
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "S8 an address equal to a project's name gets -2" app-clash-2 "$(field TA_ADDR "$f")"
tm kill-pane -t "%$(basename "$f" .out)" 2>/dev/null
grep -v '^app-clash'"$TAB" "$PJF" >"$PJF.new"; mv "$PJF.new" "$PJF"
# a project named like a kept brief copy
printf 'kept\n' >"$BRIEFS/zz-taken.md"
w=$(tm list-sessions -F x | wc -l | tr -d ' '); pr=$(wc -l <"$PJF" | tr -d ' ')
run project new "$PERS" zz-taken >/dev/null 2>"$OUT/s8.err"; rc=$?
ok "S8 project new with the name of a brief copy: exit 1" 1 "$rc"
has "S8 ...with a reason" "zz-taken" "$(cat "$OUT/s8.err")"
ok "S8 ...and no session, no record" "$w $pr" "$(tm list-sessions -F x | wc -l | tr -d ' ') $(wc -l <"$PJF" | tr -d ' ')"

# ---------------------------------------------------------------------------
t "S9. a resume quotes what the tree file holds"
# ---------------------------------------------------------------------------
EVIL="x y;touch $ROOT/pwned #'q \$(touch $ROOT/pwned2)"
printf 'worker\tapp\t%s\t%s\tt9\n' "$EVIL" "$EVIL" >"$STATE/tree/sid-evil"
RP9=$(tm new-window -d -t tatest-proj: -P -F '#{pane_id}' -c "$PERS" 2>/dev/null)
sleep 0.3
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$(date +%s)" done "sid-evil" "$SPDIR" "" "closed" "$HOME/.claude-personal" >"$STATE/${RP9#%}.tsv"
clear_out
run --act open "$RP9" dead sid-evil "$SPDIR"
f=$(waitout) || { echo "  FAIL nothing resumed"; fail=$((fail+1)); f=/dev/null; }
ok "S9 the address and the parent come back character for character" "$EVIL|$EVIL" "$(field TA_ADDR "$f")|$(field TA_PARENT "$f")"
sleep 0.3
ok "S9 ...and nothing else ran" "no no" "$([ -e "$ROOT/pwned" ] && echo yes || echo no) $([ -e "$ROOT/pwned2" ] && echo yes || echo no)"

# ---------------------------------------------------------------------------
t "S10. close says which pane did not end, and ends the rest"
# ---------------------------------------------------------------------------
REALTMUX=$(command -v tmux)
mkdir -p "$ROOT/shim10"
printf '#!/bin/bash\nif [ "$1" = kill-pane ] && [ "$3" = "$TA_FAILKILL" ]; then exit 1; fi\nexec "%s" "$@"\n' "$REALTMUX" >"$ROOT/shim10/tmux"
chmod +x "$ROOT/shim10/tmux"
clear_out
spawn_as "$SPM" --role lead --title 'l10' --brief "$SPSRC/lead.md" >/dev/null 2>&1
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
L10=${f##*/}; L10=%${L10%.out}
printf '%s\tdone\tsid-l10\t%s\t\t\t%s\n' "$(date +%s)" "$SPDIR" "$HOME/.claude-personal" >"$STATE/${L10#%}.tsv"
printf 'lead\tapp\tapp-l10\tapp\tl10\n' >"$STATE/tree/sid-l10"
clear_out
spawn_as "$L10" --role worker --title 'w10' --brief "$SPSRC/worker.md" >/dev/null 2>&1
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
W10=${f##*/}; W10=%${W10%.out}
printf '%s\tdone\tsid-w10\t%s\t\t\t%s\n' "$(date +%s)" "$SPDIR" "$HOME/.claude-personal" >"$STATE/${W10#%}.tsv"
printf 'worker\tapp\tapp-l10-w10\tapp-l10\tw10\n' >"$STATE/tree/sid-w10"
sout=$(TA_FAILKILL="$W10" PATH="$ROOT/shim10:$PATH" close_as "$SPM" app-l10 2>"$OUT/c10.err"); rc=$?
sleep 0.3
ok "S10 a pane that would not end: exit 1" 1 "$rc"
has "S10 ...the address is on stderr" "app-l10-w10" "$(cat "$OUT/c10.err")"
ok "S10 ...the lead above it was still closed, and said so" "closed${TAB}app-l10" "$sout"
ok "S10 ...and the pane that did not end is still there, the lead's is gone" "yes no" "$(tm list-panes -a -F '#{pane_id}' | grep -qx -- "$W10" && echo yes || echo no) $(tm list-panes -a -F '#{pane_id}' | grep -qx -- "$L10" && echo yes || echo no)"
tm kill-pane -t "$W10" 2>/dev/null

# ---------------------------------------------------------------------------
t "T1-T8. tagents tree: the chats below the caller"
# ---------------------------------------------------------------------------
# <sid> <state> <detail> <age in seconds> <role> <address> <parent> <title>: a window running the stub, its record and its tree file, the pane in MK_PANE
mkchat() {
  MK_PANE=$(tm new-window -d -t tatest-proj: -P -F '#{pane_id}' -c "$PERS" "$BIN/claude" 2>/dev/null)
  printf '%s\t%s\t%s\t%s\t\t%s\t%s\n' "$(( $(date +%s) - $4 ))" "$2" "$1" "$PERS" "$3" "$HOME/.claude-personal" >"$STATE/${MK_PANE#%}.tsv"
  printf '%s\t%s\t%s\t%s\t%s\n' "$5" "${MK_PROJECT:-shop}" "$6" "$7" "$8" >"$STATE/tree/$1"
}
tree_as() { local p=$1; shift; TMUX_PANE=$p run tree "$@"; }
mkchat sid-shop-main working 'Bash ls' 5 main shop '' ''; TSM=$MK_PANE
mkchat sid-shop-lead working 'Bash ls' 42 lead shop-sal-123 shop 'SAL-123 report editing'; TSL=$MK_PANE
mkchat sid-shop-lw done 'Bash ✓' 190 worker shop-sal-123-tests shop-sal-123 'tests for the report'; TSW=$MK_PANE
mkchat sid-shop-docs done 'Bash ✓' 7 worker shop-docs shop 'docs'; TSD=$MK_PANE
sleep 1
tout=$(tree_as "$TSM" 2>"$OUT/t1.err"); trc=$?
ok "T1 exit 0" 0 "$trc"
ok "T1 the header, then each parent before its child" "address${TAB}role${TAB}parent${TAB}title
shop-docs${TAB}worker${TAB}shop${TAB}docs
shop-sal-123${TAB}lead${TAB}shop${TAB}SAL-123 report editing
shop-sal-123-tests${TAB}worker${TAB}shop-sal-123${TAB}tests for the report" "$(printf '%s\n' "$tout" | awk -F"$TAB" -v OFS="$TAB" '{ print $1, $2, $3, $7 }')"
ok "T1 the header names the eight columns" "address${TAB}role${TAB}parent${TAB}state${TAB}seconds${TAB}session${TAB}title${TAB}doing" "$(printf '%s\n' "$tout" | head -n 1)"
lrow=$(printf '%s\n' "$tout" | awk -F"$TAB" '$1 == "shop-sal-123"')
ok "T2 a running child's state and detail are its record's" "working Bash ls" "$(printf '%s' "$lrow" | awk -F"$TAB" '{ print $4, $8 }')"
sec=$(printf '%s' "$lrow" | awk -F"$TAB" '{ print $5 }')
case $sec in ''|*[!0-9]*) r="not a number: $sec" ;; *) r=$([ "$sec" -ge 42 ] && [ "$sec" -lt 120 ] && echo ok || echo "out of range: $sec") ;; esac
ok "T2 ...and its seconds a whole number since the record's stamp" ok "$r"
ok "T2 ...with the whole session id" sid-shop-lead "$(printf '%s' "$lrow" | awk -F"$TAB" '{ print $6 }')"
printf 'worker\tshop\tshop-old\tshop\told one\n' >"$STATE/tree/sid-old"
tout=$(tree_as "$TSM" 2>/dev/null)
ok "T3 a chat with a tree file and no pane is closed, with - for seconds, its session and its title" "shop-old${TAB}worker${TAB}shop${TAB}closed${TAB}-${TAB}sid-old${TAB}old one${TAB}" "$(printf '%s\n' "$tout" | awk -F"$TAB" '$1 == "shop-old"')"
ok "T3 ...and it sits among its siblings by address" "shop-docs shop-old shop-sal-123 shop-sal-123-tests" "$(printf '%s\n' "$tout" | sed 1d | cut -f1 | paste -sd' ' -)"
ok "T4 from the lead's pane only its worker" "shop-sal-123-tests" "$(tree_as "$TSL" 2>/dev/null | sed 1d | cut -f1 | paste -sd' ' -)"
wout=$(tree_as "$TSW" 2>/dev/null); wrc=$?
ok "T4 from a worker's pane the header alone, exit 0" "address${TAB}role${TAB}parent${TAB}state${TAB}seconds${TAB}session${TAB}title${TAB}doing 0" "$wout $wrc"
env -u TMUX_PANE TMUX="$SOCK,0,0" bash "$TA" tree >/dev/null 2>"$OUT/t5.err"; r5=$?
ok "T5 outside tmux the exit code is 3" 3 "$r5"
has "T5 ...and stderr names the verb" "tree" "$(cat "$OUT/t5.err")"
NOCHAT=$(tm list-panes -t tatest-dash -F '#{pane_id}' | head -1)
tree_as "$NOCHAT" >/dev/null 2>"$OUT/t5.err"; r5=$?
ok "T5 from a pane that is no chat of a project the exit code is 1" 1 "$r5"
has "T5 ...and stderr names the verb" "tree" "$(cat "$OUT/t5.err")"
# one address in two tree files: the running one wins, else the newer file
touch -t 202001010000 "$STATE/tree/sid-shop-docs"
printf 'worker\tshop\tshop-docs\tshop\tdocs\n' >"$STATE/tree/sid-docs-cleared"
printf 'worker\tshop\tshop-dup\tshop\tdup\n' >"$STATE/tree/sid-dup-z"; touch -t 202001010000 "$STATE/tree/sid-dup-z"
printf 'worker\tshop\tshop-dup\tshop\tdup\n' >"$STATE/tree/sid-dup-a"; touch -t 202101010000 "$STATE/tree/sid-dup-a"
tout=$(tree_as "$TSM" 2>/dev/null)
ok "T6 two files of one address, one of them running: one line, the running one's" "sid-shop-docs" "$(printf '%s\n' "$tout" | awk -F"$TAB" '$1 == "shop-docs" { print $6 }')"
ok "T6 ...and only one" 1 "$(printf '%s\n' "$tout" | awk -F"$TAB" '$1 == "shop-docs"' | wc -l | tr -d ' ')"
ok "T6 two files, none running: the newer file's, once" "sid-dup-a 1" "$(printf '%s\n' "$tout" | awk -F"$TAB" '$1 == "shop-dup" { print $6 }') $(printf '%s\n' "$tout" | awk -F"$TAB" '$1 == "shop-dup"' | wc -l | tr -d ' ')"
ok "T7 every line has exactly eight fields" "" "$(printf '%s\n' "$tout" | awk -F"$TAB" 'NF != 8 { print NR ": " NF }')"
ok "T7 ...a detail with spaces stays one field" "Bash ls" "$(printf '%s\n' "$tout" | awk -F"$TAB" '$1 == "shop-sal-123" { print $8 }')"
touch "$ROOT/t8.mark"; sleep 1.1
n8=$(ls "$OUT"/*.out 2>/dev/null | wc -l | tr -d ' ')
tree_as "$TSM" >/dev/null 2>&1; tree_as "$TSL" >/dev/null 2>&1
sleep 0.5
ok "T8 tree starts no claude" "$n8" "$(ls "$OUT"/*.out 2>/dev/null | wc -l | tr -d ' ')"
# the dashboard's refresher keeps dot-files of its own in the state directory (.counts.*, .refresher.*)
ok "T8 ...and writes no file under the state directory" "" "$(find "$STATE" -type f ! -name '.*' -newer "$ROOT/t8.mark" | head -n 3)"

# T9: the programs a run of tree starts do not grow with the chats below the caller. The shims count every start on one line of one file, and are on the PATH of the measured runs only.
SHT="$ROOT/shim-t9"; CNT9="$ROOT/cnt-t9"; mkdir -p "$SHT"
for prog in awk sed grep cat ls date tmux ps cut tr sort paste head tail jq wc; do
  real=$(command -v "$prog") || continue
  printf '#!/bin/sh\necho x >>"%s"\nexec "%s" "$@"\n' "$CNT9" "$real" >"$SHT/$prog"; chmod +x "$SHT/$prog"
done
starts9() { : >"$CNT9"; PATH="$SHT:$PATH" tree_as "$1" >/dev/null 2>&1; wc -l <"$CNT9" | tr -d ' '; }
MK_PROJECT=crowd mkchat sid-crowd-main working 'Bash ls' 5 main crowd '' ''; TCM=$MK_PANE
MK_PROJECT=crowd mkchat sid-crowd-1 working 'Bash ls' 5 worker crowd-one crowd 'one'
sleep 1
one9=$(starts9 "$TCM")
for i in 2 3 4; do MK_PROJECT=crowd mkchat sid-crowd-$i working 'Bash ls' 5 worker crowd-n$i crowd "n$i"; done
sleep 1
four9=$(starts9 "$TCM")
ok "T9 four chats below the caller: the same number of programs as one" "$one9" "$four9"
ok "T9 ...and the shims did count something" 1 "$([ "${one9:-0}" -ge 1 ] && echo 1 || echo 0)"
# T10: chats that name each other as parent, and one that names itself, are listed by nobody and do not hang the walk
printf 'worker\tshop\tcyc-a\tcyc-b\ta\n' >"$STATE/tree/sid-cyc-a"
printf 'worker\tshop\tcyc-b\tcyc-a\tb\n' >"$STATE/tree/sid-cyc-b"
printf 'worker\tshop\tcyc-self\tcyc-self\tself\n' >"$STATE/tree/sid-cyc-self"
tout=$(tree_as "$TSM" 2>/dev/null); trc=$?
ok "T10 a cycle of parents and a chat that is its own parent: tree returns 0 and lists none of them" "0 0" "$trc $(printf '%s\n' "$tout" | /usr/bin/grep -c '^cyc-')"

# ---------------------------------------------------------------------------
t "W1-W3, F1. spawn warns when the account would hold a child's report; the lead's brief names tree"
# ---------------------------------------------------------------------------
STATE3="$ROOT/state three"; mkdir -p "$STATE3/tree"
awk -F"$TAB" -v OFS="$TAB" '$1 == "app" { $4 = "pt" } { print }' "$PJF" >"$STATE3/projects.tsv"
printf '%s\tworking\tsid-app-main\t%s\t\t\t%s\n' "$(date +%s)" "$PJ" "$HOME/.claude-personal" >"$STATE3/${SPM#%}.tsv"
printf 'main\tapp\tapp\t\t\n' >"$STATE3/tree/sid-app-main"
PTSET="$ROOT/cfg-pt/settings.json"
wspawn() {  # <title> -> exit code in $wrc, stderr in $OUT/w.err
  clear_out
  TA_STATE_DIR="$STATE3" spawn_as "$SPM" --role worker --title "$1" --brief "$SPSRC/worker.md" >"$OUT/w.out" 2>"$OUT/w.err"; wrc=$?
  wf=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); wf=/dev/null; }
  tm kill-pane -t "%$(basename "$wf" .out)" 2>/dev/null
}
printf '{"crossSessionInbound":"hold","other":1}\n' >"$PTSET"
wspawn w-hold
ok "W1 hold: exit 0, the chat starts" "0 yes" "$wrc $([ "$wf" != /dev/null ] && echo yes || echo no)"
ok "W1 ...and one line on stderr names the value and the file" "tagents: this account has crossSessionInbound set to \"hold\" in $PTSET: a message from the new chat is held for an approval and can expire, so its report will not arrive on its own" "$(cat "$OUT/w.err")"
ok "W1 ...stdout is still the address line" 1 "$(wc -l <"$OUT/w.out" | tr -d ' ')"
printf '{"crossSessionInbound":"refuse"}\n' >"$PTSET"
wspawn w-refuse
ok "W2 refuse: exit 0 and the chat starts" "0 yes" "$wrc $([ "$wf" != /dev/null ] && echo yes || echo no)"
ok "W2 ...the line names refuse and says refused" "tagents: this account has crossSessionInbound set to \"refuse\" in $PTSET: a message from the new chat is refused, so its report will not arrive on its own" "$(cat "$OUT/w.err")"
printf '{"crossSessionInbound":"accept"}\n' >"$PTSET"
wspawn w-accept
ok "W3 accept: silent, and the chat starts" "0 yes " "$wrc $([ "$wf" != /dev/null ] && echo yes || echo no) $(cat "$OUT/w.err")"
printf '{"other":1}\n' >"$PTSET"
wspawn w-nokey
ok "W3 no key: silent, and the chat starts" "0 yes " "$wrc $([ "$wf" != /dev/null ] && echo yes || echo no) $(cat "$OUT/w.err")"
printf 'this is { not json\n' >"$PTSET"
wspawn w-badjson
ok "W3 not JSON: silent, and the chat starts" "0 yes " "$wrc $([ "$wf" != /dev/null ] && echo yes || echo no) $(cat "$OUT/w.err")"
rm -f "$PTSET"
wspawn w-nofile
ok "W3 no file: silent, and the chat starts" "0 yes " "$wrc $([ "$wf" != /dev/null ] && echo yes || echo no) $(cat "$OUT/w.err")"
# W4, W5: the account of a project with no profile, and of one whose config_dir is blank, is the default account: HOME/.claude
HOMEX="$ROOT/home-x"; mkdir -p "$HOMEX/.claude"
printf '{"crossSessionInbound":"hold"}\n' >"$HOMEX/.claude/settings.json"
printf '\n[claude.profiles.blank]\nconfig_dir = ""\n' >>"$CFG"
for case4 in "w4-default:" "w5-blank:blank"; do
  tag=${case4%%:*}; pf=${case4#*:}
  awk -F"$TAB" -v OFS="$TAB" -v pf="$pf" '$1 == "app" { $4 = pf } { print }' "$PJF" >"$STATE3/projects.tsv"
  clear_out
  HOME="$HOMEX" TA_STATE_DIR="$STATE3" spawn_as "$SPM" --role worker --title "$tag" --brief "$SPSRC/worker.md" >"$OUT/w.out" 2>"$OUT/w.err"; wrc=$?
  wf=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); wf=/dev/null; }
  tm kill-pane -t "%$(basename "$wf" .out)" 2>/dev/null
  ok "${tag%%-*} the warning names HOME/.claude/settings.json (${tag#*-})" "0 yes tagents: this account has crossSessionInbound set to \"hold\" in $HOMEX/.claude/settings.json: a message from the new chat is held for an approval and can expire, so its report will not arrive on its own" "$wrc $([ "$wf" != /dev/null ] && echo yes || echo no) $(cat "$OUT/w.err")"
done
has "F1 a lead's brief copy names tagents tree" '`tagents tree`' "$(cat "$BRIEFS/$LEADA.md")"
hasnt "F1 ...a worker's does not" 'tagents tree' "$(cat "$BRIEFS/$WORKA.md")"

# ---------------------------------------------------------------------------
t "M1. the plugin's server makes a project: tagents_project_new and tagents_project_list over stdio"
# ---------------------------------------------------------------------------
# The server is tagents-core mcp on the repository's contract.json, and the program a tool runs is `tagents`: a shim on a $PATH of its own, so nothing else of this suite sees it. The tmux server is the suite's, through $TMUX, as it is for a call made from a Claude Code session in tmux.
MCPBIN="$ROOT/mcp-bin"; mkdir -p "$MCPBIN"
printf '#!/bin/sh\nexec bash "%s" "$@"\n' "$TA" >"$MCPBIN/tagents"; chmod +x "$MCPBIN/tagents"
# The binary the server runs in: $TAGENTS_CORE_BIN, else this checkout's debug build, else the one on PATH.
CORE=${TAGENTS_CORE_BIN:-}
[ -n "$CORE" ] || { [ -x "$HERE/../target/debug/tagents-core" ] && CORE="$HERE/../target/debug/tagents-core"; }
[ -n "$CORE" ] || CORE=$(command -v tagents-core || true)
if [ ! -x "$CORE" ]; then
  echo "  launch.sh: no tagents-core to run the server in: build it (cargo build -p tagents-core) or set TAGENTS_CORE_BIN to one; the M checks fail until then"
  CORE=/nonexistent/tagents-core
fi
CONTRACT="$HERE/../contract.json"
# mcp_calls <file> <request>…: the handshake, the requests (each a tools/call with its id), and the server's lines in <file>; stdin stays open until every request is answered, or ~10s.
mcp_calls() {
  local file=$1 want=$(($# + 0)) i=0; shift
  : >"$file"
  {
    printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"launch.sh","version":"0"}}}' '{"jsonrpc":"2.0","method":"notifications/initialized"}'
    printf '%s\n' "$@"
    while [ "$(grep -c '"id":' "$file" 2>/dev/null)" -lt "$want" ] && [ "$i" -lt 100 ]; do i=$((i + 1)); sleep 0.1; done
  } | env TMUX="$SOCK,0,0" ${MCP_PANE:+TMUX_PANE="$MCP_PANE"} PATH="$MCPBIN:$PATH" "$CORE" mcp --contract "$CONTRACT" >"$file" 2>"$file.err"
}
# mcp_req <id> <tool> [<key> <value>]…: a tools/call request whose arguments are the string pairs (a value @true is the boolean true); built by jq, the pairs read from its input so that a value starting with a dash is not taken for an option, because bash 3.2 brace-expands a quoted JSON object with a comma in it inside a command substitution.
mcp_req() { local id=$1 tool=$2; shift 2; { [ $# -eq 0 ] || printf '%s\n' "$@"; } | jq -ncR --argjson id "$id" --arg tool "$tool" '[inputs] as $p | {jsonrpc: "2.0", id: $id, method: "tools/call", params: {name: $tool, arguments: ([range(0; $p | length; 2)] | map({($p[.]): ($p[. + 1] | if . == "@true" then true else . end)}) | add // {})}}'; }
# mcp_field <file> <id> <exit|stdout|stderr>: a field of the answer to a call
mcp_field() { jq -r --argjson id "$2" --arg f "$3" 'select(.id == $id) | .result.content[0].text | fromjson | .[$f]' "$1"; }

PJM="$ROOT/personal/repo/packages/mcp-app"; mkdir -p "$PJM"
clear_out
mcp_calls "$OUT/m1.jsonl" "$(mcp_req 2 tagents_project_new dir "$PJM" name mcpapp)"
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "M1 a call with dir and name answers exit 0" 0 "$(mcp_field "$OUT/m1.jsonl" 2 exit)"
mpane=${f##*/}; mpane=%${mpane%.out}
ok "M1 ...and prints the name, the pane and where it is" \
   "mcpapp${TAB}$mpane${TAB}mcpapp:$(tm display -p -t "$mpane" '#{window_index}' 2>/dev/null)" "$(mcp_field "$OUT/m1.jsonl" 2 stdout | tr -d '\n')"
ok "M1 ...the tmux session exists" yes "$(tm has-session -t =mcpapp 2>/dev/null && echo yes || echo no)"
ok "M1 ...the main chat started in the directory, as the project's main chat" "$PJM main mcpapp" "$(field PWD "$f") $(field TA_ROLE "$f") $(field TA_PROJECT "$f")"
ok "M1 ...tagents project list names it" "mcpapp${TAB}$PJM${TAB}mcpapp${TAB}personal" "$(run project list 2>/dev/null | grep "^mcpapp$TAB")"
nsess=$(tm list-sessions -F x | wc -l | tr -d ' ')
mcp_calls "$OUT/m1b.jsonl" "$(mcp_req 2 tagents_project_new dir "$PJM" name mcpapp)" "$(mcp_req 3 tagents_project_list)"
ok "M1 the same call again is refused with exit 1" 1 "$(mcp_field "$OUT/m1b.jsonl" 2 exit)"
has "M1 ...and says why" "mcpapp is a project already" "$(mcp_field "$OUT/m1b.jsonl" 2 stderr)"
ok "M1 ...and makes no second session" "$nsess" "$(tm list-sessions -F x | wc -l | tr -d ' ')"
ok "M1 tagents_project_list answers exit 0" 0 "$(mcp_field "$OUT/m1b.jsonl" 3 exit)"
has "M1 ...with the project's line" "mcpapp${TAB}$PJM${TAB}mcpapp${TAB}personal" "$(mcp_field "$OUT/m1b.jsonl" 3 stdout)"
# A profile after a name that was left out: the server refuses the gap before it runs anything, the verb takes the profile only after the name.
mcp_calls "$OUT/m1c.jsonl" "$(mcp_req 2 tagents_project_new dir "$PJM" profile work)"
ok "M1 a profile without a name is refused by the server with exit 2 (usage), naming the gap, before the verb runs" "2 yes" "$(mcp_field "$OUT/m1c.jsonl" 2 exit) $(mcp_field "$OUT/m1c.jsonl" 2 stderr | grep -q 'argument "profile" needs "name" before it' && echo yes || echo no)"
ok "M1 ...and nothing was started" "$nsess" "$(tm list-sessions -F x | wc -l | tr -d ' ')"
mcp_calls "$OUT/m1d.jsonl" "$(mcp_req 2 tagents_project_new dir "$NOR" name mcpwork profile work)"
ok "M1 a name and a profile answer exit 0, and the record names the profile" "0 mcpwork${TAB}$NOR${TAB}mcpwork${TAB}work" "$(mcp_field "$OUT/m1d.jsonl" 2 exit) $(run project list 2>/dev/null | grep "^mcpwork$TAB")"
mcp_calls "$OUT/m1e.jsonl" "$(mcp_req 2 tagents_project_new dir "$NOR" name mcpask)"
ok "M1 a directory whose rule says ask answers exit 2 and names the profiles" "2 yes" "$(mcp_field "$OUT/m1e.jsonl" 2 exit) $(mcp_field "$OUT/m1e.jsonl" 2 stderr | grep -q 'name one of: .*work' && echo yes || echo no)"

# ---------------------------------------------------------------------------
t "M2. the plugin's server runs spawn, tree, close and project forget from a project's main chat"
# ---------------------------------------------------------------------------
# The server is a child of the chat's own Claude Code and holds its environment, TMUX_PANE among it, which is how the verb finds its caller: so the call is made with TMUX_PANE of the main chat of mcpapp, M1's project.
printf '%s\tworking\tsid-mcp-main\t%s\t\t\t%s\n' "$(date +%s)" "$PJM" "$HOME/.claude-personal" >"$STATE/${mpane#%}.tsv"
printf 'main\tmcpapp\tmcpapp\t\t\n' >"$STATE/tree/sid-mcp-main"
clear_out
MCP_PANE=$mpane mcp_calls "$OUT/m2a.jsonl" "$(mcp_req 2 tagents_spawn role worker title 'mcp worker' brief "$SPSRC/lead.md")"
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
wpane=${f##*/}; wpane=%${wpane%.out}
ok "M2 tagents_spawn answers exit 0" 0 "$(mcp_field "$OUT/m2a.jsonl" 2 exit)"
ok "M2 ...with the address, the pane and where it is" "mcpapp-mcp-worker${TAB}$wpane${TAB}mcpapp:$(tm display -p -t "$wpane" '#{window_index}' 2>/dev/null)" "$(mcp_field "$OUT/m2a.jsonl" 2 stdout | tr -d '\n')"
ok "M2 ...and the chat is a worker of that project, at that address" "worker mcpapp mcpapp-mcp-worker" "$(field TA_ROLE "$f") $(field TA_PROJECT "$f") $(field TA_ADDR "$f")"
printf '%s\tdone\tsid-mcp-w\t%s\t\t\t%s\n' "$(date +%s)" "$PJM" "$HOME/.claude-personal" >"$STATE/${wpane#%}.tsv"
printf 'worker\tmcpapp\tmcpapp-mcp-worker\tmcpapp\tmcp worker\n' >"$STATE/tree/sid-mcp-w"
MCP_PANE=$mpane mcp_calls "$OUT/m2b.jsonl" "$(mcp_req 2 tagents_tree)"
ok "M2 tagents_tree answers exit 0 and lists that chat" "0 mcpapp-mcp-worker${TAB}worker${TAB}mcpapp" "$(mcp_field "$OUT/m2b.jsonl" 2 exit) $(mcp_field "$OUT/m2b.jsonl" 2 stdout | awk -F"$TAB" '$1 == "mcpapp-mcp-worker" { print $1 "\t" $2 "\t" $3 }')"
: >"$OUT/killed.log"
MCP_PANE=$mpane mcp_calls "$OUT/m2c.jsonl" "$(mcp_req 2 tagents_close address mcpapp-mcp-worker)"
ok "M2 tagents_close answers exit 0 with closed and the address" "0 closed${TAB}mcpapp-mcp-worker" "$(mcp_field "$OUT/m2c.jsonl" 2 exit) $(mcp_field "$OUT/m2c.jsonl" 2 stdout | tr -d '\n')"
i=0; while tm list-panes -a -F '#{pane_id}' | grep -qx -- "$wpane" && [ "$i" -lt 20 ]; do i=$((i + 1)); sleep 0.25; done
ok "M2 ...and the pane is gone" no "$(tm list-panes -a -F '#{pane_id}' | grep -qx -- "$wpane" && echo yes || echo no)"
# The rest of the options, through the one-word form: a title that starts with a dash and holds an =, a model, a directory.
MDIR="$ROOT/personal/repo/packages/mcp-dir"; mkdir -p "$MDIR"
clear_out
MCP_PANE=$mpane mcp_calls "$OUT/m2h.jsonl" "$(mcp_req 2 tagents_spawn role worker title '-x=y z' dir "$MDIR" model opus brief "$SPSRC/lead.md")"
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
hpane=${f##*/}; hpane=%${hpane%.out}
ok "M2 spawn with dir, model and a title that starts with a dash and holds an =: exit 0, the address from the title" "0 mcpapp-x-y-z" "$(mcp_field "$OUT/m2h.jsonl" 2 exit) $(mcp_field "$OUT/m2h.jsonl" 2 stdout | cut -f1)"
ok "M2 ...the chat started in that directory, as that address, on that model" "$MDIR mcpapp-x-y-z yes" "$(field PWD "$f") $(field TA_ADDR "$f") $(field ARGS "$f" | grep -q -- '--model opus' && echo yes || echo no)"
ok "M2 ...and its title is the one given" "-x=y z" "$(field TA_TITLE "$f")"
printf '%s\tworking\tsid-mcp-h\t%s\t\t\t%s\n' "$(date +%s)" "$MDIR" "$HOME/.claude-personal" >"$STATE/${hpane#%}.tsv"
printf 'worker\tmcpapp\tmcpapp-x-y-z\tmcpapp\t-x=y z\n' >"$STATE/tree/sid-mcp-h"
MCP_PANE=$mpane mcp_calls "$OUT/m2i.jsonl" "$(mcp_req 2 tagents_close address mcpapp-x-y-z)"
ok "M2 tagents_close of a working chat is refused with exit 1" 1 "$(mcp_field "$OUT/m2i.jsonl" 2 exit)"
MCP_PANE=$mpane mcp_calls "$OUT/m2j.jsonl" "$(mcp_req 2 tagents_close address mcpapp-x-y-z force @true)"
ok "M2 ...and with force true it closes the working chat: exit 0, closed and the address" "0 closed${TAB}mcpapp-x-y-z" "$(mcp_field "$OUT/m2j.jsonl" 2 exit) $(mcp_field "$OUT/m2j.jsonl" 2 stdout | tr -d '\n')"
# Not a chat of a project: the pane of the dashboard's own session, and no pane at all.
npanes=$(tm list-panes -a -F x | wc -l | tr -d ' ')
dpane=$(tm list-panes -t =tatest-dash -F '#{pane_id}' | head -1)
clear_out
MCP_PANE=$dpane mcp_calls "$OUT/m2d.jsonl" "$(mcp_req 2 tagents_spawn role worker title 'nobody' brief "$SPSRC/lead.md")"
ok "M2 a spawn from a server whose pane is no chat of a project is refused with exit 1" 1 "$(mcp_field "$OUT/m2d.jsonl" 2 exit)"
has "M2 ...with the verb's own words" "only a project's main chat or a lead can start a chat" "$(mcp_field "$OUT/m2d.jsonl" 2 stderr)"
mcp_calls "$OUT/m2e.jsonl" "$(mcp_req 2 tagents_spawn role worker title 'nobody' brief "$SPSRC/lead.md")"
ok "M2 ...and from a server with no pane at all, exit 3" 3 "$(mcp_field "$OUT/m2e.jsonl" 2 exit)"
ok "M2 ...and neither started a pane" "$npanes" "$(tm list-panes -a -F x | wc -l | tr -d ' ')"
mcp_calls "$OUT/m2f.jsonl" "$(mcp_req 2 tagents_project_forget name mcpwork)"
ok "M2 tagents_project_forget of a project whose session is up is refused with exit 1" 1 "$(mcp_field "$OUT/m2f.jsonl" 2 exit)"
tm kill-session -t =mcpwork >/dev/null 2>&1
mcp_calls "$OUT/m2g.jsonl" "$(mcp_req 2 tagents_project_forget name mcpwork)"
ok "M2 ...and once the session is gone, exit 0 and the record is dropped" "0 0" "$(mcp_field "$OUT/m2g.jsonl" 2 exit) $(run project list 2>/dev/null | grep -c "^mcpwork$TAB")"

# ---------------------------------------------------------------------------
t "AD1-AD6. project adopt: a running session becomes a project"
# ---------------------------------------------------------------------------
# <session> <sid> <state>: a window of the session running the stub, its record, the pane in AD_PANE
adchat() {
  AD_PANE=$(tm new-window -d -t "=$1:" -P -F '#{pane_id}' -c "$ROOT" "$BIN/claude" 2>/dev/null)
  printf '%s\t%s\t%s\t%s\t\t\t%s\n' "$(date +%s)" "${3:-working}" "$2" "$ROOT" "${4:-$HOME/.claude-personal}" >"$STATE/${AD_PANE#%}.tsv"
}
# A fzf that lists nothing itself: it files what a picker was given ($OUT/fzfspy.picker, $OUT/fzfspy.account) and answers with $FZFSPY_PICK (nothing, status 1, when unset) or the account personal.
mkdir -p "$ROOT/fzfspy"
cat >"$ROOT/fzfspy/fzf" <<'SPY'
#!/bin/sh
case "$*" in
  *'account> '*) cat >"$OUT/fzfspy.account"; echo personal; exit 0 ;;
  *'main chat> '*) cat >"$OUT/fzfspy.picker"; [ -n "$FZFSPY_PICK" ] || exit 1; printf '%s\n' "$FZFSPY_PICK"; exit 0 ;;
esac
exit 1
SPY
chmod +x "$ROOT/fzfspy/fzf"
adlen() { wc -l <"$PJF" | tr -d ' '; }
AD1="$ROOT/personal/ad1"; mkdir -p "$AD1"
AD2="$ROOT/personal/ad2"; mkdir -p "$AD2"
tm new-session -d -s adplain -c "$AD1" 2>/dev/null
tm new-session -d -s adnew -c "$AD2" 2>/dev/null
tm new-session -d -s 'ad bad' -c "$AD1" 2>/dev/null
tm new-session -d -s adcock -c "$AD1" 2>/dev/null
tm set-option -t =adcock: @tagents_cockpit 1 2>/dev/null
adchat adplain sid-ad-1; ADC=$AD_PANE
adchat adplain sid-ad-role; ADR=$AD_PANE
mkdir -p "$STATE/tree"; printf 'lead\tapp\tapp-ad-role\tapp\tad role\n' >"$STATE/tree/sid-ad-role"
ADSH=$(tm new-window -d -t =adplain: -P -F '#{pane_id}' -c "$ROOT" 2>/dev/null)
# a pane whose record exists but whose chat is not running (a shell holds it)
ADDEAD=$(tm new-window -d -t =adplain: -P -F '#{pane_id}' -c "$ROOT" sleep 300 2>/dev/null)
printf '%s\t%s\t%s\t%s\t\t\t%s\n' "$(date +%s)" working sid-ad-dead "$ROOT" "$HOME/.claude-personal" >"$STATE/${ADDEAD#%}.tsv"
# a chat on a Claude config dir that no profile names
adchat adplain sid-ad-nocfg working "$HOME/.claude-nobody"; ADNC=$AD_PANE
# a session whose directory is gone, and one whose name is the address of a chat with a kept brief
ADGONE="$ROOT/personal/adgone"; mkdir -p "$ADGONE"
tm new-session -d -s adgone -c "$ADGONE" 2>/dev/null
rmdir "$ADGONE"
tm new-session -d -s adbrief -c "$AD1" 2>/dev/null
mkdir -p "$STATE/briefs"; : >"$STATE/briefs/adbrief.md"
sleep 1
n=$(adlen); w=$(tm list-windows -a -F x | wc -l | tr -d ' ')
ad_refused() {  # <name> <message part> <args…>
  local name=$1 part=$2; shift 2
  run project adopt "$@" >/dev/null 2>"$OUT/ad.err"; rc=$?
  ok "AD1 $name: exit 1" 1 "$rc"
  has "AD1 ...says why" "$part" "$(cat "$OUT/ad.err")"
}
ad_refused "a session that is not running" "nosuchsess is not a running tmux session" nosuchsess
ad_refused "the dashboard's own session" "is the dashboard's own session" adcock
ad_refused "a session that is a project already" "app is a project already" app
ad_refused "a name with a space" "letters, digits, - and _ only" 'ad bad'
ad_refused "a pane of another session" "$SPM is not a pane of adplain" adplain "$SPM"
ad_refused "a pane with no chat" "holds no Claude chat" adplain "$ADSH"
ad_refused "a chat that has a place already" "is the lead of app already" adplain "$ADR"
ad_refused "a pane whose record exists but whose chat is not running" "holds no Claude chat" adplain "$ADDEAD"
ad_refused "a chat on a config dir no profile names" "$HOME/.claude-nobody, which no profile names" adplain "$ADNC"
ad_refused "a session whose directory is gone" "the directory of adgone is gone" adgone
ad_refused "a name that is the address of a chat with a kept brief" "its brief is kept" adbrief
ok "AD1 no refusal wrote a record, a tree file or a window" "$n $w no" "$(adlen) $(tm list-windows -a -F x | wc -l | tr -d ' ') $([ -e "$STATE/tree/sid-ad-1" ] && echo yes || echo no)"

# with a pane
clear_out
adline=$(run project adopt adplain "$ADC" 2>"$OUT/ad2.err"); rc=$?
ok "AD2 exit 0" 0 "$rc"
ok "AD2 stdout is the name, the pane and where it is" "adplain${TAB}$ADC${TAB}adplain:$(tm display -p -t "$ADC" '#{window_index}' 2>/dev/null)" "$adline"
ok "AD2 the record: the directory the chat runs in as home (not the session's path $AD1), the chat's account" "adplain${TAB}$ROOT${TAB}adplain${TAB}personal" "$(grep '^adplain'"$TAB" "$PJF")"
ok "AD2 the tree record of the chat is the main chat's" "main${TAB}adplain${TAB}adplain${TAB}${TAB}" "$(cat "$STATE/tree/sid-ad-1")"
ok "AD2 no temporary tree file is left" 0 "$(ls -A "$STATE/tree" | grep -c '^\.')"
ok "AD2 nothing was started and no window opened" "0 $w" "$(ls "$OUT"/*.out 2>/dev/null | wc -l | tr -d ' ') $(tm list-windows -a -F x | wc -l | tr -d ' ')"
adm=$(env TMUX="$SOCK,0,0" bash "$TA" --menu-argv 4242 %9 "$ADC" working sid-ad-1 "$ROOT" '▾ adplain' | awk 'NR % 3 == 1' | tr -s ' ' | paste -sd'|' -)
has "AD2 the header's menu is the main chat's" "send a line ctrl-e" "$adm"
has "AD2 ...with new lead" "new lead ctrl-z" "$adm"
hasnt "AD2 ...and no make project" "make project" "$adm"
adl=$(TA_COLS=130 run --list)
ok "AD2 the list draws no row for the chat" 0 "$(printf '%s\n' "$adl" | awk -F'\t' -v p="$ADC" '$1 == p && index($2, "\342\226\276") == 0' | wc -l | tr -d ' ')"
ok "AD2 ...and its header stands for it" 1 "$(printf '%s\n' "$adl" | awk -F'\t' -v p="$ADC" '$1 == p && index($2, "\342\226\276") > 0' | wc -l | tr -d ' ')"
clear_out
spawn_as "$ADC" --role lead --title 'ad lead' --brief "$SPSRC/lead.md" --dir "$AD1" >"$OUT/ad-lead.out" 2>"$OUT/ad-lead.err"; rc=$?
ok "AD2 a lead started from it by spawn is accepted" 0 "$rc"
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "AD2 ...as a lead of the project, its parent the project's name" "lead adplain adplain" "$(field TA_ROLE "$f") $(field TA_PROJECT "$f") $(field TA_PARENT "$f")"
ok "AD2 tree runs from it" 0 "$(tree_as "$ADC" >/dev/null 2>&1; echo $?)"
printf '%s' "{\"hook_event_name\":\"SessionStart\",\"session_id\":\"sid-ad-1c\",\"cwd\":\"$ROOT\",\"transcript_path\":\"\",\"source\":\"clear\"}" |
  env TMUX="$SOCK,0,0" TMUX_PANE="$ADC" sh "$HOOK"
ok "AD2 /clear in the adopted chat's pane gives the new id the same tree record" "main${TAB}adplain${TAB}adplain${TAB}${TAB}" "$(cat "$STATE/tree/sid-ad-1c" 2>/dev/null)"
adm=$(env TMUX="$SOCK,0,0" bash "$TA" --menu-argv 4242 %9 "$ADC" working sid-ad-1c "$ROOT" '▾ adplain' | awk 'NR % 3 == 1' | tr -s ' ' | paste -sd'|' -)
has "AD2 ...and the header's menu is still the main chat's" "new lead ctrl-z" "$adm"
ad_refused "a second adoption of the session" "adplain is a project already" adplain

# without a pane
clear_out
w=$(nwin adnew)
adline=$(run project adopt --detach adnew 2>"$OUT/ad3.err"); rc=$?
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
anp=${f##*/}; anp=%${anp%.out}
ok "AD3 exit 0" 0 "$rc"
ok "AD3 a new window in the same session" "$((w + 1)) adnew" "$(nwin adnew) $(tm display -p -t "$anp" '#{session_name}' 2>/dev/null)"
ok "AD3 the chat is the main chat, started in the session's path" "main adnew adnew $AD2" "$(field TA_ROLE "$f") $(field TA_PROJECT "$f") $(field TA_ADDR "$f") $(field PWD "$f")"
has "AD3 ...and named after the project" "-n adnew" "$(field ARGS "$f")"
ok "AD3 the record" "adnew${TAB}$AD2${TAB}adnew${TAB}" "$(grep '^adnew'"$TAB" "$PJF" | cut -f1-3)${TAB}"
ok "AD3 the session's default directory is the home" "adnew${TAB}$AD2" "$(grep '^adnew'"$TAB" "$STATE/session-dirs.tsv" 2>/dev/null)"
ok "AD3 stdout is the name, the pane and where it is" "adnew${TAB}$anp${TAB}adnew:$(tm display -p -t "$anp" '#{window_index}' 2>/dev/null)" "$adline"
ok "AD3 --detach did not select the new window" 0 "$(tm display -p -t "$anp" '#{window_active}' 2>/dev/null)"

# the saved directory wins over the session's path, without a pane
tm new-session -d -s adsaved -c "$AD1" 2>/dev/null
printf 'adsaved\t%s\n' "$AD2" >>"$STATE/session-dirs.tsv"
clear_out
run project adopt --detach adsaved >/dev/null 2>&1; rc=$?
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "AD3 without a pane the saved directory of the session is the home" "0 $AD2 $AD2" "$rc $(grep '^adsaved'"$TAB" "$PJF" | cut -f2) $(field PWD "$f")"

# the menu item
tm new-session -d -s admenu -c "$AD1" 2>/dev/null
ADMP=$(tm list-panes -t =admenu: -F '#{pane_id}' | head -1)
ok "AD4 the header of a plain session offers make project, after new project" "yes" "$(mlnames "$ADMP" working '▾ admenu' | grep -q 'new project +|make project ' && echo yes || echo no)"
has "AD4 ...which runs the verb adopt on that row" "--menu-act '4242' '%9' adopt '$ADMP'" "$(env TMUX="$SOCK,0,0" bash "$TA" --menu-argv 4242 %9 "$ADMP" working sid-x "$ROOT" '▾ admenu' | grep adopt)"
ok "AD4 ...and it has no key" "make project |" "$(mlnames "$ADMP" working '▾ admenu' | tr '|' '\n' | grep '^make project' | sed 's/  */ /g')|"
ADPRJ=$(tm list-panes -t =app -F '#{pane_id}' | head -1)
ok "AD4 not on the header of a project's session" "" "$(mlnames "$ADPRJ" working '▾ app' | grep -o 'make project')"
ok "AD4 not on the group no window" "" "$(mlnames %99999 dead '▾ no window' | grep -o 'make project')"
ok "AD4 not on the row of a chat" "" "$(mlnames "$ADMP" working '' | grep -o 'make project')"

# the picker
adchat admenu sid-ad-p1; ADP1=$AD_PANE
tm select-pane -t "$ADP1" -T adtitlechat
sleep 1
adpick() {  # <session> <query>
  env TMUX="$SOCK,0,0" FZF_DEFAULT_OPTS="--filter=$2" bash "$TA" --ask-adopt "$1" >/dev/null 2>"$OUT/ad5.err"; rc=$?
  sleep 0.5
}
clear_out
adpick admenu adtitlechat
ok "AD5 picking a chat in the picker: exit 0" 0 "$rc"
ok "AD5 ...it is the main chat of the project of the session" "main admenu admenu" "$(awk -F"$TAB" '{ print $1, $2, $3 }' "$STATE/tree/sid-ad-p1" 2>/dev/null)"
ok "AD5 ...and nothing was started" 0 "$(ls "$OUT"/*.out 2>/dev/null | wc -l | tr -d ' ')"
tm new-session -d -s adnew2 -c "$AD2" 2>/dev/null
adchat adnew2 sid-ad-r2; tm select-pane -t "$AD_PANE" -T adtitlechat2
printf 'lead\tapp\tapp-r2\tapp\tr2\n' >"$STATE/tree/sid-ad-r2"
sleep 1
w=$(nwin adnew2); clear_out
adchat adnew2 sid-ad-free; tm select-pane -t "$AD_PANE" -T adfreechat
sleep 1
w=$(nwin adnew2); clear_out
rm -f "$OUT/fzfspy.picker"
env TMUX="$SOCK,0,0" OUT="$OUT" PATH="$ROOT/fzfspy:$PATH" bash "$TA" --ask-adopt adnew2 >/dev/null 2>&1
ok "AD5 the picker lists the chat with no place and the new main chat, not the lead" "yes no yes" "$(grep -q adfreechat "$OUT/fzfspy.picker" && echo yes || echo no) $(grep -q adtitlechat2 "$OUT/fzfspy.picker" && echo yes || echo no) $(grep -q 'new main chat' "$OUT/fzfspy.picker" && echo yes || echo no)"
ok "AD5 choosing nothing records nothing" 0 "$(grep -c '^adnew2' "$PJF")"
adpick adnew2 newmain
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "AD5 the line for a new main chat starts one in a new window of the session" "$((w + 1)) main adnew2" "$(nwin adnew2) $(field TA_ROLE "$f") $(field TA_ADDR "$f")"
# the rules ask which account: the picker's new main chat goes on to the account dialog
tm new-session -d -s adask -c "$NOR" 2>/dev/null
clear_out; rm -f "$OUT/fzfspy.account"
env TMUX="$SOCK,0,0" OUT="$OUT" PATH="$ROOT/fzfspy:$PATH" FZFSPY_PICK="$(printf -- '-\tnew main chat')" bash "$TA" --ask-adopt adask >/dev/null 2>&1; rc=$?
f=$(waitout) || { echo "  FAIL nothing started"; fail=$((fail+1)); f=/dev/null; }
ok "AD5 the rules ask: the account dialog is shown, with the profiles" "0 yes yes" "$rc $(grep -q personal "$OUT/fzfspy.account" && echo yes || echo no) $(grep -q work "$OUT/fzfspy.account" && echo yes || echo no)"
ok "AD5 ...and the main chat starts on the account picked" "main personal $HOME/.claude-personal" "$(field TA_ROLE "$f") $(grep '^adask'"$TAB" "$PJF" | cut -f4) $(field CFG "$f")"
for s in adplain adnew adnew2 admenu adsaved adask adgone adbrief 'ad bad' adcock; do tm kill-session -t "=$s" >/dev/null 2>&1; done


printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
