# lib/tagents/projects.sh — a tmux session as a project: a name, a home directory and a main chat
#
# The record is one line per project in projects.tsv: name, home directory, tmux session, profile (empty when none), tab-separated. The session is the name unless the dashboard's own session already has it, then it is <name>-p. Chats that belong to a project say so through TA_ROLE, TA_PROJECT and TA_ADDR in their environment; the hook files them under tree/<session id> and tree_env reads them back for a restart.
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

# The role, project and address a chat of <sid> was started with, put where agent_cmd reads them. A chat with no tree file gets none, and the name is never set: a restart keeps the name the chat already has.
tree_env() {  # <sid>
  LAUNCH_ROLE=""; LAUNCH_PROJECT=""; LAUNCH_ADDR=""; LAUNCH_NAME=""
  [ -n "${1:-}" ] && [ -r "$STATE_DIR/tree/$1" ] || return 0
  IFS="$TAB" read -r LAUNCH_ROLE LAUNCH_PROJECT LAUNCH_ADDR _ <"$STATE_DIR/tree/$1" || true
  return 0
}

# The newest session id of the main chat of <name> whose transcript is still on the login <prof> runs on; nothing when there is none.
project_last_main() {  # <name> <profile>
  local name=$1 prof=${2:-} root f sid role proj
  root=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
  if [ -n "$prof" ] && root=$(cfg_get "claude.profiles.$prof.config_dir"); then root=$(cfg_expand_dir "$root"); fi
  [ -d "$STATE_DIR/tree" ] || return 0
  for f in $(ls -t "$STATE_DIR/tree" 2>/dev/null); do
    sid=$f
    IFS="$TAB" read -r role proj _ <"$STATE_DIR/tree/$sid" || true
    [ "$role" = main ] && [ "$proj" = "$name" ] || continue
    resurrect_has_transcript "$root" "$sid" || continue
    printf '%s' "$sid"
    return 0
  done
  return 0
}

# Starts the main chat of a project, creating its session when it is gone. <sid> resumes that session, empty starts a new chat named <name>. Prints nothing; the pane is left in PROJECT_PANE.
project_launch() {  # <name> <home> <session> <profile> [sid]
  local name=$1 home=$2 sess=$3 prof=${4:-} sid=${5:-} cmd
  if [ -n "$sid" ]; then
    tree_env "$sid"
    LAUNCH_ROLE=main; LAUNCH_PROJECT=$name; LAUNCH_ADDR=$name
    cmd=$(agent_cmd "$prof" resume "$sid")
  else
    LAUNCH_ROLE=main; LAUNCH_PROJECT=$name; LAUNCH_ADDR=$name; LAUNCH_NAME=$name
    cmd=$(agent_cmd "$prof" new)
  fi || { LAUNCH_ROLE=""; LAUNCH_PROJECT=""; LAUNCH_ADDR=""; LAUNCH_NAME=""; return 1; }
  LAUNCH_CREATE=1
  PROJECT_PANE=$(new_pane_window "$sess" "$home" "$cmd")
  LAUNCH_CREATE=""; LAUNCH_ROLE=""; LAUNCH_PROJECT=""; LAUNCH_ADDR=""; LAUNCH_NAME=""
  [ -n "$PROJECT_PANE" ]
}

# `tagents project new [--detach] <dir> [name] [profile]`. Exit 0 done, 1 refused, 2 the config asks which account and nobody can be asked. Prints the name, the pane and where it is.
project_new() {  # <dir> [name] [profile]
  local dir=${1:-} name=${2:-} prof=${3:-} home sess idx
  [ -n "$dir" ] || { echo "usage: tagents project new <dir> [name] [profile]" >&2; return 1; }
  home=$(abs_dir "$dir") || { project_refuse "tagents: $dir is not a directory"; return 1; }
  [ -n "$name" ] || name=$(basename "$home" | LC_ALL=C tr -c 'A-Za-z0-9_\n-' '-' | cut -c1-$PROJECT_NAME_MAX)
  case $name in
    ""|*[!A-Za-z0-9_-]*) project_refuse "tagents: a project name is letters, digits, - and _ only: \"$name\""; return 1 ;;
    -*) project_refuse "tagents: a project name does not start with a dash: \"$name\""; return 1 ;;
  esac
  [ "${#name}" -le "$PROJECT_NAME_MAX" ] || { project_refuse "tagents: a project name is at most $PROJECT_NAME_MAX characters"; return 1; }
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
    prof=$(profile_for "$home" "$sess") || prof=""
    if [ "$prof" = ask ]; then
      echo "tagents: the config asks which account $home runs on; name one of: $(cfg_children claude.profiles | paste -sd' ' -)" >&2
      return 2
    fi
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

# alt-n: the dialog that makes a project. A directory (picked from the chats the list knows, or typed), a name (empty is the directory's own) and, when the config asks, an account. Inline when there is no popup.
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
    prof=$(cfg_children claude.profiles | fzf --height=100% --layout=reverse --no-info --prompt='account> ' --header="which account does this project run on") || return 0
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

# The bare verb: `tagents project new|forget …`.
project_cmd() {
  local what=${1:-}
  [ $# -eq 0 ] || shift
  case $what in
    new)    if [ "${1:-}" = --detach ]; then LAUNCH_DETACH=1; shift; fi
            project_new "$@" ;;
    forget) project_forget "${1:-}" ;;
    list)   project_list ;;
    *)      echo "usage: tagents project new [--detach] <dir> [name] [profile] | tagents project forget <name> | tagents project list" >&2
            return 1 ;;
  esac
}
