# lib/tagents/launch.sh — starting an agent
#
# Every way a Claude comes into existence: session_for_dir (ownership by majority vote of live panes' cwd, for a chat started with no group to put it in), new_agent (ctrl-n, rule-decided) and new_agent_pick (ctrl-p, always ask) — both open a new window in the session of the group the cursor is in — the account dialog (ask_profile/ask_height), start_agent, new_shell (ctrl-a) — both through launch_session and new_pane_window, the single place a window is created — and the resume pair (resume_agent reads the recorded account before deleting the record; resume_with either types the command into the pane's own idle shell or opens a fresh window). Both restart paths send the identical command string, which is the reason they belong in one file. Every launch ends in <after> (default open_agent, rows.sh), which selects the chat like any row.
#
# Part of ./tagents; `tagents --help` is the model this implements.

# Set by the entry points of --new and --window when their first word is --detach: the window is made and left where it is, no dialog is opened and nothing is selected or switched to. Reset here so that nothing in the environment can switch it on.
LAUNCH_DETACH=""
# What a chat started for a project is given: its role, project, address, parent's address and title (the environment it starts with), the name it is started under, the model, the effort and the first prompt of a new one, and whether its session may be created. Set by projects.sh around one launch and empty otherwise.
LAUNCH_ROLE=""; LAUNCH_PROJECT=""; LAUNCH_ADDR=""; LAUNCH_PARENT=""; LAUNCH_TITLE=""; LAUNCH_NAME=""; LAUNCH_MODEL=""; LAUNCH_EFFORT=""; LAUNCH_PROMPT=""; LAUNCH_CREATE=""

# Tall enough for the profiles plus the three header lines, the prompt and a
# little air: a picker that scrolls when it is showing three things reads as
# broken.
ask_height() {
  local n
  n=$(cfg_children claude.profiles | wc -l | tr -d ' ')
  printf '%s' "$(( ${n:-0} + 7 ))"
}

# THE ACCOUNT DIALOG — normally the body of a popup, inline when there is no
# popup to be had (including inside one; see prompt()). It is an fzf rather than
# a y/n read because the answer is one of a list, and because typing "wo<enter>"
# is the whole interaction.
ask_profile() {  # <new|pick|resume> <args…>
  local purpose=${1:-new} root sess pane sid dir
  local p pd w=0 rows="" hdr sub note pick nm
  shift
  case $purpose in
    resume) pane=${1:-}; sid=${2:-}; dir=${3:-} ;;
    *)      root=${1:-}; sess=${2:-} ;;
  esac

  for p in $(cfg_children claude.profiles); do
    [ ${#p} -gt "$w" ] && w=${#p}
  done
  [ "$w" -gt 0 ] || { notice "tagents: no claude profiles in $CONFIG_FILE"; return 0; }
  # The name is column 1 and never shown; what you read is column 2, where the
  # config dir sits next to it — the profile name alone does not say which login
  # it is, and that is the whole question being asked.
  for p in $(cfg_children claude.profiles); do
    pd=$(cfg_get "claude.profiles.$p.config_dir") || pd="default (~/.claude)"
    [ -n "$pd" ] || pd="default (~/.claude)"
    rows="$rows$p$TAB$(printf '%-*s' "$w" "$p")  $pd
"
  done

  case $purpose in
    new)
      hdr="which claude account for $(basename "$root")?"
      sub="$(tilde_of "$root") · session $sess"
      note="no rule in $(tilde_of "$CONFIG_FILE") decides this · esc cancels" ;;
    pick)
      hdr="start a new agent in $(basename "$root") as…"
      sub="$(tilde_of "$root") · session $sess"
      note="whatever the rules in $(tilde_of "$CONFIG_FILE") say · esc cancels" ;;
    resume)
      nm=$(label_for "$sid" "$pane")
      [ -n "$nm" ] || nm=$(basename "${dir:-?}")
      hdr="resume $nm as…"
      sub="$(tilde_of "$dir") · session ${sid:-?}"
      note="its record does not say which account it ran on · esc cancels" ;;
  esac

  # Not piped into `cut`: under pipefail an esc (fzf exits 130) would take the
  # whole pipeline down, and the empty answer is the normal way out of here.
  #
  # FZF DRAWS ON STDERR. Its UI is written to fd 2 so that stdout can be the
  # answer; only the input comes from /dev/tty. So `2>/dev/null` on an fzf that
  # is meant to be LOOKED AT is a blank modal that still takes keys — the
  # picker "did not work" for a whole session on fzf 0.52 before this was
  # traced (lsof on the running fzf: 2w /dev/null, 3r /dev/tty, nothing else).
  # None of the dialogs here — this one, rename, columns, the ? window —
  # may silence it; tests/ui.sh scans for exactly that.
  pick=$(printf '%s' "$rows" | fzf --delimiter="$TAB" --with-nth=2 \
           --layout=reverse --height=100% --no-info --prompt='account> ' \
           --header="$hdr
$sub
$note")
  pick=${pick%%$TAB*}
  [ -n "$pick" ] || return 0
  profile_exists "$pick" || return 0

  case $purpose in
    new|pick) start_agent "$root" "$sess" "$pick" ;;
    resume)   resume_with "$pane" "$sid" "$dir" "$pick" ;;
  esac
}

