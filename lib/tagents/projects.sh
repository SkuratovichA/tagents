# lib/tagents/projects.sh — a tmux session as a project: a name, a home directory and a main chat
#
# The record is one line per project in projects.tsv: name, home directory, tmux session, profile (empty when none), tab-separated. The session is the name unless the dashboard's own session already has it, then it is <name>-p. Chats that belong to a project say so through TA_ROLE, TA_PROJECT, TA_ADDR, TA_PARENT and TA_TITLE in their environment; the hook files them under tree/<session id> and tree_env reads them back for a restart. `tagents spawn` is how a chat starts a chat of its own and `tagents close` how it ends one.
#
# Part of ./tagents; `tagents --help` is the model this implements.

PROJECTS="$STATE_DIR/projects.tsv"
PROJECT_NAME_MAX=40

# The record of <name>, printed as home, session and profile with tabs between; nothing when there is none.
project_get() {  # <name>
  [ -s "$PROJECTS" ] || return 0
  K=${1:-} LC_ALL=C awk -F"$TAB" 'BEGIN { k = ENVIRON["K"] } $1 == k { print $2 "\t" $3 "\t" $4; exit }' "$PROJECTS"
}

# Replaces the record of <name>. The profile may be empty: the line ends in a tab then, which tsv_put keeps because the value as a whole is not empty.
project_put() {  # <name> <home> <session> [profile]
  local rc=0
  tsv_put "$PROJECTS" "$1" "$2$TAB$3$TAB${4:-}" || rc=1
  signal_ev
  return $rc
}

project_names() {
  [ -s "$PROJECTS" ] || return 0
  LC_ALL=C awk -F"$TAB" '$1 != "" { print $1 }' "$PROJECTS"
}

# The project whose session is <session>, printed; nothing for a plain tmux session.
project_of_session() {  # <session>
  [ -s "$PROJECTS" ] && [ -n "${1:-}" ] || return 0
  S=$1 LC_ALL=C awk -F"$TAB" 'BEGIN { s = ENVIRON["S"] } $3 == s { print $1; exit }' "$PROJECTS"
}

# Why a project was not made: on standard error for a program, on the status line for a person.
project_refuse() {  # <message>
  echo "$1" >&2
  notice "$1"
}

# The LAUNCH_ values a project's chat is started with, empty again.
launch_clear() {
  LAUNCH_ROLE=""; LAUNCH_PROJECT=""; LAUNCH_ADDR=""; LAUNCH_PARENT=""; LAUNCH_TITLE=""; LAUNCH_NAME=""; LAUNCH_MODEL=""; LAUNCH_EFFORT=""; LAUNCH_PROMPT=""
}

# The role, project, address, parent and title a chat of <sid> was started with, put where agent_cmd reads them. A chat with no tree file gets none, and the name is never set: a restart keeps the name the chat already has.
tree_env() {  # <sid>
  launch_clear
  tree_read "${1:-}" || return 0
  LAUNCH_ROLE=$TR_ROLE; LAUNCH_PROJECT=$TR_PROJECT; LAUNCH_ADDR=$TR_ADDR; LAUNCH_PARENT=$TR_PARENT; LAUNCH_TITLE=$TR_TITLE
  return 0
}

# The directory of the Claude config the profile <prof> runs on: the profile's config_dir when it is set and not blank, else the default account's ~/.claude (agent_cmd clears CLAUDE_CONFIG_DIR for those, so the caller's value of it is no part of the answer).
profile_config_root() {  # <profile>
  local d
  if [ -n "${1:-}" ] && d=$(cfg_get "claude.profiles.$1.config_dir") && [ -n "$d" ]; then cfg_expand_dir "$d"; return 0; fi
  printf '%s' "$HOME/.claude"
}

# The newest session id of the main chat of <name> whose transcript is still on the login <prof> runs on; nothing when there is none.
project_last_main() {  # <name> <profile>
  local name=$1 prof=${2:-} root f sid
  root=$(profile_config_root "$prof")
  [ -d "$STATE_DIR/tree" ] || return 0
  for f in $(ls -t "$STATE_DIR/tree" 2>/dev/null); do
    sid=$f
    tree_read "$sid" || continue
    [ "$TR_ROLE" = main ] && [ "$TR_PROJECT" = "$name" ] || continue
    resurrect_has_transcript "$root" "$sid" || continue
    printf '%s' "$sid"
    return 0
  done
  return 0
}

