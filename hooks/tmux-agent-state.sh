#!/bin/sh
# Publish Claude Code session state into tmux so `tagents` can render a live
# dashboard of every agent running under tmux.
#
# Registered in ~/.claude/settings.json for SessionStart, UserPromptSubmit, PreToolUse, PostToolUse, Notification, Stop, SubagentStop and SessionEnd. `tagents setup` does the registering, from hooks/claude-settings.json, and only adds what is missing.
#
# THREE KINDS OF RECORD go into ~/.claude/agent-state, and deciding which one a
# session gets is the whole of the classification below. All of them carry the
# same first seven fields, the last being the CLAUDE_CONFIG_DIR the session runs
# on; the two pane-less kinds add more.
#
#   <pane>.tsv   A SESSION THAT OWNS A PANE — seven fields and not one more,
#                which is what every reader of such a record still expects. The
#                coarse state is mirrored onto the pane option @agent, read by
#                the status bar.
#   s-<sid>.tsv  A SESSION WITH NO PANE ANYWHERE IN ITS ANCESTRY — a headless
#                `claude -p` run by a daemon or a launchd job. Three fields
#                more: 8 the pid of its claude process (there is no pane to ask
#                tmux about, so that pid is the whole of "is it still running"),
#                9 $TA_LOG, 10 $TA_LABEL. No tmux option is ever set for one.
#                This used to be where those sessions were dropped, which is why
#                the busiest agents on the machine were invisible.
#   s-<sid>.tsv  A CHILD SESSION — a `claude -p` that an agent started from its
#   (12 fields)  own Bash tool. It is a separate conversation with a session id
#                of its own, and it INHERITS $TMUX_PANE from the agent that
#                spawned it: keyed by that pane it overwrote the parent's record
#                on every event, wiped the parent's subagent counters and
#                deleted the record outright on SessionEnd. Two fields beyond a
#                headless one: 11 the parent's record key ("83" or "s-<sid>"),
#                12 the parent's session id. A child NEVER touches the pane it
#                inherited — no @agent, no `set -up`, and its subagent files are
#                keyed by its own session. Fields 9 and 10 are its own or empty:
#                a $TA_LOG or $TA_LABEL that any ancestor was started with was
#                inherited through the environment and names that ancestor.
#
# WHO THE PARENT IS is decided at SessionStart and cached in the record.
# $CLAUDE_PID — the pid of the claude process this hook is running inside — is
# the anchor: with it unset there is no ancestry to reason about and the hook
# classifies exactly as it did before children existed. One pass over `ps` and
# the pane map answers four questions at once: which pane this session's own
# ancestry reaches, which process is its claude, whether a claude sits STRICTLY
# ABOVE it in the chain (that one is a parent session), and whether the
# $TMUX_PANE we inherited is a pane of the server we can actually see. Then:
#
#   1. a claude above us — the parent is that process's session: the s-*.tsv
#      that names its pid, or else the pane our own chain reaches;
#   2. no claude above us, but $TMUX_PANE names a live pane our own chain does
#      NOT reach: we only inherited it, so its session is the parent. A sibling
#      suspended in the same pane and a `claude --resume` there both reach it,
#      so neither is ever mistaken for a child;
#   3. otherwise the pane our chain reaches — or the one we were handed when the
#      walk found none, or no pane at all.
#
# THE PULL REQUEST NUMBERS A SESSION MENTIONS go to <state dir>/prs/<session id>, one line, the 20 mentioned most recently, so the dashboard's search finds the session by the number of its pull request. They are the one more field of the jq call that parses the event (the last of the fields read below), so an event that names no number costs a string test; SessionEnd with the reason clear removes the file, as it does the tags.
#
# AN EVENT STREAM FOR WHATEVER FOLLOWS THE SESSIONS. While the file
# <state dir>/events.on exists, the events worth reacting to (a question, a
# permission prompt, a finished turn, a session start or end) are also appended,
# one line each, to <state dir>/events.tsv, which the notify plugin follows. With
# the switch absent the cost is one `[ -e ]`; with it present, one builtin printf.
# SessionStart is the one exception: it first checks the size of history.tsv and
# of events.tsv for rotation, one `wc` for each file that exists (two at most).
#
# Runs on every tool call, so it stays deliberately cheap: one jq, one tmux, and
# on every event but SessionStart one awk read of the record instead of a `ps`.
# The payload goes straight from stdin into jq, which also reads the clock, so
# there is no cat and no date.
#
# AND THE TMUX CALL IS ALSO THE DOORBELL. The dashboard no longer polls: its
# refresher sleeps on the tmux channel tagents-ev (see refresher in lib/tagents/
# refresh.sh) and this is what wakes it. The signal is the FIRST command of the
# call, ahead of the option write, because a failed command in a tmux command
# list skips the ones after it (a pane that has just closed is a failed set), and
# a record that was written must be announced. An event with no pane (a headless
# session, a child), or one that only touched a subagent's file, makes the same
# signal on its own. With no server running it fails quietly, and nothing is
# lost: a refresher that is not there is not waiting.
#
# THE RING IS COUNTED. Two signals sent while nobody waits on a channel cancel
# each other, so the same call first adds one to the global option @tagents_evgen
# (EV_BUMP below), and the refresher waits only while that number has not moved
# since its last look (see refresher). The bump is a format the server evaluates:
# it starts no program, and it cannot fail, so the signal is still ahead of every
# command that can. EV_BUMP is a copy of the one in lib/tagents/core.sh, which this
# POSIX sh script cannot source; tests/refresh.sh pins the two to each other.

# A WARNING A SUBAGENT ASKED FOR. A permission prompt of a background subagent
# arrives as a Notification with no agent id, so it blocks the session's record,
# and the subagent's own events never touch that record again. So that the row
# does not keep its warning until the main conversation speaks, a notification that
# blocks the record while the main conversation has no call of its own waiting
# writes <state dir>/perm/<key>: the state and detail to go back to, and the
# subagents that had a call in flight (a second notification adds its own to the
# list). The last of them to send an event puts the
# state back (see perm_agent_went); any event of the main conversation that rewrites
# the record, and SessionEnd, remove the file. No file, no cost: a subagent event
# tests for it with a shell builtin.

set -u

EV_BUMP='#{e|+|:#{@tagents_evgen},1}'

# Every file this hook creates is read by the same user only; without this, a
# rotated events.tsv is recreated by the next append with the default umask while
# the plugin creates it 0600.
umask 077

command -v jq >/dev/null 2>&1 || exit 0

dir=${TA_STATE_DIR:-$HOME/.claude/agent-state}
{ [ -d "$dir/sub" ] && [ -d "$dir/prompt" ]; } || mkdir -p "$dir/sub" "$dir/prompt" 2>/dev/null || exit 0

# Fields are joined with the unit separator rather than a tab: tab counts as IFS
# whitespace, so `read` would collapse the (usually empty) agent_id field and
# shift every remaining value one slot to the left.
us=$(printf '\037')