# Restart a closed session with `claude --resume <id>`, on the account it ran on (see resume_profile). Reuse its old pane when that pane still exists and is sitting at a shell; otherwise open a new window in the session the row was in. <after> is what runs on the pane that was started (default: select it like any row; ctrl-s passes open_beside).
#
# Both paths send the SAME command string, `env` prefix and all. That is why the prefix is carried in the string rather than passed with tmux -e: typed into a shell it does the identical thing, and it steps around any claude() shell function that would work the account out from $PWD all over again.
resume_agent() {  # <pane> <sid> <dir> [after]
  local pane=$1 sid=$2 dir=$3 after=${4:-open_agent} cfgd hascfg sess prof
  if [ -z "$sid" ]; then
    notice "tagents: no session id recorded — cannot resume"
    return 1
  fi
  [ -d "$dir" ] || dir=$HOME
  # READ THE ACCOUNT BEFORE THE RECORD IS DELETED, which is the first thing both launch paths below do. It is the account this conversation ran on, and the rules never get a vote: resuming it on another login opens another history, where the session simply does not exist.
  IFS="$US" read -r _ _ _ cfgd hascfg < <(rec_row "$pane")
  sess=$(row_session "$pane")
  [ -n "$sess" ] || sess=$(client_session "")
  prof=$(resume_profile "${cfgd:-}" "${hascfg:-0}" "$dir" "$sess")
  if [ "$prof" = ask ]; then
    prompt "$(ask_height)" --ask-profile resume "$pane" "$sid" "$dir" && return 0
    ask_profile resume "$pane" "$sid" "$dir"
    return 0
  fi
  resume_with "$pane" "$sid" "$dir" "$prof" "$sess" "$after"
}