# Starts a chat of a project in a new window of its session, creating the session when it is gone. <sid> resumes that session as the main chat; empty starts a new chat, the main chat named <name> unless the caller has set LAUNCH_ROLE, LAUNCH_ADDR and the rest (spawn does). The window is made detached. Prints nothing; the pane is left in PROJECT_PANE.
project_launch() {  # <name> <home> <session> <profile> [sid]
  local name=$1 home=$2 sess=$3 prof=${4:-} sid=${5:-} cmd
  if [ -n "$sid" ]; then
    launch_clear
    LAUNCH_ROLE=main; LAUNCH_PROJECT=$name; LAUNCH_ADDR=$name
    cmd=$(agent_cmd "$prof" resume "$sid")
  else
    LAUNCH_ROLE=${LAUNCH_ROLE:-main}; LAUNCH_PROJECT=$name; LAUNCH_ADDR=${LAUNCH_ADDR:-$name}; LAUNCH_NAME=$LAUNCH_ADDR
    cmd=$(agent_cmd "$prof" new)
  fi || { launch_clear; return 1; }
  LAUNCH_CREATE=1
  PROJECT_PANE=$(new_pane_window "$sess" "$home" "$cmd")
  LAUNCH_CREATE=""; launch_clear
  [ -n "$PROJECT_PANE" ]
}

# Says why <name> cannot be a project's name and fails, or succeeds: letters, digits, - and _, at most $PROJECT_NAME_MAX, no leading dash, and not the address of a chat whose brief is kept.
project_name_ok() {  # <name>
  case $1 in
    ""|*[!A-Za-z0-9_-]*) project_refuse "tagents: a project name is letters, digits, - and _ only: \"$1\""; return 1 ;;
    -*) project_refuse "tagents: a project name does not start with a dash: \"$1\""; return 1 ;;
  esac
  [ "${#1}" -le "$PROJECT_NAME_MAX" ] || { project_refuse "tagents: a project name is at most $PROJECT_NAME_MAX characters"; return 1; }
  [ ! -e "$STATE_DIR/briefs/$1.md" ] || { project_refuse "tagents: $1 is the address of a chat that was started before, and its brief is kept"; return 1; }
}

# The account the config rules pick for a new chat in <home>, printed (empty when no profile is configured). Status 2 with the profiles named on standard error when the rules ask and nobody can be asked.
project_profile() {  # <home> <session>
  local prof
  prof=$(profile_for "$1" "$2") || prof=""
  if [ "$prof" = ask ]; then
    echo "tagents: the config asks which account $1 runs on; name one of: $(cfg_children claude.profiles | paste -sd' ' -)" >&2
    return 2
  fi
  printf '%s' "$prof"
}

# `tagents project new [--detach] <dir> [name] [profile]`. Exit 0 done, 1 refused, 2 the config asks which account and nobody can be asked. Prints the name, the pane and where it is.
project_new() {  # <dir> [name] [profile]
  local dir=${1:-} name=${2:-} prof=${3:-} home sess idx
  [ -n "$dir" ] || { echo "usage: tagents project new <dir> [name] [profile]" >&2; return 1; }
  home=$(abs_dir "$dir") || { project_refuse "tagents: $dir is not a directory"; return 1; }
  [ -n "$name" ] || name=$(basename "$home" | LC_ALL=C tr -c 'A-Za-z0-9_\n-' '-' | cut -c1-$PROJECT_NAME_MAX)
  project_name_ok "$name" || return 1
  [ -z "$(project_get "$name")" ] || { project_refuse "tagents: $name is a project already"; return 1; }
  sess=$name
  if session_is_cockpit "$name"; then sess=$name-p; fi
  if tmux has-session -t "=$sess" 2>/dev/null; then
    project_refuse "tagents: $sess is a tmux session already"
    return 1
  fi
  if [ -n "$prof" ]; then
    profile_exists "$prof" || { project_refuse "tagents: no claude profile \"$prof\" in $CONFIG_FILE"; return 1; }
  else
    prof=$(project_profile "$home" "$sess") || return 2
  fi
  project_launch "$name" "$home" "$sess" "$prof" || { project_refuse "tagents: could not start the main chat of $name"; return 1; }
  session_dir_set "$sess" "$home"
  project_put "$name" "$home" "$sess" "$prof"
  idx=$(tmux display -p -t "$PROJECT_PANE" '#{window_index}' 2>/dev/null)
  [ -n "$LAUNCH_DETACH" ] || open_agent "$PROJECT_PANE"
  resurrect_soon
  notice "tagents: project $name ($sess)"
  printf '%s\t' "$name"
  window_line "$PROJECT_PANE" "$sess" "$idx"
}