line=$(jq -r --arg us "$us" --arg home "${HOME:-}" '
  def clip: if (length > 90) then (.[0:89] + "…") else . end;
  def one:  tostring | gsub("[\\r\\n\\t]+"; " ") | gsub($us; " ")
            | gsub("^ +| +$"; "") | clip;
  # The event stream carries more text than the dashboard detail, so it has its
  # own, longer clip. Whitespace runs collapse to one space and the ellipsis
  # counts toward the 240 characters.
  def clipt: if (length > 240) then (.[0:239] + "…") else . end;
  def fld:  (. // "") | tostring | gsub("[\\r\\n\\t]"; " ") | gsub($us; " ")
            | gsub("^ +| +$"; "");
  def txt:  fld | gsub(" +"; " ") | clipt;
  # A path argument is short: relative to the session cwd when it lies under it,
  # else with ~ for the home directory (the home itself is ~), else as it is. A
  # string that is only a prefix of the path ("/a/b" of "/a/bc/x") is not a
  # directory above it, a cwd ending in a slash is the directory without it, and
  # a cwd of / is above everything and so shortens nothing. The home rule is the
  # tilde of list.sh, closed.sh, timeline.sh, core.sh and tusage, pinned to this
  # one by section 28 of tests/tusage.sh.
  def sp($cwd): ($cwd | if length > 1 and endswith("/") then .[:-1] else . end) as $c
                | if type != "string" then .
                  elif $c != "" and $c != "/" and startswith($c + "/") then .[($c | length) + 1:]
                  elif $home != "" and (. == $home or startswith($home + "/")) then "~" + .[($home | length):]
                  else . end;
  def arg:  (.cwd // "") as $cwd
            | (.tool_input // {})
            | (.command // (.file_path | sp($cwd)) // .pattern // (.path | sp($cwd)) // .url
               // .description // .prompt // "") | tostring;
  # A Notification is not automatically something to act on. Claude Code sends
  # one when it wants a decision ("Claude needs your permission to use Bash"),
  # and it also sends one after ~60s of silence purely to say the turn is over
  # and it is your move — which is the same situation Stop already reports. The
  # second kind is folded into "done" and carries no text: the state column
  # already says it, and repeating "Claude is waiting for your input" on every
  # such row was noise. Only a real ask keeps the "blocked" state, and there the
  # message is the whole point, so it is kept verbatim.
  def idleping: ((.notification_type // .notificationType // "") == "idle_prompt")
                or ((.message // "") | test("waiting for your input"; "i"));
  # THE PULL REQUEST NUMBERS AN EVENT MENTIONS, space separated, at most five. The texts looked at are the prompt, the command of a Bash call, the last message of a turn, and, for a Bash call that made a pull request, everything its response says; the response of any other command is never read, so a listing does not file thirty numbers. A text is clipped to its first 200000 characters. Three patterns, found in the order they stand in the text: pull/N or pulls/N not glued to a word before it (a URL, a refspec, a gh api path), a gh pr command with the number right after the verb and ending the word (the 2 of 2>&1 is not one, nor is the 643 of a merge with a flag before it; a quote or a backtick after it is fine, so a command inside bash -c is read), and the words PR or pull request with a number of one to seven digits after a hash, or of two to seven digits after a blank, so a plan with PR 1 and PR 2 in it files nothing.
  def prtexts($e): . as $h
            | if   $e == "UserPromptSubmit" then [$h.prompt]
              elif $e == "Stop"             then [$h.last_assistant_message]
              elif ($e == "PreToolUse" or $e == "PostToolUse") and $h.tool_name == "Bash"
                   then (($h.tool_input.command // "") | tostring) as $c
                        | [$c] + (if $e == "PostToolUse" and ($c | contains("gh pr create"))
                                  then [[$h.tool_response | .. | strings] | join(" ")] else [] end)
              else [] end;
  def prnums:
    [ .[] | select(type == "string") | .[0:200000] as $t
      | [ ($t | match("(?<![A-Za-z0-9_-])pulls?/([0-9]{1,7})(?![0-9])"; "g")),
          ($t | match("\\bgh\\s+pr\\s+[a-z]+\\s+#?([0-9]{1,7})(?=$|[\\s;|)&\"\u0027\u0060])"; "g")),
          ($t | match("\\b(?:pr|pull request)[ \t]*#([0-9]{1,7})\\b|\\b(?:pr|pull request)[ \t]+([0-9]{2,7})\\b"; "gi")) ]
      | sort_by(.offset) | .[] | (.captures[0].string // .captures[1].string) ]
    | reduce .[] as $n ([]; if any(.[]; . == $n) then . else . + [$n] end)
    | .[0:5] | join(" ");
  . as $h
  | ($h.hook_event_name // "") as $e
  | (if   $e == "Notification"     then (if ($h | idleping) then ["done", ""]
                                         else ["blocked", ($h.message // "")] end)
     elif $e == "Stop"             then ["done",    ""]
     elif $e == "UserPromptSubmit" then ["working", ($h.prompt // "")]
     elif $e == "PreToolUse"       then ["working", (($h.tool_name // "tool")
                                                     + (($h | arg) | if . == "" then "" else " " + . end))]
     elif $e == "PostToolUse"      then ["working", (($h.tool_name // "tool") + " ✓"
                                                     + (($h | arg) | if . == "" then "" else " " + . end))]
     elif $e == "SessionStart"     then ["new",     ("session " + ($h.source // "start"))]
     elif $e == "SessionEnd"       then ["gone",    ""]
     elif $e == "SubagentStop"     then ["subdone", ""]
     else                               ["working", $e] end) as [$state, $detail]
  | [(now|floor), $e, ($h.agent_id // ""), $state,
     ($h.session_id // ""), ($h.cwd // ""), ($h.transcript_path // ""),
     ($detail | one),
     (if $e == "PreToolUse" or $e == "PostToolUse" then ($h.tool_name // "") else "" end),
     ((if   $e == "Notification" then ($h.notification_type // $h.notificationType // "")
       elif $e == "SessionStart" then ($h.source // "")
       elif $e == "SessionEnd"   then ($h.reason // "")
       elif $e == "SubagentStop" then ($h.agent_type // "")
       else "" end) | txt),
     (if   $e == "Notification" then (try ($h.message // "" | txt) catch "")
      elif $e == "PreToolUse" and $h.tool_name == "AskUserQuestion"
           then (try ($h.tool_input.questions[0].question // "" | txt) catch "")
      elif $e == "PreToolUse" and $h.tool_name == "ExitPlanMode"
           then (try ($h.tool_input.plan | split("\n")
                      | first(.[] | fld | select(. != "")) // "" | .[0:1000]
                      | sub("^#+ "; "") | txt) catch "")
      elif $e == "Stop"
           then (try ($h.last_assistant_message | split("\n")
                      | first(.[] | fld | select(. != "")) // "" | .[0:1000] | txt) catch "")
      else "" end),
     (env.TA_LABEL // "" | txt), (env.CLAUDE_CONFIG_DIR // ""),
     (if $e == "PreToolUse" or $e == "PostToolUse" then ($h.tool_use_id // "") else "" end),
     (try ($h | prtexts($e) | prnums) catch "")]
  | map(tostring | gsub("[\\r\\n\\t]"; " ") | gsub($us; " "))
  | join($us)
' 2>/dev/null) || exit 0
[ -n "$line" ] || exit 0

IFS="$us" read -r now event agent state sid cwd transcript detail etool esub etext elabel econfig etid eprs <<EOF
$line
EOF

# THE PULL REQUEST NUMBERS A SESSION MENTIONS are kept in $dir/prs/<sid>: one line, numbers separated by single spaces, the 20 mentioned most recently, the latest last (a number mentioned again moves to the end, and the one mentioned longest ago goes when a new one would make 21). The list hides them behind the row so the dashboard's search finds the session by the number of the pull request it works on, because the session is not trusted to tag itself with one. Here, before any early exit, so an event of a subagent counts for its session, and an event that mentions no number costs this one test. The file is rewritten only when the line changed, through a temporary file like tree/<sid> below; its name and directory are lib/tagents/tags.sh's (tests/tags.sh pins the two). There is no lock: of two events of one session in flight at once the later write wins, and a number lost that way comes back at its next mention.
if [ -n "$eprs" ] && [ -n "$sid" ]; then
  case $sid in */*|.|..) ;; *)
    prl=
    [ -r "$dir/prs/$sid" ] && IFS= read -r prl <"$dir/prs/$sid"
    prn=
    for pro in $prl; do
      case " $eprs " in *" $pro "*) ;; *) prn="$prn $pro" ;; esac
    done
    prn="$prn $eprs"
    prn=${prn# }
    if [ "$prn" != "$prl" ]; then
      prc=0
      for pro in $prn; do prc=$((prc + 1)); done
      while [ "$prc" -gt 20 ]; do prn=${prn#* }; prc=$((prc - 1)); done
      { [ -d "$dir/prs" ] || mkdir -p "$dir/prs" 2>/dev/null; } &&
        printf '%s\n' "$prn" >"$dir/prs/.$sid.$$" 2>/dev/null &&
        { mv -f "$dir/prs/.$sid.$$" "$dir/prs/$sid" 2>/dev/null || rm -f "$dir/prs/.$sid.$$"; }
    fi ;;
  esac
fi

# ---------------------------------------------------------------------------
# WHOSE RECORD THIS EVENT BELONGS TO
# ---------------------------------------------------------------------------
pane=; key=; headless=0
parkey=; parsid=; parlbl=          # the parent, when this turns out to be a child
cpid=; clog=; clbl=                # fields 8, 9 and 10 of a pane-less record
mine=; wcpid=; pclaude=; nmap=0; known=0

# $CLAUDE_PID is the pid of the claude running this hook. Parent detection runs
# only when it is there and is a number; without it every rule below is skipped
# and the hook behaves exactly as it always has.
own=; hasown=0
case "${CLAUDE_PID:-}" in
  ''|*[!0-9]*) ;;
  *) own=$CLAUDE_PID; hasown=1 ;;
esac
[ -n "$own" ] || own=$$

# Who a record belongs to and what it is called, in ONE read of it: both
# questions are asked of the same file at the same moment everywhere below.
rec_parent() {  # <record file> — sets parsid and parlbl
  parsid=; parlbl=
  IFS="$us" read -r parsid parlbl <<EOF
$(LC_ALL=C awk -F'	' -v OFS="$us" 'NR==1 { print $3, $10; exit }' "$1" 2>/dev/null)
EOF
}

# AN INHERITED $TA_LOG AND $TA_LABEL NAME AN ANCESTOR, NOT THIS SESSION. A child
# started from an agent's Bash tool inherits the whole environment: the label, so
# every child of tg-orchestrator called itself tg-orchestrator, and the log, so
# its preview tailed the PARENT's log and its own transcript was never looked at.
# Both are blanked here, where the family is being read anyway.
#
# Up the WHOLE chain, not just to the parent: by the time a grandchild starts,
# its parent's own record has had both fields blanked already, so a comparison
# with the parent alone would let the root's values through at the second
# generation. Bounded at eight hops, and it stops at a missing record or at a
# pane record — which carries neither field and names no parent of its own.
ta_disown() {
  dk=$parkey; di=0
  while [ -n "$dk" ] && [ "$di" -lt 8 ]; do
    [ -e "$dir/$dk.tsv" ] || break
    IFS="$us" read -r da9 da10 da11 <<EOF
$(LC_ALL=C awk -F'	' -v OFS="$us" 'NR==1 { print $9, $10, $11; exit }' \
       "$dir/$dk.tsv" 2>/dev/null)
EOF
    [ -n "$clog" ] && [ "$clog" = "${da9:-}" ] && clog=
    [ -n "$clbl" ] && [ "$clbl" = "${da10:-}" ] && clbl=
    [ -n "$clog" ] || [ -n "$clbl" ] || return 0
    dk=${da11:-}; di=$((di + 1))
  done
  # A PANED PARENT HAS NO FIELD 10 to compare against: the label it was started
  # with lives only in the history, on the `start` line of its session. One awk
  # over a file this hook already touches, and off the hot path — classify() is
  # the expensive branch in any case.
  if [ -n "$clbl" ] && [ -n "${parsid:-}" ] && [ -e "$dir/history.tsv" ]; then
    dhl=$(LC_ALL=C awk -F'	' -v s="$parsid" \
              '$2 == "start" && $3 == s { l = $5 } END { print l }' \
              "$dir/history.tsv" 2>/dev/null)
    [ -n "${dhl:-}" ] && [ "$dhl" = "$clbl" ] && clbl=
  fi
}

# ONE PASS OVER THE PROCESS TABLE ANSWERS FOUR QUESTIONS, and it is the only
# pass this hook ever makes. Which pane this session's ancestry reaches, if any;
# which process is the claude running it, the only liveness signal a session
# with NO pane has (the dashboard cannot ask tmux about a pane that does not
# exist, so it kill -0s that pid instead); whether a claude sits above us, which
# is what makes this session somebody's child; and how much of the pane map we
# could see at all, so "that pane is not ours" can be told from "there was no
# server to ask". The claude test is the one live_panes makes in tagents, so
# both sides agree on what a claude is.
ta_walk() {
  walk=$({
    tmux list-panes -a -F 'MAP #{pane_pid} #{pane_id}' 2>/dev/null
    ps -eo pid=,ppid=,comm= 2>/dev/null
  } | LC_ALL=C awk -v own="$own" -v claim="${TMUX_PANE:-}" '
      $1 == "MAP" { pane[$2] = $3; nmap++; if ($3 == claim) known = 1; next }
      { pid = $1; up[pid] = $2; c = $0
        sub(/^[ \t]*[0-9]+[ \t]+[0-9]+[ \t]+/, "", c)
        if (index(c, "/claude/versions/") > 0 || c ~ /\/claude$/ || c == "claude") cl[pid] = 1 }
      END {
        q = own; p = ""; cp = ""; pc = ""; step = 0
        for (i = 0; i < 50 && q != "" && q != "0" && q != "1"; i++) {
          if (q in cl) {
            if (cp == "") cp = q
            # STRICTLY above: our own claude is not our parent.
            if (step > 0 && pc == "") pc = q
          }
          if (q in pane) { p = pane[q]; break }
          q = up[q]; step++
        }
        # One line, colon-joined: a pane id is %<digits> and everything else
        # here is a number, so no field can ever contain the separator and the
        # shell splits it without a second process.
        print p ":" cp ":" pc ":" (nmap + 0) ":" (known + 0)
      }')
  mine=${walk%%:*};    walk=${walk#*:}
  wcpid=${walk%%:*};   walk=${walk#*:}
  pclaude=${walk%%:*}; walk=${walk#*:}
  nmap=${walk%%:*}
  known=${walk#*:}
  # A pane id is %<number>. Anything else means the walk latched onto something
  # that is not a pane, and naming a state file after it would leave junk named
  # after nothing (that is where a stray ".tsv" comes from).
  case "$mine" in %[0-9]*) ;; *) mine= ;; esac
  case "${nmap:-}" in ''|*[!0-9]*) nmap=0 ;; esac
}

# The full classification: the walk, then the three rules. Run at SessionStart
# and in the one fallback below, never on the hot path.
classify() {
  ta_walk
  parkey=; parsid=; parlbl=
  if [ "$hasown" = 1 ]; then
    if [ -n "$pclaude" ]; then
      # 1(a) THE PARENT HAS NO PANE OF ITS OWN — it is headless, or is itself a
      # child — so it is not in the pane map at all and only its own record
      # names its pid. set -u is on and the glob stays literal when nothing
      # matches it, which is what the redirect is for.
      pfile=$(LC_ALL=C awk -F'	' -v p="$pclaude" 'FNR==1 && $8 == p { print FILENAME; exit }' \
                "$dir"/s-*.tsv 2>/dev/null)
      if [ -n "$pfile" ]; then
        parkey=${pfile##*/}; parkey=${parkey%.tsv}
        rec_parent "$pfile"
      elif [ -n "$mine" ]; then
        # 1(b) ...or it is the claude sitting in the pane our chain reaches.
        parkey=${mine#%}
        rec_parent "$dir/$parkey.tsv"
      fi
    fi
    # 2. THE INHERITED PANE. A pane of a server we can see, occupied by
    # somebody, that our own chain does not reach: we were handed $TMUX_PANE
    # through the environment and it is not ours. This is a property of THIS
    # session, which is what makes it safe — a sibling suspended with ctrl-z and
    # a `claude --resume` in the same pane both reach that pane and neither is a
    # child, while an orphan whose parent has already exited still is one.
    if [ -z "$parkey" ] && [ -n "${TMUX_PANE:-}" ] && [ "$nmap" -gt 0 ] &&
       [ "$known" = 1 ] && [ "$mine" != "$TMUX_PANE" ]; then
      parkey=${TMUX_PANE#%}
      rec_parent "$dir/$parkey.tsv"
    fi
  fi
  if [ -n "$parkey" ] && [ -n "${sid:-}" ]; then
    pane=; headless=1; key="s-$sid"
  else
    # 3. NOT A CHILD. Ancestry beats an inherited environment variable where
    # there is any: the walk resolving to a pane is a fact about this process,
    # while $TMUX_PANE is only what we were started with. With no pane in the
    # ancestry the inherited one is still the best answer there is, which is
    # what a hook with no $CLAUDE_PID at all falls back to for everything.
    parkey=; parsid=; parlbl=
    pane=$mine
    [ -n "$pane" ] || pane=${TMUX_PANE:-}
    case "$pane" in %[0-9]*) ;; *) pane= ;; esac
  fi
  if [ "$hasown" = 1 ]; then cpid=$own; else cpid=$wcpid; fi
  # The hook's parent IS the claude process — Claude Code runs the command as a
  # simple command, so the shell it starts execs this script in place. Only the
  # fallback, for the case the walk found no ancestor that ps calls claude (a
  # wrapper, a renamed binary, a test stub). Left empty rather than defaulted if
  # even that is unset: the reader treats an unusable pid as "not running",
  # which is the honest answer, while a 0 would be read as a whole process group.
  [ -n "$cpid" ] || cpid=${PPID:-}
  clog=${TA_LOG:-}
  clbl=${TA_LABEL:-}
  # Neither is this session's if the family it has just been filed under was
  # started with it; the row then falls back to the session's own ai-title, and
  # the preview to its own transcript.
  if [ -n "$parkey" ]; then ta_disown; fi
}

if [ "$event" = SessionStart ]; then
  # SessionStart always re-decides from scratch and ignores the cache: this is
  # the one event that knows the conversation is starting here and now.
  classify
  # A stale child record must not re-adopt a session that has just been decided
  # to live in a pane of its own — it would win rule 1 of §2.5 on the very next
  # event and key everything back under s-<sid>.
  if [ -n "$pane" ] && [ -n "${sid:-}" ]; then
    rm -f "$dir/s-$sid.tsv" 2>/dev/null
    # ...and when you last typed into it, which is what the row was ordered on.
    rm -f "$dir/prompt/s-$sid" 2>/dev/null
  fi
else
  # THE HOT PATH: one awk read and no `ps` at all.
  if [ -n "${sid:-}" ] && [ -e "$dir/s-$sid.tsv" ]; then
    # 1. A pane-less record of THIS session — headless or child. Field 8 says
    # which claude wrote it: when that is not us the record was left by an
    # earlier, crashed run of a conversation now resumed somewhere else, and
    # re-deciding is the only honest answer.
    IFS="$us" read -r c8 c9 c10 c11 c12 <<EOF
$(LC_ALL=C awk -F'	' -v OFS="$us" 'NR==1 { print $8, $9, $10, $11, $12; exit }' \
       "$dir/s-$sid.tsv" 2>/dev/null)
EOF
    if [ "$hasown" = 0 ] || [ "$c8" = "$own" ]; then
      key="s-$sid"; headless=1; pane=
      cpid=$c8; clog=$c9; clbl=$c10; parkey=$c11; parsid=$c12
    else
      # Not our record — and that is a reason to think again about where this
      # session belongs, not a reason to fall back to the pane we were handed.
      # A child whose SessionStart went missing has exactly this shape, and step
      # 2 would have written the parent's pane for it.
      redecide=1
    fi
  fi
  if [ "${redecide:-0}" = 1 ]; then
    classify
  elif [ -z "$key" ]; then
    # A pane id is %<number>, and anything else in $TMUX_PANE names nothing: a
    # state file called after it would be junk named after junk, so it is not a
    # fast path at all and goes the long way like everybody else.
    tp=
    case "${TMUX_PANE:-}" in %[0-9]*) tp=$TMUX_PANE ;; esac
    if [ -n "$tp" ]; then
      # 2. The pane we were handed, but only while we can prove the record in it
      # is ours. A record we cannot prove is ours is never overwritten blindly —
      # that is what sent the walk after it instead.
      rec_parent "$dir/${tp#%}.tsv"
      if [ -z "$parsid" ] || [ "$parsid" = "${sid:-}" ]; then
        pane=$tp; key=${pane#%}; headless=0
        parkey=; parsid=; parlbl=
        cpid=${PPID:-}; clog=${TA_LOG:-}; clbl=${TA_LABEL:-}
      else
        classify
      fi
    else
      # 3. Nothing to go on: walk, exactly as this hook always did here.
      classify
    fi
  fi
fi

if [ -z "$key" ]; then
  if [ -n "$pane" ]; then
    key=${pane#%}
  else
    # NO PANE ANYWHERE IN THE ANCESTRY: a headless `claude -p` started by a
    # daemon or a launchd job. `s-<session id>` is the key tagents state_files()
    # already accepts for a session that owns no pane, and with no id there is
    # nothing to key on at all.
    [ -n "${sid:-}" ] || exit 0
    key="s-$sid"
    headless=1
  fi
fi

# A session started as a BACKGROUND JOB has no $TMUX_PANE, so the walk above
# resolves it to whatever pane its ancestor chain reaches — which is the pane of
# the session that spawned it, already occupied by a different, live
# conversation. Keying state by pane then makes the two silently overwrite each
# other: the parent agent's row starts showing the background job's session id,
# name and token counts. Observed live. Give the intruder its own key rather
# than letting it steal the pane's. (A child proper is already keyed by its own
# session above; this is the same rule for the cases no ancestry explains.)
if [ "$headless" = 0 ] && [ -z "${TMUX_PANE:-}" ] && [ -n "${sid:-}" ] &&
   [ -e "$dir/$key.tsv" ]; then
  owner=$(LC_ALL=C awk -F'	' 'NR==1 { print $3 }' "$dir/$key.tsv" 2>/dev/null)
  if [ -n "$owner" ] && [ "$owner" != "$sid" ]; then
    key="s-$sid"
    headless=1
    pane=
  fi
fi

# ---------------------------------------------------------------------------
# WHEN THE OWNER LAST TYPED — one file per session, holding nothing but that
# epoch second. Written on UserPromptSubmit and on nothing else, which is the
# whole point: the record above is rewritten on every tool call, so an age taken
# from it restarts at 0:00 the moment an agent picks up a tool, and a list
# sorted on it reshuffles while you watch. This one moves once per turn, when
# you send something, so it is both a stable sort key and the answer to "how
# long since my last message" — i.e. how much of the one-hour prompt cache is
# left. Its own file rather than an eighth field, so the record stays byte for
# byte what every reader of it already expects.
# ---------------------------------------------------------------------------
if [ "$event" = UserPromptSubmit ] && [ -z "${agent:-}" ]; then
  printf '%s\n' "$now" >"$dir/prompt/$key" 2>/dev/null
fi

# Move a log over 5 MiB aside to <file>.1 (replacing the one there). Used on
# SessionStart only, which is rare enough that the size check costs nothing.
rotate() {
  [ -e "$1" ] || return 0
  rsz=$(wc -c <"$1" 2>/dev/null || echo 0)
  if [ "${rsz:-0}" -gt 5242880 ]; then mv -f "$1" "$1.1"; fi
  return 0
}

# ---------------------------------------------------------------------------
# Append-only history, read by `tagents --timeline`. Only three event kinds get
# logged, so this stays a handful of lines per session instead of one per tool
# call: session start, end of a turn — which is what makes "was working at this
# time" derivable even for a session killed without SessionEnd — and end.
# ---------------------------------------------------------------------------
if [ -z "${agent:-}" ]; then
  hist=
  case "$event" in
    SessionStart) hist=start ;;
    Stop)         hist=turn ;;
    SessionEnd)   hist=end ;;
  esac
  if [ -n "$hist" ]; then
    [ "$hist" = start ] && rotate "$dir/history.tsv"
    # TA_LABEL is optional: export it before starting claude and the timeline
    # has a name for the session from its first line, without waiting for one to
    # be typed in the dashboard.
    # A CHILD GETS A SEVENTH COLUMN and nobody else does — the parent's session
    # id, which is how the closed-session picker knows not to offer a child as a
    # conversation to resume. The line stays six fields wide for every other
    # session, byte for byte what it always was, and every reader projects
    # $1..$6 explicitly.
    if [ -n "$parkey" ]; then
      printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$now" "$hist" "${sid:-}" "" "$clbl" "${cwd:-}" "${parsid:-}"
    else
      printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$now" "$hist" "${sid:-}" "$pane" "${TA_LABEL:-}" "${cwd:-}"
    fi >>"$dir/history.tsv" 2>/dev/null
  fi
fi

# ---------------------------------------------------------------------------
# THE EVENT STREAM, for the notify plugin: one line per event worth reacting to,
# appended to events.tsv while the switch events.on exists. The plugin creates
# the switch when it starts following the file and removes it when it stops, so
# an idle machine pays one `[ -e ]` per hook call and nothing else. The switch is
# a plain file (the plugin creates it by opening it for append). Placed before the
# subagent block on purpose: a SubagentStop with an agent_id exits there.
# Every notification type is written, idle ones included, because telling them
# apart is the plugin's job. A PreToolUse is written only for the two tools that
# ask the owner something; every other tool call would be noise at this rate. The
# PostToolUse of those same two tools is written as well, with the tool in the
# tool column and no text: Claude Code fires it when the owner answers the form
# or approves the plan, and that is how the plugin knows to withdraw the notice
# it posted for the question.
# The text column (12) holds, per event: a Notification's message, a question's
# first question, an ExitPlanMode plan's first line, and for Stop the first
# non-empty line of last_assistant_message. Stop carries its own text because
# Claude Code fires the hook before it writes the final assistant record to the
# transcript, so a reader of the transcript at that moment sees an older turn.
# The text goes into this line only, never into the state or history record.
# The pane column is empty for an s-<sid> key: a background job re-keyed above
# still holds its PARENT's pane in $pane, and a click on its notification must
# never dock the parent's chat. All sanitising was done by the jq call above,
# so nothing here can cost the state record below. The rotation mirrors the
# history one (the shared rotate function): normally the follower trims the file
# itself, so this only fires when a follower died and left the switch on.
# ---------------------------------------------------------------------------
if [ -e "$dir/events.on" ]; then
  ev=
  case "$event" in
    SessionStart|UserPromptSubmit|Stop|SubagentStop|SessionEnd|Notification) ev=1 ;;
    PreToolUse|PostToolUse) case "$etool" in AskUserQuestion|ExitPlanMode) ev=1 ;; esac ;;
  esac
  if [ -n "$ev" ]; then
    [ "$event" = SessionStart ] && rotate "$dir/events.tsv"
    case "$key" in s-*) epane= ;; *) epane=$pane ;; esac
    # a pane-less session's label is its record's: an inherited one is blanked
    case "$key" in s-*) elabel=$clbl ;; esac
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
      "$now" "$event" "$key" "${sid:-}" "${agent:-}" "$epane" "${cwd:-}" "${transcript:-}" \
      "${econfig:-}" "${etool:-}" "${esub:-}" "${etext:-}" "${elabel:-}" \
      >>"$dir/events.tsv" 2>/dev/null
  fi
fi

# THE RING, in the two shapes this hook needs. ring_only wakes the dashboard and
# touches no pane option (a subagent file that came or went, a session with no
# pane); ring_agent is the call that ends every event that rewrote a record: with a
# pane it also mirrors the state onto @agent <state>. The signal is the first
# command of the call, ahead of the option write (see the top of this file).
ring_only() {
  tmux set -gF @tagents_evgen "$EV_BUMP" \; wait-for -S tagents-ev 2>/dev/null
}
ring_agent() {  # <state>
  if [ -n "$pane" ]; then
    tmux set -gF @tagents_evgen "$EV_BUMP" \; wait-for -S tagents-ev \; set -p -t "$pane" @agent "$1" 2>/dev/null
  else
    ring_only
  fi
}

# A call is FINISHED when the mark follows the first word: "<Tool> ✓" or
# "<Tool> ✓ <argument>", which is what a PostToolUse writes. Text that merely
# ends in " ✓" (a command line, a prompt) is not.
is_fin() {  # <detail>
  fw=${1%% *}
  [ -n "$fw" ] || return 1
  case "${1#"$fw"}" in
    ' ✓'|' ✓ '*) return 0 ;;
  esac
  return 1
}

# perm/<key>: what a warning that a subagent asked for goes back to. Three lines:
# the state, its detail, and the agents that had a call in flight, each between
# spaces (" a1 a2 "). Written through a temp file, like a record.
perm_put() {  # <state> <detail> <list>
  [ -d "$dir/perm" ] || mkdir -p "$dir/perm" 2>/dev/null
  printf '%s\n%s\n%s\n' "$1" "$2" "$3" >"$dir/perm/.$key.$$" 2>/dev/null &&
    { mv -f "$dir/perm/.$key.$$" "$dir/perm/$key" 2>/dev/null || rm -f "$dir/perm/.$key.$$"; }
}

# A SUBAGENT THAT ASKED GOES ON — the other half of perm_remember further down.
# Called only when perm/<key> exists. An event of a subagent on the list takes it
# off the list; when the list is empty and the record is still the blocked one of
# this session, the state and detail from before the notification go back into it.
# The tmux call is the one the end of this hook makes, so it sets rung and the
# bump below is skipped.
perm_agent_went() {
  pstate=; pdetail=; plist=
  { IFS= read -r pstate; IFS= read -r pdetail; IFS= read -r plist; } <"$dir/perm/$key" 2>/dev/null
  # a memory that cannot be read or was cut short names no state to go back to
  [ -n "$pstate" ] || { rm -f "$dir/perm/$key"; return 0; }
  case "$plist" in *" $agent "*) ;; *) return 0 ;; esac
  plist="${plist%%" $agent "*} ${plist#*" $agent "}"
  case "$plist" in
    *[!\ ]*) perm_put "$pstate" "$pdetail" "$plist"; return 0 ;;
  esac
  rm -f "$dir/perm/$key"
  tmpf="$dir/.$key.$$"
  if TA_PSTATE=$pstate TA_PDETAIL=$pdetail LC_ALL=C awk -F'\t' -v OFS='\t' -v sid="${sid:-}" '
       NR == 1 { if ($2 != "blocked" || $3 != sid) exit; $2 = ENVIRON["TA_PSTATE"]; $6 = ENVIRON["TA_PDETAIL"]; ok = 1 }
       { print }
       END { exit !ok }' "$dir/$key.tsv" >"$tmpf" 2>/dev/null; then
    mv -f "$tmpf" "$dir/$key.tsv" 2>/dev/null || rm -f "$tmpf"
    rung=1
    ring_agent "$pstate"
  else
    rm -f "$tmpf"
  fi
  return 0
}

# ---------------------------------------------------------------------------
# Subagents are tracked per (key, agent_id) so the dashboard can show how much
# is fanned out under a session without clobbering the session's own state. A
# child's key is its own, so its subagents no longer wipe the parent's.
# ---------------------------------------------------------------------------
rung=
if [ -n "${agent:-}" ]; then
  had=; [ -e "$dir/sub/$key.$agent" ] && had=1
  case "$state" in
    subdone|gone) rm -f "$dir/sub/$key.$agent" ;;
    *) printf '%s\t%s\n' "$now" "${detail:-}" >"$dir/sub/$key.$agent" 2>/dev/null ;;
  esac
  # After the file: the restore rings, and a reload that the ring wakes must not
  # find the row restored while it still counts the subagent that went.
  [ -e "$dir/perm/$key" ] && perm_agent_went
  # The dashboard draws how many subagents a session has, so a file that appeared
  # or went is announced. A rewrite of one that was already there is not: a busy
  # subagent calls a tool several times a second, and none of those changes the
  # count, so the line stays what it was (a program per tool call, for nothing).
  case "$state" in
    subdone|gone) [ -n "$had" ] && [ -z "$rung" ] && ring_only ;;
    *)            [ -n "$had" ] || [ -n "$rung" ] || ring_only ;;
  esac
  exit 0
fi

# SubagentStop without an agent_id carries no identity — leave those entries to
# the dashboard's age-based pruning.
[ "$state" = "subdone" ] && exit 0

if [ "$state" = "gone" ]; then
  # /CLEAR DROPS THE TAGS of the session it ends, and no other ending does: a resumed or resurrected session keeps its id and has to come back with them. Not inside the owner guard below, which is about the pane record. The file name is lib/tagents/tags.sh's (tests/tags.sh pins the two), and this is the only cost of any other event: none, the branch is a string test.
  if [ "$esub" = "clear" ] && [ -n "${sid:-}" ] && [ -e "$dir/tags.tsv" ]; then
    K=$sid LC_ALL=C awk -F'	' 'BEGIN { k = ENVIRON["K"] } $1 == k { hit = 1; next } { print } END { exit !hit }' "$dir/tags.tsv" >"$dir/tags.tsv.$$" 2>/dev/null &&
      mv -f "$dir/tags.tsv.$$" "$dir/tags.tsv" 2>/dev/null || rm -f "$dir/tags.tsv.$$"
  fi
  # The pull request numbers go the same way, and for the same reason: /clear is a new conversation, any other ending is a session that may come back with its id. A guard on the id keeps a name with a slash out of the path.
  if [ "$esub" = "clear" ] && [ -n "${sid:-}" ]; then
    case $sid in */*|.|..) ;; *) [ -e "$dir/prs/$sid" ] && rm -f "$dir/prs/$sid" ;; esac
  fi
  # A PARENT TAKES ITS FINISHED CHILDREN WITH IT. Off the hot path, so it can
  # afford a pass over the pane-less records: every child of this session whose
  # own claude is gone is a row nobody can do anything with. A child still
  # RUNNING is kept and simply renders at the top level once the parent's row
  # has gone.
  if [ -n "${sid:-}" ]; then
    for kidf in "$dir"/s-*.tsv; do
      [ -e "$kidf" ] || continue
      IFS="$us" read -r kpar kpid <<EOF
$(LC_ALL=C awk -F'	' -v OFS="$us" 'NR==1 { print $12, $8; exit }' "$kidf" 2>/dev/null)
EOF
      [ "$kpar" = "$sid" ] || continue
      case ${kpid:-} in
        ''|0|*[!0-9]*) ;;
        *) kill -0 "$kpid" 2>/dev/null && continue ;;
      esac
      kidkey=${kidf##*/}; kidkey=${kidkey%.tsv}
      rm -f "$kidf"
      rm -f "$dir/sub/$kidkey".* 2>/dev/null
      rm -f "$dir/prompt/$kidkey" "$dir/perm/$kidkey" 2>/dev/null
    done
  fi
  # SID-GUARDED WHATEVER THIS SESSION TURNED OUT TO BE: a record that names
  # another conversation is somebody else's, and dropping it (and its subagent
  # counters, and its pane option) on our way out is the bug this hook had.
  gowner=$(LC_ALL=C awk -F'	' 'NR==1 { print $3 }' "$dir/$key.tsv" 2>/dev/null)
  if [ -z "$gowner" ] || [ "$gowner" = "${sid:-}" ]; then
    rm -f "$dir/$key.tsv" "$dir/$key.tools" "$dir/perm/$key"
    rm -f "$dir/sub/$key".* 2>/dev/null
    # ...and when you last typed into it, which is what the row was ordered on.
    rm -f "$dir/prompt/$key" 2>/dev/null
    # No pane, no pane option to unset — and `-t ""` is not a no-op to tmux, it
    # is "the current pane", i.e. somebody else's. A child never has one.
    if [ -n "$pane" ]; then
      tmux set -gF @tagents_evgen "$EV_BUMP" \; wait-for -S tagents-ev \; set -up -t "$pane" @agent 2>/dev/null
    else
      ring_only
    fi
  fi
  exit 0
fi

# A finished turn means no subagent of this session can still be running.
[ "$state" = "done" ] && rm -f "$dir/sub/$key".* 2>/dev/null

# A LATE PostToolUse MUST NOT OVERWRITE A NEWER STATE. Claude Code runs the PostToolUse of a tool call that finishes after a new message interrupted the turn, so it can arrive after the next turn's Notification (blocked) or Stop (done) and would put the session back to "working" with nothing running. The tool_use_ids of the PreToolUse events of the current turn are kept in <key>.tools, one per line, emptied by UserPromptSubmit and Stop. A PostToolUse that finds the record blocked or done is applied only when its id is in that list: a permission prompt answered for a call of this turn still unblocks the row, a call of an earlier turn changes nothing. No id (an older Claude Code) means the old behaviour. Shell builtins only, so no process is added.
tools="$dir/$key.tools"
case "$event" in
  UserPromptSubmit|Stop) [ -e "$tools" ] && : >"$tools" 2>/dev/null ;;
  PreToolUse)
    if [ -n "$etid" ]; then
      # One sidecar per session and no SessionEnd for a headless one, so the sweep lives here, on the path that creates the file and not on every event.
      [ -e "$tools" ] || find "$dir" -maxdepth 1 -name '*.tools' -mtime +2 -delete 2>/dev/null
      printf '%s\n' "$etid" >>"$tools" 2>/dev/null
    fi ;;
  PostToolUse)
    if [ -n "$etid" ]; then
      cur=; [ -r "$dir/$key.tsv" ] && IFS="	" read -r _ cur _ <"$dir/$key.tsv"
      case "$cur" in
        blocked|done)
          # No sidecar (a hook upgraded mid-turn, a pruned file) means nothing is known about the turn, so the event applies as it did before the sidecar existed.
          inturn=1
          if [ -e "$tools" ]; then
            inturn=
            while IFS= read -r tl; do [ "$tl" = "$etid" ] && inturn=1; done <"$tools"
          fi
          [ -n "$inturn" ] || exit 0 ;;
      esac
    fi ;;
esac

# A WARNING ASKED FOR BY A SUBAGENT. The record below is about to change, so this
# is the last moment to look at what it was. Any event of the main conversation
# that rewrites it ends what perm/<key> remembers (the test is a shell builtin, so
# the common path starts nothing); a notification that is not the idle ping may
# start a memory, or add to the one there is.
#
# perm_remember writes perm/<key> (see perm_put) when the notification may come
# from a subagent: the main conversation has no call of its own waiting, and some
# subagent has one in flight. The subagent branch above puts the state back when
# the last of them goes on. A second notification while a memory exists keeps the
# state and detail it holds and adds the subagents in flight now.
#   No call of the main conversation waits when the record was "done", or was
#   "working" with a finished call ("<Tool> ✓" or "<Tool> ✓ <argument>"), a detail that is "Agent" or "Task" or
#   starts with "Agent " or "Task " (the detail has no argument when the call has none; a subagent is a call the owner is not asked about), or an empty
#   sidecar of the turn's calls (the detail is then the prompt).
#   A subagent has a call in flight when its sub/ file is younger than SUB_TTL and
#   its detail is not a finished call.
perm_remember() {
  pa=" "
  for pf in "$dir/sub/$key".*; do
    [ -e "$pf" ] || continue
    pl=; IFS= read -r pl <"$pf" 2>/dev/null
    pts=${pl%%[!0-9]*}
    pdet=${pl#"$pts"}; pdet=${pdet#?}
    # a file nobody has touched for SUB_TTL seconds is a subagent that is gone
    [ -n "$pts" ] && [ $((now - pts)) -gt "${TA_SUB_TTL:-1800}" ] && continue
    [ -n "$pdet" ] || continue
    is_fin "$pdet" && continue
    pa="$pa${pf#"$dir/sub/$key."} "
  done
  [ "$pa" != " " ] || return 0
  if [ -e "$dir/perm/$key" ]; then
    # A SECOND NOTIFICATION while one is remembered: keep what to go back to and
    # add the subagents that have a call in flight now.
    pstate=; pdetail=; plist=
    { IFS= read -r pstate; IFS= read -r pdetail; IFS= read -r plist; } <"$dir/perm/$key" 2>/dev/null
    [ -n "$pstate" ] || { rm -f "$dir/perm/$key"; return 0; }
    [ -n "$plist" ] || plist=" "
    for pid in $pa; do
      case "$plist" in *" $pid "*) ;; *) plist="$plist$pid " ;; esac
    done
    perm_put "$pstate" "$pdetail" "$plist"
    return 0
  fi
  pstate=; pdetail=
  IFS="$us" read -r pstate pdetail <<PERM
$(LC_ALL=C awk -F'\t' -v OFS="$us" -v s="${sid:-}" 'NR==1 && $3==s { print $2, $6; exit }' "$dir/$key.tsv" 2>/dev/null)
PERM
  case "$pstate" in
    done) ;;
    working)
      if ! is_fin "$pdetail"; then
        case "$pdetail" in
          Agent|'Agent '*|Task|'Task '*) ;;
          *) [ -s "$tools" ] && return 0 ;;
        esac
      fi ;;
    *) return 0 ;;
  esac
  perm_put "$pstate" "$pdetail" "$pa"
  return 0
}
if [ "$event" = Notification ] && [ "$state" = blocked ]; then
  perm_remember
elif [ -e "$dir/perm/$key" ]; then
  rm -f "$dir/perm/$key"
fi

# WHICH ACCOUNT THIS SESSION IS ON, as the 7th field. A hook runs inside
# Claude's own process, so it is the only thing that can see the CLAUDE_CONFIG_DIR
# the session was actually started with — and that is a whole login, not a
# setting: resuming the conversation anywhere else finds nothing. An empty value
# means the default account; a record with only 6 fields was written before this
# existed and means nothing at all, which is why the reader tests NF rather than
# treating the two the same.
#
# Nothing here can overwrite a <pane>.tsv that names another session: outside
# SessionStart the key is only ever a pane after the guard above proved the
# record in it is ours, and at SessionStart the conversation really is starting
# in that pane.
# THE SESSION THIS PANE RAN BEFORE, for /clear of a chat that has a place in a project but was not started with it in its environment (an adopted one): the record below overwrites it, so it is read first. Only a clear of a pane chat with no TA_ROLE asks.
prevsid=
if [ "$event" = SessionStart ] && [ "$esub" = clear ] && [ -z "${TA_ROLE:-}" ] && [ -z "$parkey" ] && [ "$headless" = 0 ] && [ -r "$dir/$key.tsv" ]; then
  IFS="$(printf '\t')" read -r _ _ prevsid _ <"$dir/$key.tsv"
fi
tmpf="$dir/.$key.$$"
if [ -n "$parkey" ]; then
  # A CHILD: the headless layout plus the two fields that say whose it is.
  #  11  the parent's record key — "83" for a pane, "s-<sid>" for a parent that
  #      is itself pane-less. It is what the dashboard nests the row under.
  #  12  the parent's session id, which is the same answer in the form the
  #      history file and the closed-session picker can join on.
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$now" "$state" "$sid" "$cwd" "$transcript" "${detail:-}" \
    "${CLAUDE_CONFIG_DIR:-}" "$cpid" "$clog" "$clbl" "$parkey" "${parsid:-}" \
    >"$tmpf" 2>/dev/null && { mv -f "$tmpf" "$dir/$key.tsv" 2>/dev/null || rm -f "$tmpf"; }
elif [ "$headless" = 1 ]; then
  # THREE MORE FIELDS, AND ONLY WHERE THERE IS NO PANE — a paned record is
  # written byte for byte as it always was, which is what every reader of it
  # still expects:
  #   8  the pid of this session's claude. There is no pane to ask tmux about,
  #      so this is the whole of what "is it still running" means for such a row.
  #   9  $TA_LOG — where whatever started this session sends its output. With no
  #      pane there is nothing to capture-pane, so this is what the preview
  #      tails instead.
  #  10  $TA_LABEL — the name to show. A headless session has no terminal title
  #      either, and "ticket-agent" beats the basename of a cwd.
  # The daemons that start these sessions already export the last two.
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$now" "$state" "$sid" "$cwd" "$transcript" "${detail:-}" \
    "${CLAUDE_CONFIG_DIR:-}" "$cpid" "$clog" "$clbl" \
    >"$tmpf" 2>/dev/null && { mv -f "$tmpf" "$dir/$key.tsv" 2>/dev/null || rm -f "$tmpf"; }
elif printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
     "$now" "$state" "$sid" "$cwd" "$transcript" "${detail:-}" \
     "${CLAUDE_CONFIG_DIR:-}" >"$tmpf" 2>/dev/null; then
  mv -f "$tmpf" "$dir/$key.tsv" 2>/dev/null || rm -f "$tmpf"
  # A CHAT THAT tagents STARTED WITH A PLACE IN A PROJECT says so in its environment (TA_ROLE, TA_PROJECT, TA_ADDR, TA_PARENT, TA_TITLE), and the first event of each session id files it as $dir/tree/<sid>: role, project, address, parent's address, title, one line. The process outlives /clear, which changes the session id, so the next id gets its own file and nothing is moved; the file stays when the chat is closed, which is what a resume reads. Only here, on the pane branch: a child or a headless `claude -p` inherits these variables from the chat that ran it and is not that chat. The pane record above keeps its seven fields.
  if [ -n "${TA_ROLE:-}" ] && [ -n "$sid" ] && [ ! -e "$dir/tree/$sid" ]; then
    case $sid in */*) ;; *)
      mkdir -p "$dir/tree" 2>/dev/null &&
        printf '%s\t%s\t%s\t%s\t%s\n' "$TA_ROLE" "${TA_PROJECT:-}" "${TA_ADDR:-}" "${TA_PARENT:-}" "${TA_TITLE:-}" >"$dir/tree/.$sid.$$" 2>/dev/null &&
        { mv -f "$dir/tree/.$sid.$$" "$dir/tree/$sid" 2>/dev/null || rm -f "$dir/tree/.$sid.$$"; } ;;
    esac
  fi
  # The same place for the id /clear gave a chat of this pane that has one but no TA_ROLE (an adopted main chat): the record of the id it replaced is copied, whole. A startup or a resume in the pane is another chat and inherits nothing.
  if [ -n "$prevsid" ] && [ -n "$sid" ] && [ "$prevsid" != "$sid" ] && [ ! -e "$dir/tree/$sid" ] && [ -r "$dir/tree/$prevsid" ]; then
    case $sid$prevsid in */*) ;; *)
      cp "$dir/tree/$prevsid" "$dir/tree/.$sid.$$" 2>/dev/null &&
        { mv -f "$dir/tree/.$sid.$$" "$dir/tree/$sid" 2>/dev/null || rm -f "$dir/tree/.$sid.$$"; } ;;
    esac
  fi
fi

# Nothing to mirror the state onto without a pane; the dashboard reads the file,
# and is told there is something to read by the signal alone. With a pane the two
# are one tmux call, the signal first (see the top of this file).
# A child has none on purpose: the pane it inherited belongs to its parent, and
# writing this session's state there is what made the parent's row lie.
ring_agent "$state"
exit 0