# The restart itself. The fifth argument is the tmux session a NEW window goes in (the group the cursor was in); left out, it is the session of the old pane, else the client's. With the old pane at an idle shell the command is typed into it; otherwise a new detached window is made in that session. A profile question asked in a dialog loses <after> and selects.
resume_with() {  # <pane> <sid> <dir> <profile> [session] [after]
  local pane=$1 sid=$2 dir=$3 prof=${4:-} sess=${5:-} after=${6:-open_agent} cmd cur newpane
  tree_env "$sid"
  # A refusal must not become an empty string: the first path below TYPES this into somebody's shell, where `cd "$dir" && ` is a syntax error in their pane.
  cmd=$(agent_cmd "$prof" resume "$sid") || {
    notice "tagents: no claude profile \"$prof\" in $CONFIG_FILE"
    return 1; }

  if [ -n "$pane" ] && tmux list-panes -a -F '#{pane_id}' 2>/dev/null | grep -qx -- "$pane"; then
    cur=$(tmux display -p -t "$pane" '#{pane_current_command}' 2>/dev/null)
    if is_shell_cmd "$cur"; then
      # Its own pane, idle at a prompt — the natural place to bring it back.
      rm -f "$STATE_DIR/${pane#%}.tsv" "$STATE_DIR/${pane#%}.tools"
      tmux send-keys -t "$pane" -l -- "cd \"$dir\" && $cmd"
      tmux send-keys -t "$pane" Enter
      "$after" "$pane"
      resurrect_soon
      return 0
    fi
  fi

  # Pane is gone, or busy with something else — do not type into it.
  rm -f "$STATE_DIR/${pane#%}.tsv" "$STATE_DIR/${pane#%}.tools"
  [ -n "$sess" ] || sess=$(row_session "$pane")
  ! session_is_cockpit "$sess" || sess=""
  [ -n "$sess" ] || sess=$(client_session "")
  ! session_is_cockpit "$sess" || sess=""
  [ -n "$sess" ] || sess=$(tmux display -p '#{session_name}' 2>/dev/null)
  ! session_is_cockpit "$sess" || sess=""
  [ -n "$sess" ] || sess=$LAST_RESORT_SESSION
  newpane=$(new_pane_window "$sess" "$dir" "$cmd") || {
    notice "tagents: could not open a window in $sess"; return 1; }
  # Before <after>, whose status is this function's: the capture waits for the SessionStart record anyway, so it does not care which runs first.
  resurrect_soon
  "$after" "$newpane"
}

# WHICH TMUX SESSION OWNS A PROJECT, for a chat started with no group to put it in (`tagents --new` from a shell): the session where most of the live panes sitting in that directory are. The dashboard's own session never owns one: the caller skips it.
session_for_dir() {  # <dir> -> session name, empty when the project has no windows
  local dir=$1
  [ -n "$dir" ] || return 1
  tmux list-panes -a -F "#{session_name}$TAB#{pane_current_path}$TAB#{?#{@tagents_cockpit},1,0}" 2>/dev/null |
    LC_ALL=C awk -F"$TAB" -v dir="$dir" '
      $3 == 1 { next }
      $2 == dir || index($2, dir "/") == 1 { c[$1]++ }
      END {
        best = ""; n = -1
        for (s in c) if (c[s] > n || (c[s] == n && s < best)) { n = c[s]; best = s }
        if (best != "") print best
      }'
}

# The session a chat gets when there is no session to put it in: no tmux server at all, or one with none. The previous version made the same one for it.
LAST_RESORT_SESSION=agents

# The session a new window goes in when the caller named none: the one that owns the root, else the client's, else the current, else the last resort. An empty root skips the vote (a shell started from a row with no directory).
launch_session() {  # <root> -> session name
  local root=${1:-} sess=""
  [ -z "$root" ] || sess=$(session_for_dir "$root")
  ! session_is_cockpit "$sess" || sess=""
  [ -n "$sess" ] || sess=$(client_session "")
  ! session_is_cockpit "$sess" || sess=""
  [ -n "$sess" ] || sess=$(tmux display -p '#{session_name}' 2>/dev/null)
  ! session_is_cockpit "$sess" || sess=""
  [ -n "$sess" ] || sess=$LAST_RESORT_SESSION
  printf '%s\n' "$sess"
}

# THE DIRECTORY NEW AGENTS OF A SESSION START IN, saved per session NAME: names come back after a restart and ids do not. One line per session, the name, a tab, the directory. Only `ctrl-n` and `ctrl-p` read it; `--new`, `--window`, `ctrl-a` and the MCP tools take the directory they are given.
SESSION_DIRS="$STATE_DIR/session-dirs.tsv"

# The directory saved for <session>, printed when there is one and it is still on disk. A directory that is gone is as good as none saved, and the line stays for when it comes back.
session_dir() {  # <session>
  local d
  [ -n "${1:-}" ] && [ -s "$SESSION_DIRS" ] || return 0
  d=$(S=$1 LC_ALL=C awk -F"$TAB" '$1 == ENVIRON["S"] { d = $2 } END { print d }' "$SESSION_DIRS" 2>/dev/null)
  [ -n "$d" ] && [ -d "$d" ] && printf '%s' "$d"
  return 0
}