# `tagents project adopt [--detach] <session> [pane]`: a running tmux session becomes the project of its own name. With <pane>, the running chat there becomes the main chat without being touched, and the project's home is the directory that chat runs in, because `claude --resume` finds a session only from the directory it ran in; without, a new main chat starts in a new window of the session, in the session's saved directory else its path. Exit 0 done, 1 refused, 2 the config asks which account and nobody can be asked. Prints the name, the pane and where it is. A third argument, <profile>, is the account the dialog picked for the new main chat (the verb itself has none).
project_adopt() {  # <session> [pane] [profile]
  local sess=${1:-} pane=${2:-} given=${3:-} home sid prof="" idx cwd cfgd hascfg live panes
  [ -n "$sess" ] || { echo "usage: tagents project adopt [--detach] <session> [pane]" >&2; return 1; }
  tmux has-session -t "=$sess" 2>/dev/null || { project_refuse "tagents: $sess is not a running tmux session"; return 1; }
  session_is_cockpit "$sess" && { project_refuse "tagents: $sess is the dashboard's own session"; return 1; }
  if [ -n "$(project_of_session "$sess")" ] || [ -n "$(project_get "$sess")" ]; then
    project_refuse "tagents: $sess is a project already"
    return 1
  fi
  project_name_ok "$sess" || return 1
  home=$(session_dir "$sess")
  [ -n "$home" ] || home=$(tmux display -p -t "=$sess:" '#{session_path}' 2>/dev/null)
  if [ -n "$pane" ]; then
    panes=" $(tmux list-panes -s -t "=$sess" -F '#{pane_id}' 2>/dev/null | tr '\n' ' ') "
    case $panes in *" $pane "*) ;; *) project_refuse "tagents: $pane is not a pane of $sess"; return 1 ;; esac
    live=$(live_set)
    IFS="$US" read -r sid cwd _ cfgd hascfg < <(rec_row "$pane")
    case $live in *" $pane "*) ;; *) sid="" ;; esac
    [ -n "$sid" ] || { project_refuse "tagents: $pane holds no Claude chat tagents knows"; return 1; }
    [ -z "$cwd" ] || home=$cwd
  fi
  home=$(abs_dir "$home") || { project_refuse "tagents: the directory of $sess is gone"; return 1; }
  if [ -n "$pane" ]; then
    if tree_read "$sid" && [ -n "$TR_ROLE" ]; then project_refuse "tagents: the chat in $pane is the $TR_ROLE of $TR_PROJECT already"; return 1; fi
    prof=$(resume_profile "${cfgd:-}" "${hascfg:-0}" "$home" "$sess")
    case $prof in
      dir:*) project_refuse "tagents: the chat in $pane runs on ${prof#dir:}, which no profile names — add a profile for that directory to $CONFIG_FILE first"; return 1 ;;
      ask) prof="" ;;
    esac
    tree_put "$sid" main "$sess" "$sess" "" "" || { project_refuse "tagents: could not write the tree record of $sess"; return 1; }
    project_put "$sess" "$home" "$sess" "$prof" || { rm -f "$STATE_DIR/tree/$sid"; project_refuse "tagents: could not record the project $sess"; return 1; }
  else
    if [ -n "$given" ]; then
      profile_exists "$given" || { project_refuse "tagents: no claude profile \"$given\" in $CONFIG_FILE"; return 1; }
      prof=$given
    else
      prof=$(project_profile "$home" "$sess") || return 2
    fi
    project_launch "$sess" "$home" "$sess" "$prof" || { project_refuse "tagents: could not start the main chat of $sess"; return 1; }
    session_dir_set "$sess" "$home"
    project_put "$sess" "$home" "$sess" "$prof"
    pane=$PROJECT_PANE
    [ -n "$LAUNCH_DETACH" ] || open_agent "$pane"
    resurrect_soon
  fi
  idx=$(tmux display -p -t "$pane" '#{window_index}' 2>/dev/null)
  notice "tagents: project $sess"
  printf '%s\t' "$sess"
  window_line "$pane" "$sess" "$idx"
}

# Enter on a project whose session is gone: the session comes back with the main chat resumed from its last session, or a new one named after the project when none is left.
project_main_start() {  # <name>
  local name=${1:-} rec home sess prof sid
  rec=$(project_get "$name")
  [ -n "$rec" ] || { project_refuse "tagents: no project $name"; return 1; }
  IFS="$TAB" read -r home sess prof <<EOF
$rec
EOF
  if tmux has-session -t "=$sess" 2>/dev/null; then
    show_window "$(tmux display -p -t "=$sess:" '#{window_id}' 2>/dev/null)" ""
    return $?
  fi
  [ -d "$home" ] || { project_refuse "tagents: $(tilde_of "$home") is gone — forget the project or bring the directory back"; return 1; }
  if [ -n "$prof" ] && ! profile_exists "$prof"; then
    project_refuse "tagents: no claude profile \"$prof\" in $CONFIG_FILE"
    return 1
  fi
  sid=$(project_last_main "$name" "$prof")
  project_launch "$name" "$home" "$sess" "$prof" "$sid" || { project_refuse "tagents: could not start the main chat of $name"; return 1; }
  session_dir_set "$sess" "$home"
  [ -n "$LAUNCH_DETACH" ] || open_agent "$PROJECT_PANE"
  resurrect_soon
}

# Removes the record. The session, its saved directory, the transcripts and the tree files stay. Refused while the session is up.
project_forget() {  # <name>
  local name=${1:-} rec home sess prof
  rec=$(project_get "$name")
  [ -n "$rec" ] || { project_refuse "tagents: no project $name"; return 1; }
  IFS="$TAB" read -r home sess prof <<EOF
$rec
EOF
  if tmux has-session -t "=$sess" 2>/dev/null; then
    project_refuse "tagents: $name is running in $sess — close it first"
    return 1
  fi
  tsv_put "$PROJECTS" "$name" || return 1
  signal_ev
}

# `tagents project list`: one project per line (name, home, session, profile). A line that is not four fields is named on standard error and skipped, as the list skips it.
project_list() {
  local n=0 line nf
  [ -s "$PROJECTS" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n + 1))
    nf=$(printf '%s' "$line" | LC_ALL=C awk -F"$TAB" '{ print NF }')
    if [ "$nf" = 4 ]; then printf '%s\n' "$line"
    else echo "tagents: $PROJECTS line $n has $nf fields, not 4 — skipped: $line" >&2; fi
  done <"$PROJECTS"
}

# The directories a project can be made in: the repository roots of the chats on screen, running and closed, one per line.
project_dirs() {
  local d r
  "$SELF" --list 2>/dev/null | LC_ALL=C awk -F"$TAB" '$5 != "" && $5 != "(unknown)" && substr($1, 1, 2) != "p:" { print $5 }' | LC_ALL=C sort -u |
    while IFS= read -r d; do
      [ -d "$d" ] || continue
      r=$(repo_root "$d") || r=$d
      printf '%s\n' "$r"
    done | LC_ALL=C sort -u
}

# The account dialog of a new project: one of the configured profiles, picked in fzf. Status 1 when none is picked.
ask_account() {
  cfg_children claude.profiles | fzf --height=100% --layout=reverse --no-info --prompt='account> ' --header="which account does this project run on"
}

# The project key (+ by default): the dialog that makes a project. A directory (picked from the chats the list knows, or typed), a name (empty is the directory's own) and, when the config asks, an account. Inline when there is no popup.
ask_project() {  # <the row's directory>
  local row=${1:-} out rc query sel dir typed name prof nl='
'
  if [ -d "$row" ]; then cd "$row" || true; fi
  # fzf exits 1 when the typed text matches no row and still prints it; only Esc (130) cancels.
  # shellcheck disable=SC2162
  out=$(project_dirs | fzf --height=100% --layout=reverse --no-info --print-query --prompt='project dir> ' \
          --header="type a directory or pick one of the list · enter makes the project there · esc cancels")
  rc=$?
  [ "$rc" = 130 ] && return 0
  query=${out%%$nl*}; sel=""
  case $out in *"$nl"*) sel=${out#*$nl}; sel=${sel%%$nl*} ;; esac
  # The typed text when it is a directory, else the highlighted row, else the typed text (which then fails).
  dir=""
  [ -n "$query" ] && typed=$(abs_dir "$(cfg_expand_dir "$query")") && dir=$typed
  [ -n "$dir" ] || dir=$sel
  [ -n "$dir" ] || dir=$query
  [ -n "$dir" ] || return 0
  typed=$dir
  dir=$(abs_dir "$(cfg_expand_dir "$dir")") || { notice "tagents: $typed is not a directory"; return 1; }
  printf '\033[1mnew project in %s\033[0m\n' "$(tilde_of "$dir")"
  printf '\033[90ma name (letters, digits, - and _) · empty line is %s\033[0m\n' "$(basename "$dir")"
  # shellcheck disable=SC2162
  IFS= read -e -t 300 -p 'name> ' name || return 0
  prof=$(profile_for "$dir" "${name:-$(basename "$dir")}") || prof=""
  if [ "$prof" = ask ]; then
    prof=$(ask_account) || return 0
  else
    prof=""
  fi
  project_new "$dir" "$name" "$prof" >/dev/null
}

# The key's entry: the dialog as a popup, inline when there is none.
set_new_project() {  # <the row's directory>
  prompt 14 --ask-project "${1:-}" && return 0
  ask_project "${1:-}"
}

# The chats of <session> that can become its project's main chat, one per line: the pane, a tab and the name the list shows for it. A chat that has a place in a project already is left out.
adopt_chats() {  # <session>
  local live p sid
  live=$(live_set)
  for p in $(tmux list-panes -s -t "=${1:-}" -F '#{pane_id}' 2>/dev/null); do
    case $live in *" $p "*) ;; *) continue ;; esac
    sid=$(pane_sid "$p")
    [ -n "$sid" ] || continue
    if tree_read "$sid" && [ -n "$TR_ROLE" ]; then continue; fi
    printf '%s\t%s\n' "$p" "$(preview_name "$p")"
  done
}

# The menu item make project: which chat of <session> becomes the main chat of the project the session turns into, or a new one.
ask_adopt() {  # <session>
  local sess=${1:-} out rc pane prof
  # fzf exits 1 when nothing matches; only a pick (0) goes on.
  out=$({ adopt_chats "$sess"; printf -- '-\tnew main chat\n'; } |
    fzf --height=100% --layout=reverse --no-info --delimiter="$TAB" --with-nth=2 --prompt='main chat> ' \
        --header="$sess becomes a project · enter picks its main chat, a running chat is not restarted · esc cancels")
  rc=$?
  [ "$rc" = 0 ] && [ -n "$out" ] || return 0
  pane=${out%%$TAB*}
  [ "$pane" != - ] && { project_adopt "$sess" "$pane" >/dev/null; return 0; }
  project_adopt "$sess" >/dev/null 2>&1 && return 0
  # Status 2: the rules ask which account, and here somebody can be asked.
  [ $? = 2 ] || return 0
  prof=$(ask_account) || return 0
  project_adopt "$sess" "" "$prof" >/dev/null
}