# Saves <dir> for <session>, replacing what was there; with no <dir> the session is forgotten. Non-zero when the file could not be written. The list is rung either way, because the file is drawn in the group header and is not a tmux event.
session_dir_set() {  # <session> [dir]
  local rc=0
  tsv_put "$SESSION_DIRS" "$1" "${2:-}" || rc=1
  signal_ev
  return $rc
}

# ctrl-d: the dialog that sets it, normally the body of a popup and inline when there is none. <row dir> is what `.` means, and what a relative answer is relative to; nothing after this needs the cwd it was started in.
ask_dir() {  # <session> <the row's directory>
  local sess=${1:-} row=${2:-} text now abs
  if [ -d "$row" ]; then cd "$row" || true; fi
  now=$(session_dir "$sess")
  printf '\033[1mdefault directory of %s\033[0m\n' "$sess"
  if [ -n "$now" ]; then printf 'now: %s\n' "$(tilde_of "$now")"
  else printf 'now: none, a new agent starts where the row under the cursor works\n'; fi
  printf '\033[90ma path from this row · . is this row · - forgets it · empty line cancels · tab completes\033[0m\n'
  # -e so that Tab completes a path; on a standard input that is no terminal it changes nothing, and so does -p, which prints nothing there. No -r: readline quotes a space as `my\ dir`, and plain read takes that backslash off again.
  # shellcheck disable=SC2162
  IFS= read -e -t 300 -p '> ' text || return 0
  case $text in
    '') return 0 ;;
    -) session_dir_set "$sess" || { notice "tagents: could not save the directory of $sess"; return 1; }
       notice "tagents: $sess has no default directory now"; return 0 ;;
    .) [ -n "$row" ] || { notice "tagents: this row has no directory"; return 1; }; text=$row ;;
  esac
  abs=$(abs_dir "$(cfg_expand_dir "$text")") || { notice "tagents: $text is not a directory"; return 1; }
  session_dir_set "$sess" "$abs" || { notice "tagents: could not save the directory of $sess"; return 1; }
  notice "tagents: new agents of $sess start in $(tilde_of "$abs")"
}

# The key's entry: the session of the row under the cursor, or a notice when the row has none (a headless row, a row whose pane is gone).
set_session_dir() {  # <pane> <the row's directory>
  local sess
  sess=$(row_session "${1:-}")
  [ -n "$sess" ] || { notice "tagents: this row belongs to no tmux session"; return 0; }
  prompt 11 --ask-dir "$sess" "${2:-}" && return 0
  ask_dir "$sess" "${2:-}"
}

# The one place a window is created, for a chat and a shell alike; prints the new pane id, its status is tmux's. -d so the window is not selected as a side effect of being created; -c always, because a window made from a command client starts in the caller's directory without it; no command means tmux's default shell; `--` ends tmux's own options, so a command that starts with a dash is the command and not a flag.
# The last resort session does not exist yet (no tmux server running, or none with a session): it is created with the window as its first. Any other name that is gone is a session killed under the caller, and it stays gone.
new_pane_window() {  # <session> <dir> [cmd]
  local sess=$1 dir=$2 cmd=${3:-}
  if { [ "$sess" = "$LAST_RESORT_SESSION" ] || [ -n "$LAUNCH_CREATE" ]; } && ! tmux has-session -t "=$sess" 2>/dev/null; then
    tmux new-session -d -s "$sess" -P -F '#{pane_id}' -c "$dir" ${cmd:+-- "$cmd"} 2>/dev/null
  else
    tmux new-window -d -t "=$sess:" -P -F '#{pane_id}' -c "$dir" ${cmd:+-- "$cmd"} 2>/dev/null
  fi
}