# The menu item's entry: the picker as a popup, inline when there is none.
set_adopt() {  # <the header's pane>
  local sess
  sess=$(row_session "${1:-}")
  [ -n "$sess" ] || return 0
  prompt 14 --ask-adopt "$sess" && return 0
  ask_adopt "$sess"
}

# The project of a row of the list and the pane of its main chat, as `project<TAB>pane`. A row in no project, and a project whose main chat is not running, are said on the status line and give status 1.
lead_target() {  # <the row's pane>
  local project mp
  project=$(project_of_session "$(row_session "${1:-}")")
  [ -n "$project" ] || { notice "tagents: that row is in no project"; return 1; }
  mp=$(chat_table | P=$project LC_ALL=C awk -F"$TAB" 'BEGIN { p = ENVIRON["P"] } $1 == p && $3 == 1 && $6 == "main" { print $4; exit }')
  [ -n "$mp" ] || { notice "tagents: the main chat of $project is not running — enter on the project row starts it"; return 1; }
  printf '%s\t%s' "$project" "$mp"
}

# A lead under the project of the row, started the way `tagents spawn --role lead` is from the main chat's own shell: spawn finds its caller by $TMUX_PANE, so that is the main chat's pane here, and the lead starts in the project's home.
lead_start() {  # <the row's pane> <title> <one-line brief>
  local t project mp rec home brief out
  t=$(lead_target "${1:-}") || return 1
  project=${t%%$TAB*}; mp=${t#*$TAB}
  [ -n "${3:-}" ] || { notice "tagents: a lead needs a brief"; return 1; }
  rec=$(project_get "$project")
  home=${rec%%$TAB*}
  mkdir -p "$STATE_DIR" || return 1
  brief=$(mktemp "$STATE_DIR/.lead-brief.XXXXXX") || return 1
  printf '%s\n' "$3" >"$brief"
  out=$(TMUX_PANE=$mp project_spawn --role lead --title "$2" --brief "$brief" --dir "$home")
  rm -f "$brief"
  [ -n "$out" ] || return 1
  notice "tagents: started lead ${out%%$TAB*}"
}

# The dialog of the new lead key: a title and a one-line brief.
ask_lead() {  # <the row's pane>
  local title brief
  printf '\033[1mnew lead in %s\033[0m\n' "$(lead_target "${1:-}" | cut -f1)"
  # shellcheck disable=SC2162
  IFS= read -e -t 300 -p 'title> ' title || return 0
  [ -n "$title" ] || return 0
  # shellcheck disable=SC2162
  IFS= read -e -t 300 -p 'brief> ' brief || return 0
  lead_start "${1:-}" "$title" "$brief"
}

# The key's entry: refused at once where there is no main chat to start under, else the dialog as a popup, inline when there is none.
new_lead() {  # <the row's pane>
  lead_target "${1:-}" >/dev/null || return 0
  prompt 10 --ask-lead "${1:-}" && return 0
  ask_lead "${1:-}"
}

# The part of an address a title makes: lowercase letters, digits and dashes, at most 24 characters, "chat" when nothing of the title is left.
title_slug() {  # <title>
  local s
  s=$(printf '%s' "$1" | LC_ALL=C tr 'A-Z' 'a-z' | LC_ALL=C tr -c 'a-z0-9' '-' | LC_ALL=C tr -s '-')
  s=${s#-}; s=${s%-}
  s=${s:0:24}; s=${s%-}
  printf '%s' "${s:-chat}"
}

# What is appended to the brief of a chat a chat started: who started it, how to report, and for a lead how to start workers.
spawn_footer() {  # <parent> <role> <project> <address>
  local parent=$1 role=$2 project=$3 addr=$4
  printf '%s\n' '---'
  printf 'You were started by `%s`, a Claude Code session on this machine, as a %s of the project `%s`. Your own address is `%s`.\n' "$parent" "$role" "$project" "$addr"
  printf '\nWhen you are done, when you have failed, or when you need a decision only `%s` can make, send it one message with the SendMessage tool (to: `%s`). The first line says the outcome on its own, then the evidence, then what is left. A question for the person at the keyboard is asked here, in this chat, and is not sent up.\n' "$parent" "$parent"
  [ "$role" = lead ] || return 0
  printf '\nYou may start workers of your own with `tagents spawn --role worker --title <text> --brief <file>` and end one with `tagents close <address>`. After you start one, subscribe to its idle notice (SendMessage to its address with notify_when_idle set and no message) and end your turn; you are woken when it stops. `tagents tree` lists your workers and what each one is doing.\n'
}

# The chat whose shell this runs in, put in CH_ROLE, CH_PROJECT, CH_ADDR: the pane in $TMUX_PANE, its record's session id, that session's tree file. Status 3 with no pane to ask about, 1 for a pane that is no chat of a project.
chat_here() {
  local sid
  [ -n "${TMUX_PANE:-}" ] || { echo "tagents: $1 runs in the shell of a chat inside tmux" >&2; return 3; }
  CH_ROLE=""; CH_PROJECT=""; CH_ADDR=""
  sid=$(pane_sid "$TMUX_PANE")
  if tree_read "$sid"; then CH_ROLE=$TR_ROLE; CH_PROJECT=$TR_PROJECT; CH_ADDR=$TR_ADDR; fi
  [ -n "$CH_ADDR" ] && return 0
  case $1 in
    tree) project_refuse "tagents: tree runs in the shell of a chat of a project — this pane is none" ;;
    *) project_refuse "tagents: only a project's main chat or a lead can start a chat, and only a parent can close one — this pane is neither" ;;
  esac
  return 1
}

# Every chat the tree files know, one line each: address, parent's address, 1 when it runs (a live pane whose record names it) else 0, the pane, its state, its role, the session id, the title, the epoch second of the record's last write (the hook rewrites it on every event of the chat) and its detail (the last four of a chat that runs only, but the session id and title of every one). The chats that do not run come first, the older tree file before the newer, and the ones that do last, so a reader that keeps the last line of an address gets the running one, else the newest file.
chat_table() {
  local live f key sid run="" runsid=" "
  live=$(live_set)
  while IFS= read -r f; do
    key=${f##*/}; key=${key%.tsv}
    case $key in s-*) continue ;; esac
    case $live in *" %$key "*) ;; *) continue ;; esac
    rec_read "$key" || continue
    sid=$REC_SID
    tree_read "$sid" || continue
    runsid="$runsid$sid "
    run="$run$TR_ADDR$TAB$TR_PARENT${TAB}1$TAB%$key$TAB$REC_STATE$TAB$TR_ROLE$TAB$sid$TAB$TR_TITLE$TAB$REC_TIME$TAB$REC_DETAIL
"
  done < <(state_files)
  for sid in $(ls -tr "$STATE_DIR/tree" 2>/dev/null); do
    case $runsid in *" $sid "*) continue ;; esac
    tree_read "$sid" || continue
    [ -z "$TR_ADDR" ] || printf '%s\t%s\t0\t\t\t%s\t%s\t%s\t\t\n' "$TR_ADDR" "$TR_PARENT" "$TR_ROLE" "$sid" "$TR_TITLE"
  done
  printf '%s' "$run"
}

# `tagents tree`, run from a chat's own shell: a header and one line for every chat below the caller, the caller left out, a parent before its children and siblings by address. Eight fields, tab-separated: address, role, parent, state (the record's word for a chat that runs, closed for one no pane runs), seconds since the chat's last event (- for a closed chat), the whole session id, the title and the detail (what it is doing). Exit 0, 1 for a pane that is no chat of a project, 3 outside tmux.
project_tree() {
  local rc now
  [ $# -eq 0 ] || { echo "usage: tagents tree" >&2; return 1; }
  chat_here tree; rc=$?
  [ "$rc" = 0 ] || return "$rc"
  now=$(date +%s)
  printf 'address\trole\tparent\tstate\tseconds\tsession\ttitle\tdoing\n'
  chat_table | ME=$CH_ADDR NOW=$now LC_ALL=C awk -F"$TAB" 'BEGIN { me = ENVIRON["ME"]; now = ENVIRON["NOW"] + 0 }
    {
      a = $1
      if (!(a in role)) { n++; addr[n] = a }
      par[a] = $2; run[a] = $3; st[a] = $5; role[a] = $6; sid[a] = $7; title[a] = $8; tm[a] = $9; det[a] = $10
    }
    function emit(x,   secs, state) {
      state = (run[x] == 1) ? st[x] : "closed"
      secs = "-"
      if (run[x] == 1 && tm[x] ~ /^[0-9]+$/) { secs = now - tm[x]; if (secs < 0) secs = 0 }
      print x "\t" role[x] "\t" par[x] "\t" state "\t" secs "\t" sid[x] "\t" title[x] "\t" det[x]
    }
    function walk(p,   i, j, k, cnt, kid, t) {
      cnt = 0
      for (i = 1; i <= n; i++) if (par[addr[i]] == p && addr[i] != me && addr[i] != p) kid[++cnt] = addr[i]
      for (j = 2; j <= cnt; j++) { t = kid[j]; k = j - 1; while (k >= 1 && kid[k] > t) { kid[k + 1] = kid[k]; k-- } kid[k + 1] = t }
      # Every address has one parent and the caller and the parent are skipped above, so a walk from the caller reaches an address once and ends.
      for (j = 1; j <= cnt; j++) { emit(kid[j]); walk(kid[j]) }
    }
    END { walk(me) }'
}

# One line on standard error when the account <prof> runs on holds or refuses messages from other sessions, so a child's report would not arrive on its own. Silent for accept, no key, no file, a file that is not JSON and no jq; never fails.
inbound_warn() {  # <profile>
  local file v how
  file=$(profile_config_root "${1:-}")/settings.json
  [ -r "$file" ] && command -v jq >/dev/null 2>&1 || return 0
  v=$(jq -r '.crossSessionInbound // empty | strings' "$file" 2>/dev/null) || return 0
  case $v in
    hold) how="held for an approval and can expire" ;;
    refuse) how=refused ;;
    *) return 0 ;;
  esac
  echo "tagents: this account has crossSessionInbound set to \"$v\" in $file: a message from the new chat is $how, so its report will not arrive on its own" >&2
  return 0
}