# Says why a launch was refused. The tmux message is for a person at the keyboard; a caller that passed --detach is a program, and what it can read is standard error and the exit status, so there the reason goes to standard error as well and a failed tool call carries its reason.
launch_refusal() {  # <message>
  [ -z "$LAUNCH_DETACH" ] || echo "$1" >&2
  notice "$1"
}

# A model alias and an effort a launch may carry, refused on standard error and as a notice the way `tagents spawn` always has. An empty one is none.
check_model_effort() {  # <model> <effort>
  case $1 in
    -*|*[!]A-Za-z0-9._:[-]*) project_refuse "tagents: \"$1\" is not a model: letters, digits and . _ : [ ] - only, not starting with a dash"; return 1 ;;
  esac
  case $2 in
    ""|low|medium|high|xhigh|max) ;;
    *) project_refuse "tagents: \"$2\" is not an effort: low, medium, high, xhigh or max"; return 1 ;;
  esac
}

# A brief a launch may carry: a readable file, refused on standard error and as a notice the way `tagents spawn` always has.
check_brief() {  # <file>
  [ -f "$1" ] && [ -r "$1" ] || { project_refuse "tagents: --brief \"$1\" is not a readable file"; return 1; }
}

# `tagents --new [--detach] [--brief FILE] [--model ALIAS] [--effort LEVEL] [DIR] [PROFILE]`: the options come in any order, as `--opt value` or `--opt=value`, and the rest are DIR and PROFILE. A brief is read where it is (not copied) and the new chat is told to read it, as `tagents spawn` tells its chat.
new_cmd() {
  local brief="" have_brief="" model="" effort="" pos=() opt abs
  while [ $# -gt 0 ]; do
    case $1 in
      --detach) LAUNCH_DETACH=1 ;;
      --brief=*|--model=*|--effort=*) set -- "${1%%=*}" "${1#*=}" "${@:2}"; continue ;;
      --brief|--model|--effort)
        [ $# -ge 2 ] || { project_refuse "tagents: $1 needs a value"; return 1; }
        opt=$1
        case $opt in --brief) brief=$2; have_brief=1 ;; --model) model=$2 ;; --effort) effort=$2 ;; esac
        shift ;;
      *) pos+=("$1") ;;
    esac
    shift
  done
  if [ -n "$have_brief" ]; then
    check_brief "$brief" || return 1
    abs=$(abs_dir "$(dirname -- "$brief")") || return 1
    LAUNCH_PROMPT="Read your brief at ${abs%/}/${brief##*/} and carry it out."
  fi
  check_model_effort "$model" "$effort" || return 1
  LAUNCH_MODEL=$model; LAUNCH_EFFORT=$effort
  new_agent "${pos[0]:-}" "${pos[1]:-}"
}