# `tagents spawn --role lead|worker --title <text> --brief <file> [--dir <dir>] [--model <alias>] [--effort <level>]`, run from a chat's own shell: a new chat in a new window of the project's session, which knows its role, project, parent, title and brief. Prints the address, the pane and where it is. Exit 0 done, 1 refused, 3 not in a chat's pane.
project_spawn() {
  local role="" title="" brief="" dir="" model="" effort="" opt rc project rec home sess prof base addr n running names copy idx abs
  while [ $# -gt 0 ]; do
    case $1 in
      --role=*|--title=*|--brief=*|--dir=*|--model=*|--effort=*) set -- "${1%%=*}" "${1#*=}" "${@:2}"; continue ;;
      --role|--title|--brief|--dir|--model|--effort)
        [ $# -ge 2 ] || { project_refuse "tagents: $1 needs a value"; return 1; }
        opt=$1
        case $opt in --role) role=$2 ;; --title) title=$2 ;; --brief) brief=$2 ;; --dir) dir=$2 ;; --model) model=$2 ;; --effort) effort=$2 ;; esac
        shift 2 ;;
      *) echo "usage: tagents spawn --role lead|worker --title <text> --brief <file> [--dir <dir>] [--model <alias>] [--effort <level>]" >&2; return 1 ;;
    esac
  done
  chat_here spawn; rc=$?
  [ "$rc" = 0 ] || return "$rc"
  case $role in
    lead|worker) ;;
    *) project_refuse "tagents: --role is lead or worker, not \"$role\""; return 1 ;;
  esac
  case $CH_ROLE:$role in
    main:*|lead:worker) ;;
    worker:*) project_refuse "tagents: a worker cannot start chats"; return 1 ;;
    *) project_refuse "tagents: a lead can start workers only, not a $role"; return 1 ;;
  esac
  title=${title//$TAB/ }; title=${title//$'\n'/ }; title=${title//$'\r'/ }
  while [ "${title# }" != "$title" ]; do title=${title# }; done
  while [ "${title% }" != "$title" ]; do title=${title% }; done
  title=${title:0:80}
  [ -n "$title" ] || { project_refuse "tagents: --title is empty"; return 1; }
  [ -f "$brief" ] && [ -r "$brief" ] || { project_refuse "tagents: --brief \"$brief\" is not a readable file"; return 1; }
  abs=$(abs_dir "${dir:-$PWD}") || { project_refuse "tagents: ${dir:-$PWD} is not a directory"; return 1; }
  dir=$abs
  project=$CH_PROJECT
  rec=$(project_get "$project")
  [ -n "$rec" ] || { project_refuse "tagents: no project $project"; return 1; }
  IFS="$TAB" read -r home sess prof <<EOF
$rec
EOF
  if [ -z "$model" ] && [ "$role" = worker ]; then
    model=$(cfg_get projects.worker_model) || model=""
    [ -n "$model" ] || model=sonnet
  fi
  case $model in
    -*|*[!]A-Za-z0-9._:[-]*) project_refuse "tagents: \"$model\" is not a model: letters, digits and . _ : [ ] - only, not starting with a dash"; return 1 ;;
  esac
  case $effort in
    ""|low|medium|high|xhigh|max) ;;
    *) project_refuse "tagents: \"$effort\" is not an effort: low, medium, high, xhigh or max"; return 1 ;;
  esac
  # The address is the parent's name for the part below it. It is taken when a project has that name, when a chat that runs has it, or when its brief copy exists (a closed chat keeps its copy, and a chat started a moment ago has no record yet). The copy is created empty and exclusively, so of two spawns that pick the same address one gets it and the other goes on to the next.
  base=$CH_ADDR-$(title_slug "$title")
  [ "$CH_ROLE" = main ] && base=$project-$(title_slug "$title")
  running=" $(chat_table | LC_ALL=C awk -F"$TAB" '$3 == 1 { printf "%s ", $1 }')"
  names=" $(project_names | paste -sd' ' -) "
  mkdir -p "$STATE_DIR/briefs" || { project_refuse "tagents: could not make $STATE_DIR/briefs"; return 1; }
  addr=$base; n=2
  while :; do
    copy="$STATE_DIR/briefs/$addr.md"
    case $running$names in
      *" $addr "*) ;;
      *) [ ! -e "$copy" ] && (set -C; : >"$copy") 2>/dev/null && break ;;
    esac
    addr=$base-$n; n=$((n + 1))
  done
  {
    cat -- "$brief"
    [ -z "$(tail -c 1 "$brief")" ] || printf '\n'
    printf '\n'
    spawn_footer "$CH_ADDR" "$role" "$project" "$addr"
  } >"$copy" || { rm -f "$copy"; project_refuse "tagents: could not write $copy"; return 1; }
  LAUNCH_ROLE=$role; LAUNCH_ADDR=$addr; LAUNCH_PARENT=$CH_ADDR; LAUNCH_TITLE=$title; LAUNCH_MODEL=$model; LAUNCH_EFFORT=$effort
  LAUNCH_PROMPT="Read your brief at $copy and carry it out."
  project_launch "$project" "$dir" "$sess" "$prof" || { rm -f "$copy"; project_refuse "tagents: could not open a window in $sess"; return 1; }
  idx=$(tmux display -p -t "$PROJECT_PANE" '#{window_index}' 2>/dev/null)
  resurrect_soon
  inbound_warn "$prof"
  printf '%s\t' "$addr"
  window_line "$PROJECT_PANE" "$sess" "$idx"
}