# ctrl-n: start a fresh Claude for the project under the cursor, as a new window of <session> (the group the cursor is in). With no session given (`tagents --new`, or the cursor on the group `no window`) the session that owns the project, else the client's, else the current. The directory is normalised to the repo root, so a session started from ~/repo/packages/client makes the new agent a sibling in ~/repo rather than burying it in a subdirectory the tree would file separately. The one exception is a caller that passes `exact`: ctrl-n and ctrl-p do when the session has a saved default directory, and that directory is where the agent starts, with no lift.
new_agent() {  # <dir> [profile] [session] [exact]
  local dir=${1:-} prof=${2:-} sess=${3:-} exact=${4:-} root abs
  [ -n "$dir" ] && [ "$dir" != "(unknown)" ] || dir=$(pwd 2>/dev/null)
  abs=$(abs_dir "$dir") || { launch_refusal "tagents: $dir is not a directory"; return 1; }
  dir=$abs
  # A NAME THAT CAME FROM A HUMAN IS CHECKED FIRST, before a window is created for it. profile_for only ever returns names the config already has; `tagents --new <dir> personl` used to sail straight through to a launch on the default account, which is the exact silent wrong login all of this exists to end. Not profile_named: nothing is being skipped here, the launch is refused. `ask` passes — it is not a profile, it is the instruction to ask for one.
  if [ -n "$prof" ] && [ "$prof" != ask ] && ! profile_exists "$prof"; then
    echo "tagents: no claude profile \"$prof\" in $CONFIG_FILE" >&2
    notice "tagents: no claude profile \"$prof\" in $CONFIG_FILE"
    return 1
  fi
  root=$(repo_root "$dir") || root=$dir
  [ -z "$exact" ] || root=$dir
  [ -n "$sess" ] || sess=$(launch_session "$root")
  # The session name is worked out first because a rule may match on it: an agent for a project that lives in the "work" tmux session is a work agent whatever its directory looks like.
  [ -n "$prof" ] || prof=$(profile_for "$root" "$sess") || prof=""
  if [ "$prof" = ask ]; then
    # A caller with no screen to answer on cannot be shown the dialog: it is told which accounts there are and asked again with one.
    if [ -n "$LAUNCH_DETACH" ]; then
      echo "tagents: the config asks which account $root runs on, and --detach opens no dialog; name one of: $(cfg_children claude.profiles | paste -sd' ' -)" >&2
      return 2
    fi
    # The dialog runs in a popup, a process of its own, which would lose them.
    if [ -n "$LAUNCH_PROMPT$LAUNCH_MODEL$LAUNCH_EFFORT" ]; then
      project_refuse "tagents: the config asks which account $root runs on, and a launch with --brief, --model or --effort opens no dialog; name one of: $(cfg_children claude.profiles | paste -sd' ' -)"
      return 2
    fi
    prompt "$(ask_height)" --ask-profile new "$root" "$sess" && return 0
    ask_profile new "$root" "$sess"
    return 0
  fi
  start_agent "$root" "$sess" "$prof"
}

# ctrl-p: the same thing, but always asking. A rule is a default, not a verdict — one agent in a personal repo that has to run on the work account is an ordinary request, and there is no other way to make it.
new_agent_pick() {  # <dir> [session] [exact]
  local dir=${1:-} sess=${2:-} exact=${3:-} root
  [ -n "$dir" ] && [ "$dir" != "(unknown)" ] || dir=$(pwd 2>/dev/null)
  [ -d "$dir" ] || { notice "tagents: $dir is not a directory"; return 1; }
  # Asked before anything is created: with nothing to choose between, a window out of nowhere for a dialog that cannot open would be for no reason.
  if [ -z "$(cfg_children claude.profiles)" ]; then
    notice "tagents: no claude profiles in $CONFIG_FILE"
    return 0
  fi
  root=$(repo_root "$dir") || root=$dir
  [ -z "$exact" ] || root=$dir
  [ -n "$sess" ] || sess=$(launch_session "$root")
  prompt "$(ask_height)" --ask-profile pick "$root" "$sess" && return 0
  ask_profile pick "$root" "$sess"
}

# ctrl-a: a plain shell in a new window of <session> (the group the cursor is in), starting where the row works: its directory, else the session's own path, else home. Nothing is asked and no chat is recorded, so no resurrect_soon.
new_shell() {  # <dir> [session]
  local dir=${1:-} sess=${2:-} pane idx
  case $dir in /*) [ -d "$dir" ] || dir="" ;; *) dir="" ;; esac
  [ -n "$sess" ] || sess=$(launch_session "$(repo_root "$dir" || printf '%s' "$dir")")
  [ -n "$dir" ] || dir=$(tmux display -p -t "=$sess:" '#{session_path}' 2>/dev/null)
  [ -n "$dir" ] && [ -d "$dir" ] || dir=$HOME
  pane=$(new_pane_window "$sess" "$dir") || {
    notice "tagents: could not open a window in $sess"; return 1; }
  idx=$(tmux display -p -t "$pane" '#{window_index}' 2>/dev/null)
  open_agent "$pane"
  notice "tagents: new shell in $(basename "$(tilde_of "$dir")") ($sess:$idx)"
}

# A directory made absolute, printed; it fails for a name that is not a directory (an empty one is not: `[ -d "" ]` is false) and for a directory that cannot be entered (no search permission), which norm_dir alone would hand back as it was typed, possibly relative. The path is the PHYSICAL one (norm_dir), because tmux's pane_current_path and the session lookup compare physical paths. A relative name is the caller's, and everything downstream of a launch (the repository root, the session that owns it, tmux's `-c`) reads it as a path, so it is resolved here, once. CDPATH is emptied, or a relative name could be looked up elsewhere and `cd` would print where it went into the substitution.
abs_dir() {  # <dir>
  [ -d "$1" ] && (CDPATH= cd -- "$1") 2>/dev/null && norm_dir "$1"
}

# The line a caller finds its new window by: the pane, a tab, and where it is as session:window index. `--window` always prints it, `--new` only with `--detach`, whose caller is a program that cannot look at the screen.
window_line() {  # <pane> <session> <index>
  printf '%s\t%s:%s\n' "$1" "$2" "$3"
}

# `tagents --window [--detach] DIR COMMAND`: the twin of --new for anything that is not an agent, from outside the list. COMMAND is one string the window's shell runs, so the window closes when it ends: a long-running command is what this is for, and a bare `ls` is gone before anyone sees it. The window goes where a chat for DIR would, the session that owns it, is shown like any new window (open_agent) unless --detach, and the line printed is the new pane and where it is, TAB-separated, for a caller that wants to find it again. Exactly two words: a command typed without quotes arrives as several, and the extra ones would be dropped without a word.
new_window() {  # <dir> <command>
  local dir cmd root sess pane idx
  if [ $# -ne 2 ] || [ -z "$1" ] || [ -z "$2" ]; then
    echo "tagents: --window takes a directory and one command, quoted" >&2
    return 2
  fi
  cmd=$2
  dir=$(abs_dir "$1") || { echo "tagents: $1 is not a directory" >&2; return 1; }
  root=$(repo_root "$dir") || root=$dir
  sess=$(launch_session "$root")
  pane=$(new_pane_window "$sess" "$dir" "$cmd")
  [ -n "$pane" ] || { echo "tagents: could not open a window in $sess" >&2; return 1; }
  idx=$(tmux display -p -t "$pane" '#{window_index}' 2>/dev/null)
  [ -n "$LAUNCH_DETACH" ] || open_agent "$pane"
  notice "tagents: new window in $(basename "$(tilde_of "$dir")") ($sess:$idx)"
  window_line "$pane" "$sess" "$idx"
}

# The one place a fresh agent gets a window. Both entry points come through here so the command, the message and the "it is selected like any row" policy are decided once.
start_agent() {  # <root> <session> <profile>
  local root=$1 sess=$2 prof=${3:-} newpane idx cmd
  # Built before the window exists: agent_cmd refuses a profile it cannot account for, and a window on an empty command string would be a bare shell where an agent was asked for.
  cmd=$(agent_cmd "$prof" new) || {
    launch_refusal "tagents: no claude profile \"$prof\" in $CONFIG_FILE"
    return 1; }
  # -d so the window is not selected as a side effect of being created, half built and before its pane id is even known; it is selected once, deliberately, below.
  # The last resort session does not exist yet (no tmux server running, or none with a session): it is created with the chat as its first window. Any other name that is gone is a session killed under the caller, and it stays gone.
  newpane=$(new_pane_window "$sess" "$root" "$cmd")
  [ -n "$newpane" ] || {
    launch_refusal "tagents: could not open a window in $sess"; return 1; }
  idx=$(tmux display -p -t "$newpane" '#{window_index}' 2>/dev/null)
  # OPENED LIKE ANY OTHER AGENT: the viewport shows it and the cursor is on its row. Asking for an agent from the list and being left looking at the previous one was never what the key meant. With no dashboard up the client is simply taken to the new window. A detached start leaves everything where it was.
  [ -n "$LAUNCH_DETACH" ] || open_agent "$newpane"
  resurrect_soon
  notice \
    "tagents: new agent in $(basename "$root") ($sess:$idx)${prof:+ as $prof}"
  [ -z "$LAUNCH_DETACH" ] || window_line "$newpane" "$sess" "$idx"
  return 0
}