# `tagents close <address> [--force]`: ends the running chat of that address and every running chat under it, deepest first, the way the kill dialog does after a yes. Only a parent of the chat may; a chat in the state working stops it unless --force. Tree files and brief copies stay, so a closed chat resumes into its place. Exit 0 done, 1 refused or a pane that did not end (named on standard error, the rest are still closed), 3 not in a chat's pane.
project_close() {
  local target="" force="" rc rows head members pane addr st failed=0
  while [ $# -gt 0 ]; do
    case $1 in
      --force) force=1 ;;
      -*) echo "usage: tagents close <address> [--force]" >&2; return 1 ;;
      *) [ -z "$target" ] || { echo "usage: tagents close <address> [--force]" >&2; return 1; }; target=$1 ;;
    esac
    shift
  done
  [ -n "$target" ] || { echo "usage: tagents close <address> [--force]" >&2; return 1; }
  chat_here close; rc=$?
  [ "$rc" = 0 ] || return "$rc"
  rows=$(chat_table | ME=$CH_ADDR T=$target LC_ALL=C awk -F"$TAB" 'BEGIN { me = ENVIRON["ME"]; t = ENVIRON["T"] }
    { par[$1] = $2; if ($3 == 1) { n++; ra[n] = $1; rp[$1] = $4; rs[$1] = $5 } }
    END {
      found = 0; mine = 0
      for (k = 1; k <= n; k++) if (ra[k] == t) found = 1
      a = par[t]; for (i = 0; i < 12 && a != ""; i++) { if (a == me) mine = 1; a = par[a] }
      print "T\t" found "\t" mine
      for (k = 1; k <= n; k++) {
        x = ra[k]; d = 0; a = x
        while (d < 12 && a != "" && a != t) { a = par[a]; d++ }
        if (a == t) print d "\t" rp[x] "\t" x "\t" rs[x]
      }
    }')
  head=${rows%%$'\n'*}
  case $head in
    "T${TAB}0${TAB}"*) project_refuse "tagents: no running chat has the address $target"; return 1 ;;
    "T${TAB}1${TAB}0") project_refuse "tagents: only a parent can close its descendants — $CH_ADDR is no parent of $target"; return 1 ;;
  esac
  members=$(printf '%s\n' "$rows" | LC_ALL=C sed 1d | LC_ALL=C sort -t"$TAB" -k1,1nr)
  if [ -z "$force" ]; then
    while IFS="$TAB" read -r _ pane addr st; do
      [ "$st" = working ] || continue
      project_refuse "tagents: $addr is working — close it with --force, or wait for it"
      return 1
    done <<EOF
$members
EOF
  fi
  while IFS="$TAB" read -r _ pane addr st; do
    [ -n "$pane" ] || continue
    if end_agent "$pane"; then printf 'closed\t%s\n' "$addr"
    else echo "tagents: could not end $addr (pane $pane)" >&2; failed=1; fi
  done <<EOF
$members
EOF
  return $failed
}

# The bare verb: `tagents project new|adopt|forget|list …`.
project_cmd() {
  local what=${1:-}
  [ $# -eq 0 ] || shift
  case $what in
    new)    if [ "${1:-}" = --detach ]; then LAUNCH_DETACH=1; shift; fi
            project_new "$@" ;;
    adopt)  if [ "${1:-}" = --detach ]; then LAUNCH_DETACH=1; shift; fi
            project_adopt "$@" ;;
    forget) project_forget "${1:-}" ;;
    list)   project_list ;;
    *)      echo "usage: tagents project new [--detach] <dir> [name] [profile] | tagents project adopt [--detach] <session> [pane] | tagents project forget <name> | tagents project list" >&2
            return 1 ;;
  esac
}
