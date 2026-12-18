# Scripts

This file is generated from the code by `pnpm plugin:gen`. Do not edit it by hand: change the code and regenerate.

## tagents

Output of `tagents --help`:

```text
tagents — live dashboard of every Claude Code session running under tmux.

State comes from ~/.claude/hooks/tmux-agent-state.sh, which every Claude
session writes to on each hook event; this script joins that with the live
pane list and renders it through fzf. The model column comes from
~/.claude/hooks/claude-statusline.sh, registered as Claude Code's statusLine,
which is the only channel that knows which model a session is SET to.

STATES, in the order they sort. ⚠ BLOCKED means Claude asked a question and
cannot go on until it is answered. ✓ IDLE means the turn simply ended — your
move, but nothing is stuck; Claude Code also pings a notification after a
minute of silence saying exactly that, and it is folded in here rather than
given a louder state of its own. Then ● working, ○ new (opened, never used)
and ✗ closed. Only "blocked" reaches the tmux window tab, so the ⚠ there
stays worth reacting to.

  tagents                 interactive dashboard (default)
  tagents --timeline      who worked when over the last day, as bars
  tagents --list          one row per agent, for fzf reloads
  tagents --flat          same, but ungrouped regardless of the saved mode
  tagents --label K NAME  name an agent from outside; K is its session id (or
                          pane id), an empty NAME clears it back to the title
  tagents --tags K        print the tags of a session (K as for --label), on one line
  tagents --tags-add K TAGS
                          add TAGS (every word after K, split on spaces and commas) to the tags
                          of a session, up to 10, and print the result; the
                          dashboard's search finds a session by its tags
  tagents --tags-set K TAGS
                          replace the tags of a session with every word after K;
                          none, or an empty TAGS, clears them
  tagents --counts        compact summary, for the tmux status bar
  tagents --preview PANE  live view of a pane, for the fzf preview window
  tagents --preview-popup PANE [STATE]
                          the same view as a modal popup, which is what ctrl-v
                          opens. This entry point is the detour the ? window
                          takes to reach it: it is itself a popup, and a popup
                          cannot open a second one, so it asks tmux to run
                          this detached instead
  tagents --sync-names    name every window after the agent living in it, once
                          (see WINDOW NAMES). The refresher and the status bar
                          both run this; it is here to be run by hand
  tagents --keys          every shortcut the dashboard binds, one
                          key<TAB>verb<TAB>what it does line each. This table
                          is what the ? window is built from, so it is also
                          the one place a new key has to be named. Every key
                          in it can be moved with a `[keys]` table in the
                          config (see config.example.toml), and this is what
                          prints where yours ended up — including a `# ` note
                          for any that could not be honoured
  tagents --closed-rows   every closed session, one TAB-separated line each:
                          sid, last activity, first seen, account, badge,
                          name, directory, and which files it was found in.
                          This is what ctrl-y's picker is built from
  tagents --resurrect-save
                          write down which chat lives in which pane — session
                          id, account, model, window — so a reboot can bring
                          it back. tmux-resurrect's save hook, every launch
                          and kill, and the status bar every resurrect.every
                          seconds (300; 0 is never) run this; it is here to
                          be run by hand before a planned reboot. A tmux
                          server younger than 5 minutes is not captured while
                          tmux-resurrect's restore hook runs tagents and has
                          not restored it yet (a by-hand run says so)
  tagents --resurrect-rows [file|latest]
                          the raw rows of a snapshot, one TAB-separated line
                          per chat: the one --resurrect would use (the newest
                          written before this tmux server started), the
                          newest of all, or that file
  tagents --resurrect [--dry-run] [--auto] [--from file|latest]
                          resume every recorded chat that is not running, in
                          its own pane on the login it ran on, with its model,
                          and the notes editor it had on screen unless
                          resurrect.notes is off. --dry-run only says what it
                          would do; --auto is what tmux-resurrect's restore
                          hook runs: once per tmux server and only in its
                          first 5 minutes, silent when resurrect.auto is
                          false, and its report goes to resurrect.log in the
                          state directory
  tagents --hidden-cols   which columns are hidden right now (see ctrl-w)
  tagents --col-rows      the picker's rows as the picker itself reads them,
                          key<TAB>the checkmark line — what ctrl-w shows you
  tagents --toggle-col KEY [PORT]
                          flip one column, which is exactly what enter in that
                          picker runs; PORT is the list's fzf listen port, so
                          the rows behind the picker redraw (empty: no reload)
  tagents --header [COLS] the key header the dashboard would draw at that
                          width. One line, which is the whole point of it
  tagents --ensure-dash   take the client to the cockpit, the session tagents with
                          the list on the left and the viewport on the right: made
                          when it is not up, a missing half started again, and the
                          viewport pointed at the window the client was in
  tagents --viewport      the right pane of the cockpit, started by the dashboard
                          itself: it keeps a second client of this tmux server attached
                          to the session being shown. Anywhere else it prints an error
                          and exits 1
  tagents --follow
                          move the cockpit's list cursor onto the window the
                          viewport shows; tmux's own hooks run this on every window
                          switch. It takes no argument; one given by a hook an
                          earlier version installed is ignored
  tagents --new [--detach] [--brief FILE] [--model ALIAS] [--effort LEVEL] [DIR] [PROFILE]
                          start an agent in DIR from outside the list — a tmux
                          binding, a shell, anything. DIR defaults to $PWD and
                          the account to whatever the rules below pick.
                          --detach leaves the screen alone: the window is not
                          shown or selected, and when the rules say "ask" it exits
                          2 naming the profiles instead of opening a dialog. It
                          then prints the new pane and where it is, TAB-separated,
                          as --window does; without --detach it prints nothing.
                          --brief FILE starts the chat with the first prompt "Read
                          your brief at <path of FILE> and carry it out." (the
                          file is read where it is, not copied), --model and
                          --effort start it on that model and effort level, as
                          spawn does. Each takes its value as --opt VALUE or
                          --opt=VALUE, and when the rules say "ask" a launch with
                          one of them exits 2 naming the profiles, as --detach does
  tagents --window [--detach] DIR COMMAND
                          open a plain window in DIR running COMMAND, from outside
                          the list, the way --new opens an agent. COMMAND is one
                          string for the shell and the window closes when it ends;
                          it lands in the tmux session that owns DIR and is shown
                          like any new window, unless --detach. Exactly two words
                          after the flag, exit 2 otherwise. Prints the new pane and
                          where it is, TAB-separated
  tagents project new [--detach] DIR [NAME] [PROFILE]
                          make DIR a project: a tmux session named NAME (the
                          directory's own name by default) whose first window is
                          the project's main chat, started in DIR and named NAME,
                          on the account the rules pick or PROFILE. NAME is
                          letters, digits, - and _, at most 40, not starting with
                          a dash; one that is a
                          project or a tmux session already is refused, and when
                          the dashboard's own session has it the project's is
                          NAME-p. Exits 0 done, 1 refused, 2 when the rules say
                          "ask" and nobody can be asked. Prints NAME, the pane
                          and where it is, TAB-separated
  tagents project adopt [--detach] SESSION [PANE]
                          make a running tmux session a project of its own name,
                          its home the directory of the chat at PANE, else the
                          session's saved directory or else its path. With PANE,
                          the Claude chat running there becomes
                          the main chat, without a restart and without typing
                          into it; without, a new main chat starts in a new
                          window of the session on the account the rules pick.
                          Refused (exit 1) when SESSION is not running, is the
                          dashboard's own session, is a project or has the name
                          of one, when its name is not letters, digits, - and _
                          (at most 40, no leading dash), and when PANE is not a
                          pane of SESSION, holds no chat tagents knows, or holds
                          one with a place in a project already. Exit 2 when the
                          rules say "ask" and nobody can be asked. Prints NAME,
                          the pane and where it is, TAB-separated. In the list,
                          the right-click menu of a plain session's header
                          offers it as "make project"
  tagents project forget NAME
                          drop the record of a project whose session is gone;
                          the session, its transcripts and its saved directory
                          stay. Refused while the session is up
  tagents project list    the projects, one line each; a line of projects.tsv
                          with other than four fields is named on stderr
  tagents spawn --role lead|worker --title TEXT --brief FILE [--dir DIR] [--model ALIAS] [--effort LEVEL]
                          from the shell of a project's main chat or lead: start
                          a chat of its own in a new window of the project's
                          session, told to read FILE. A main chat may start a
                          lead or a worker, a lead a worker, nobody else. A
                          worker's model is projects.worker_model (sonnet) unless
                          --model says. The chat starts at the reasoning
                          effort --effort gives (low, medium, high, xhigh,
                          max), else at the account's own. Prints the address,
                          the pane and where it is, TAB-separated. After a
                          spawn the parent
                          subscribes to the child's idle notice and ends its
                          turn; the child answers with one message. An option
                          is also taken as --role=lead. Exits 0 done, 1
                          refused (a pane that is no chat of a project among
                          them), 3 outside tmux
  tagents close ADDRESS [--force]
                          end the chat of that address and every chat under it,
                          deepest first. Only a chat above it in the tree may
                          (its parent, or that chat's parent); a chat that is
                          working is left alone unless --force. Exits 0 done, 1
                          refused (a pane that is no chat of a project among
                          them), 3 outside tmux
  tagents tree            from the shell of a chat of a project: a header and
                          one line for each chat below it (the caller left
                          out, a parent before its children, siblings by
                          address), eight fields separated by one tab:
                          address, role, parent, state (the record's word, or
                          closed for a chat no pane runs), seconds since the
                          chat's last event (- when closed), session id, title,
                          doing. A worker gets the header alone. Exits 0, 1 for
                          a pane that is no chat of a project, 3 outside tmux
  tagents --profile-for DIR [SESSION]
                          which account those rules pick, without launching
                          anything. Prints a profile name or "ask"; exits 1
                          when no profiles are configured
  tagents --version       one line: the workspace version of the checkout the
                          script lives in and its short commit, as in
                          "tagents 0.6.2 (ddc1ae1)". A part that cannot be read is
                          left out ("unknown" for the version); exits 0 and needs
                          no config, tmux or modules. -V is the same
  tagents --config        the config as tagents actually reads it, one
                          path<TAB>value line per leaf. This is the answer to
                          "why is my rule not firing"; --check is the answer
                          to "why did it start logged out"
  tagents --check         what is wrong with the config, one line each: the
                          file, the key, what is wrong and what to do. A
                          profile whose config_dir is not on this machine, a
                          rule naming no profile or one that does not exist,
                          a default or usage.watch that is not a profile, a
                          usage number that is not one, a notes.send outside
                          its three words, a resurrect.* value it cannot read,
                          a key fzf does not know, and the lines the parser
                          refused. Prints nothing and exits
                          0 when nothing is wrong, exits 1 otherwise. The
                          dashboard header and the status bar count the same
                          problems (see CONFIG)
  tagents --agent-cmd PROFILE new|resume [SID]
                          the exact command string a launch on that profile
                          would run, quoting and all
  tagents update [--check]
                          move the managed copy (install.sh puts it in
                          ~/.local/share/tagents) to the newest origin/main,
                          rebuild it and rewrite the command and hook wrappers,
                          then run `tagents setup` when the new version changes
                          the registration it makes, and `tagents setup
                          --plugins` every time. --check only says whether
                          main has moved. Takes the other install.sh options
                          too; see install.sh --help
  tagents setup [--check] [--statusline] [--config-dir DIR]... [--hooks-dir DIR]... [--quiet]
                          register the hooks and the status line in Claude
                          Code's settings.json, for ~/.claude, $CLAUDE_CONFIG_DIR
                          and the config_dir of each profile. It only adds: a
                          hook, a status line or any other setting already in
                          the file stays, and the old file is kept beside it as
                          settings.json.tagents-<time>.bak. A file it cannot
                          parse is left alone and reported. --check only says
                          what would be added and exits 1 while anything is
                          missing. --statusline replaces a status line of your
                          own with tagents' one. --config-dir names the
                          directories to use instead of those; --hooks-dir adds
                          a place the hook scripts may be (install.sh passes
                          its own); --quiet prints only refusals and errors
  tagents setup --plugins [--check] [--config-dir DIR]... [--quiet]
                          bring the Claude Code plugins that are installed
                          (tagents and okb, of this checkout's marketplace) to
                          the versions this checkout holds, in every config
                          directory above, and in every scope they are
                          installed in. It touches no settings.json and
                          installs no plugin that is missing. --check only says
                          which plugin is behind and exits 1 while one is
                          behind. A plugin newer than this checkout's, or
                          installed by an administrator (scope managed), is
                          left alone; --quiet prints only errors
  tagents <verb> …        anything that is not one of the flags above — see
                          THE ECOSYSTEM

THE ECOSYSTEM. This script is the tmux half of it. The other half is
@tagents/core (packages/core) — headless sessions, the plugin host — behind
the `tagents-core` CLI, and the plugins a config names (the Telegram
orchestrator, @tagents/plugin-telegram, is the first). A VERB THIS SCRIPT DOES
NOT KNOW IS THAT HALF'S: it is handed to tagents-core with the same argv and
its exit code comes back untouched, so `tagents plugin add ./my-plugin`,
`tagents session list` and `tagents doctor` all work from here and there is
one name to type for the whole thing. tagents-core is looked for on $PATH and
then beside this script, at packages/core/dist/cli/main.js, which is where a
repo checkout has it after a build; with neither, an unknown verb says which
of the two is missing and exits 2. Everything the dashboard answers itself is
a --flag (and `update` and `setup`) and is matched first, so nothing can be
shadowed by forwarding.

Agents are grouped into a tree by tmux session: a header names the session and its rows are that session's windows, whichever directory their panes are in. Every tmux session is a group, whether or not a chat has ever run in it. A window with no chat in it is a dimmed row, the cockpit's own session is never a group, and a closed session with no window sits under `no window`. Groups sort by name; urgency only decides whether a group is open or closed. A header shows the session's path when the list is wide enough, in the normal colour when it is the default directory saved for the session with ctrl-d and dim when it is the one tmux reports. ctrl-t (or TA_FLAT=1) switches to one flat list in tmux window order, sessions by name, or with ctrl-o ordered by when you last typed into each chat.

A PROJECT is a tmux session with a name, a home directory and a main chat (tagents project new, or + in the list). Its group is headed by the project's name, and the main chat is the first row, marked ◆, in either order; enter on the header opens it. The main chat is started with TA_ROLE=main, TA_PROJECT and TA_ADDR in its environment, which the hook files under tree/<session id> so that /clear, a resume and a resurrect bring it back as the main chat. A project whose session is gone keeps one dim header: enter starts the main chat again (resumed when its transcript is still there), the kill key forgets the project. A plain tmux session is a group exactly as before.

Claude sessions have no names of their own, so each row shows that session's terminal title (what /rename sets) until you name it with ctrl-r. Names are keyed by session id, so they survive resuming and the pane being moved.

WINDOW NAMES. The dashboard is one way to find an agent; prefix+w, the status
bar and `tmux ls` are the other, and they are the ones that work when the
dashboard is not on screen. So the tmux window an agent lives in is named
after that agent — the name the list shows, which is its label when it has one
and its terminal title otherwise, never the directory (tmux automatic-rename
already names a window after what is running in it, and that name is right).
It follows a /rename or a ctrl-r within about ten seconds while the dashboard
is up, and within thirty when it is not: the status bar runs the same pass,
throttled, so this works with no dashboard at all. A window several agents
share is named after the one with the newest activity — the agent you are
actually working with names the window.

A NAME YOU TYPED IS NEVER OVERWRITTEN. A window is only ever renamed when its
current name is tmux own automatic one, or the name tagents itself gave it
last time (recorded in the window option @tagents_name). Rename a window by
hand — in tmux, not in here — and nothing above touches it again, until the
day its name coincides with one of those two. The dashboard's own window is never named.

Each row carries three columns joined on the session id via `tusage`: the live
context size (yellow past 200k, red past 600k — that is where every request
starts re-reading a book from cache), what the session has cost in dollars,
and the model it is set to now. A ⑂ figure appears when subagents or workflows are
what is actually spending it, and the project header totals the last five
hours. The preview breaks a session down per subagent AND per model. On a wide
enough list one more column follows: which Claude ACCOUNT the session is on,
named after the profile in the config that claims its CLAUDE_CONFIG_DIR (see
CONFIG below). It is blank for a session whose record predates that column
rather than guessed at.

THE BADGE is that same answer in the width a narrow list can always afford: one
dim character — two at the outside — immediately before the name, on every row
at every width. It is the first character of the profile name, so personal and
work read as p and w with nothing configured at all; claude.profiles.X.badge
sets it by hand where two accounts start with the same letter. A longer one is
clipped to two: the column is as wide as the widest badge configured, at every
breakpoint, so a badge that ignored the promise took the detail column off
every list. "·" is the default account when no single profile claims it, "?" a
config dir no profile knows about, and a space a record written before the
account was recorded — the column says nothing rather than guessing. No
profiles configured means no column at all, and rows byte for byte as they
were before it existed.

ANY OF THESE COLUMNS CAN GO. ctrl-w opens a small window with a checkmark per
column — badge, ctx, cost, sub, model, acct, loc, detail — where enter toggles the one
under the cursor and the list reloads behind it, picker still open. Hiding
`cost` takes every figure in dollars with it: the column and the
project header's /5h total. `sub`, the ⑂ share of the money spent by
subagents, starts hidden. What is hidden is one key per line in
$STATE_DIR/cols (a `+sub` line shows a column that starts hidden), so it
survives a restart, and TA_HIDE_COLS=cost,model
overrides that file for a single run. Nothing is ever reordered: the freed
width goes to the detail column, exactly as it does when the pane is narrow.

WHERE THE DOLLAR FIGURE COMES FROM. Claude Code keeps its own cost ledger and
publishes it to the status line, so for any session that is open the number
shown IS that ledger — exact, and inclusive of the requests that never reach
the transcript at all (retries, title and summary generation). settings.json
gives the status line refreshInterval: 30 for this, otherwise an idle session
never re-renders one and sits on a stale estimate exactly when you are looking
at it. A "~" prefix means the figure IS the estimate: a closed session, and
always the 5h burn and the ⑂ subagent share, which the ledger does not break
down. Do not compare a ~ figure to the status line and expect a match.

THE FALLBACK IS PRICED PER REQUEST, at the model that actually served it
— never at the model the session happens to be on now. That distinction is not
academic: a session that starts on Fable and finishes on Opus, or fans work out
to subagents on a cheaper tier, is mispriced by ~2x if you multiply its token
total by one rate. The model column is display only, and deliberately answers
a different question from the money: it is what the NEXT request will be
billed at, read from the status line, because the transcript can only say what
answered last and that lags a /model switch until you type again.
A trailing `?` means part of the session ran on a model with no published
rate, so the figure is a floor rather than the whole bill.

--timeline draws one bar per session over the last day (TA_TIMELINE_HOURS),
green while the session is still running. It reads the append-only history the
hook keeps — session starts, turn ends and session ends only, so it stays a
few lines per session rather than one per tool call.

"Running" means a Claude process really is alive in that pane, checked against
the process tree — not merely that a state file exists. Panes whose Claude has
exited are listed as closed, dimmed and sorted below everything live, and
enter restarts them with `claude --resume <id>` (see RESUME_CMD).

HEADLESS SESSIONS. A `claude -p` started by a daemon, a launchd job or a
`nohup` has no tmux pane anywhere in its ancestry, and used to be invisible
here — the state hook gave up at its pane check, so the busiest agents on the
machine were the ones you could not see. They are now recorded under their
session id (`s-<id>.tsv`) and listed in the group of the directory they were
launched in, exactly like everybody else, with "headless" where the location
column would name a pane. Liveness is the pid of their claude process, which
the hook writes into the record, so the row shows the real state by its colour
alone — green working, cyan idle, bold yellow blocked — while that process lives and sinks to a
dimmed grey when it does not; a closed one is never offered for resume, having no pane to
come back into. Nothing that acts on a pane can act on such a row, so enter,
ctrl-s, ctrl-e and ctrl-r refuse with one line. ctrl-v is the
exception and the point: it follows $TA_LOG, the log the thing that started
the session sent it to, which is that agent's only window on itself. Export
TA_LABEL (the name to show) and TA_LOG before starting one; `tagents --label
<session id> NAME` names one from outside afterwards.

CHILD SESSIONS. An agent that runs `claude -p` from its own Bash tool starts a
separate conversation with a session id of its own — and one that inherits
$TMUX_PANE, so it used to overwrite the record of the agent that spawned it on
every event and delete it on SessionEnd. Such a session is now listed UNDER
that agent, one level deeper in the tree, in its group rather than in the one
its scratch directory would put it in, with "child" where the location column
names a pane; the ⑂ count on the parent row includes it, and the group badges
count it like any other row. It is named by $TA_LABEL where it has one of its
own — a value it merely inherited names an ancestor rather than itself, so the
hook drops it, and drops an inherited $TA_LOG with it, however many
generations up the family the two came from — and otherwise by the title the
session gave itself, read out of its transcript. Nothing that needs a pane
works on it, exactly as for a headless row, and it usually has no $TA_LOG of
its own: ctrl-v and the list's preview show the last turns of the transcript
instead. It is never offered in the closed-session picker (ctrl-y)
— nobody can resume a conversation somebody else was having — and the
timeline marks it with a ↳. A child of an agent that is no longer on the list
falls back to a row of its own, at the top level.

CONFIG — WHICH ACCOUNT AN AGENT IS STARTED ON.
~/.config/tagents/config.toml (or $TA_CONFIG). With
no such file nothing below happens and every agent is started exactly as it
always was: a plain `claude --dangerously-skip-permissions` with the
environment inherited.

An account is a Claude Code config dir, and it is a whole login rather than a
preference: Claude derives its keychain item from the literal path, so
~/.claude-personal and ~/.claude are two independent logins that never evict
each other, and CLAUDE_CONFIG_DIR *unset* is a third thing again — not the
same as empty. That is why the config names accounts as `profiles` (a profile
with no config_dir IS the default account) and why every launch goes out as
`env -u CLAUDE_CONFIG_DIR [CLAUDE_CONFIG_DIR=…] claude …`.

The reason this exists at all: tmux runs a new-window command through /bin/sh
as a child of the tmux SERVER, so your .zshrc never runs and never gets to
choose the account from $PWD. The server has no CLAUDE_CONFIG_DIR of its own,
so before this every agent tagents started ran on the default account whatever
directory it was in. The `env` prefix is carried in the command string rather
than passed with `tmux -e` so the very same string also works when it is typed
into a shell (the resume-in-its-own-pane path), and so it bypasses any
`claude()` shell function that would re-resolve the account itself.

  [claude]
  args = "--dangerously-skip-permissions"   # a string, or a list of arguments
  default = "ask"                           # when nothing matches; `ask` opens the dialog

  [claude.profiles.personal]
  config_dir = "~/.claude-personal"

  [claude.profiles.work]    # no config_dir: CLAUDE_CONFIG_DIR is unset for this one

  [[claude.rules]]          # first match wins
  dir = "~/git/personal"    # the directory and everything under it
  profile = "personal"

  [[claude.rules]]
  session = "work"          # tmux session name CONTAINS this
  profile = "work"

A profile may also carry `command` (the binary or wrapper to run), its own
`args`, an `[claude.profiles.<name>.env]` table of extra variables, and
`badge` — the one or two characters the row column above shows for it, which
defaults to the first character of the profile name. See config.example.toml.

`profile = "ask"` — and the default `ask` — open a small fzf over the profiles
instead of guessing. ctrl-p opens it unconditionally, so an account can always
be chosen by hand whatever the rules say. RESUMING NEVER CONSULTS THE RULES:
the account a closed session comes back on is the one it actually ran on,
recorded by the state hook, because a conversation resumed on another login
simply is not there. `tagents --config` shows what tagents thinks the file
says, and `--agent-cmd` the command it would build from it.

A WRONG CONFIG SAYS SO. `tagents --check` lists what is wrong with it — the
file, the key, what is wrong and what to do — and exits 1 while anything is.
The first thing it looks for is a profile whose config_dir is not on this
machine: that is the config a shared dotfiles repo produces on every machine
but the one it was written on, and the agent it starts has nothing to log in
as, from a picker that looked fine. The dashboard header carries the count
(`config: 2 problems (tagents --check)`) for as long as it is wrong, the
status bar shows `cfg!2`, and a good config shows nothing anywhere. Unknown
keys are not problems: the file is shared across versions as well.

The dashboard is the cockpit: a tmux session of its own, `tagents`, with the list on the left and the viewport on the right. A row is a tmux window, a group is a tmux session, and no pane ever changes window.

THE VIEWPORT. The right pane runs `tagents --viewport`, a second client of the same tmux server, and shows whichever session and window you pick: enter on a row shows that row's window there, enter on a group header that session's last-used window. Anything a window holds (a shell, a dev server, a notes editor) is yours: tagents never moves, resizes or kills it. ctrl-g leaves the dashboard instead: the terminal itself goes to the agent's window and pane.

THE CURSOR FOLLOWS THE VIEWPORT. tmux's own switches made in the viewport (prefix n, prefix s, a click on its status bar) fire session-window-changed and client-session-changed, and tagents hooks both with `tagents --follow`, which moves the list's cursor onto the row of the window now shown. The follow hooks are installed with the event hooks and put back by the refresher's slow pass.

ONE DASHBOARD. `tagents` typed in any other pane takes that terminal to the cockpit, making it when it is not up, and gives the shell its prompt back. The popup is the one list outside it: it has no pane of its own, and enter in it brings the cockpit up when it is not and shows the chat in the viewport. A session named `tagents` that is not the cockpit is a taken name, and the dashboard says so instead of starting.

JOINED CHATS, AND WINDOWS WITH NO CHAT. ctrl-s joins another chat's pane into the window on screen, to the right of its chat; the pane remembers its home session in @tagents_joined, and ctrl-u breaks it out into a window of its own. A window with no chat in it is a dimmed row, and enter on it selects the window.

CLOSING A PANE CLOSES NOTHING ELSE. There are no seats and no placeholders any more, so closing a chat's pane or window is plain tmux and prefix+x and prefix+& need no binding of tagents' own.

THE SEATS OF THE PREVIOUS VERSION. It swapped chats into seats of an agents:1 window and left a placeholder pane in each chat's home window. On the first start after the upgrade tagents sends every docked chat home, closes the placeholders, removes the old options and focus hooks and asks tnotes to bring parked editors back (migrate_seats in lib/tagents/migrate.sh); a start with nothing left to clean changes nothing, and the state it leaves is one the previous version handles. An update lands under a running list, so until that start the old focus hooks still fire: --poke and --unpark, which they call, and --undock-pane and --undock-window, which the old kill bindings call, exit 0 and do nothing. A `bind-key x … --undock-pane` line in a tmux.conf then falls through to a plain kill-pane, and a `bind-key &` line with --undock-window to a plain kill-window: both can be deleted.

Keys inside the dashboard:
  right-click        a menu of what can be done to the row, drawn at the row by tmux, each item labelled with its key (the verbs that fit the kind of row: a closed chat offers resume and forget, a dimmed window open, goto and close). In the prefix+a popup, which cannot show a menu, it opens the ? window. `tagents --act VERB PANE STATE SESSION DIR` runs any verb of the list by hand, `lead` included
  enter / dbl-click  select the agent's row: the viewport shows the chat's window with the chat's pane active. On a closed session: resume it, then select it. On a dimmed window row: select the window. On a group header: show that session's last-used window
  ctrl-s             join the agent's pane into the window on screen, beside its chat: two chats side by side, both live, either closable without touching the other. A closed row is resumed first. It only works at all because the dashboard turns off terminal flow control, where ctrl-s would otherwise be XOFF and freeze the pane's output
  ctrl-g             go to the agent where it lives: the terminal leaves the dashboard for the agent's session, window and pane. On a group header: that session's last-used window. It never resumes; on a closed row it only says so
  ctrl-e             type a line straight into that agent without leaving
  ctrl-n             start a NEW agent next to the row under the cursor, with `claude --dangerously-skip-permissions` (TA_NEW_CMD). Works on a group header and on an agent row alike. The window is opened, detached, in the tmux session of the group the cursor is in and then selected like any row: the viewport shows it. On the `no window` group, and from a shell with `tagents --new`, it opens in the session that owns the project. See new_agent()
  ctrl-p             the same, but always asking which account to start it on, whatever the rules would have picked. ctrl-p is fzf's own "up", but ctrl-n (down) was already spent on "new", so the pair is at least consistent; the arrows and ctrl-j/ctrl-k still move the cursor
  ctrl-a             open a plain SHELL in a new window of the session of the group the cursor is in, on an agent row, a dimmed row and a group header alike (a session that holds no chat included). It starts in the row's directory, else the session's own, else home; nothing is asked. The window is created detached and then selected like any row. ctrl-a is the prefix of some tmux configurations, which would swallow it: `keys: {shell: ...}` moves it
  ctrl-r             name this agent; an empty name goes back to its title (F2 does the same, for keyboards that have an F-row; set TA_RENAME_KEY to move it somewhere else — or keys.rename in the config, like any other key here)
  ctrl-d             set the directory new agents of this session start in, and save it. The dialog takes a path (~ and relative names work), `.` for the directory of the row under the cursor, `-` to forget it, an empty line to cancel. With one saved, ctrl-n and ctrl-p on any row of that session start the agent exactly there, with no lift to the repository root; with none saved, or when it is gone from disk, they work as above. `tagents --new`, `--window`, ctrl-a and the MCP tools do not read it, and neither does a resumed chat. It is kept by session name (state dir, session-dirs.tsv), so a renamed session loses it. A row whose pane is gone, and a headless row, belong to no session and only say so
  +                  make a new PROJECT: pick a directory from the chats the list knows or type one, give it a name, and its main chat starts in a session of its own
  ctrl-z             start a new LEAD under the main chat of the row's project: a title and a one-line brief in a popup, then the same as `tagents spawn --role lead --title <title> --brief <file>` from the main chat's shell, in the project's home. Refused, with a note, on a row in no project and when the main chat is not running (enter on the project's row starts it). Also `--act lead`
  ctrl-u             break a joined chat out into a window of its own, in its home session (in the session it is in when that session is gone). On a chat that is not joined it only says so
  ctrl-x             kill this agent: hang up its Claude and close its pane,
                     and its window with it when that was the pane's window.
                     Asks first, naming the agent. The session stays
                     resumable — the row turns into a closed one that enter
                     brings back — so on a row that is ALREADY closed there is
                     nothing to kill and this forgets the record instead,
                     taking the row off the list. On a dimmed window row it
                     closes the whole window with every pane in it, asking
                     first and listing what runs there
  ctrl-t             toggle tree / flat
  ctrl-o             rows by your last message, or back in window order
  ctrl-v             the preview in a window of its own: a popup 80% by 85%,
                     the size prefix+C-f, tsess and tneww all open at, with
                     the per-subagent cost breakdown and the tail of the
                     transcript in a pager so both can be scrolled. `q` closes
                     it. It is a snapshot — the live view of an agent is the
                     agent's own pane, one enter away.
                     In the prefix+a popup, and on a tmux with no popups at
                     all, it stays fzf's own preview beside the list instead:
                     a popup cannot open a second popup, and where the modal
                     cannot exist the old behaviour is the fallback. Those are
                     also the only two cases where the list asks fzf for a
                     --preview at all
  ctrl-l             refresh now
  ctrl-w             show or hide columns — see above. Like ? it is a key
                     taken off fzf: ctrl-w was delete-the-word-before-the-
                     cursor in the filter query, which is the second and last
                     thing spent here. The query is a project name long, so
                     backspace covers it
  ctrl-y             every session that is NOT running, however long ago it
                     was closed, under the name this dashboard knows it by —
                     the one you typed, else the one $TA_LABEL announced, else
                     its first prompt. Enter resumes the one you pick, on the
                     account it ran on and in the tmux session that owns its
                     project. The dead rows in the list itself are a different
                     thing and still expire after DEAD_TTL
  ?                  every key of this list, in a window of its own, and enter
                     RUNS the one you pick, on the row the cursor was on. That
                     is what makes it worth having over a printed list, and it
                     is why the header above the list is one line now instead
                     of four rows of a list that has forty. The direct keys
                     all still work; this is a second way in, not a
                     replacement. The cost is that ? is a printable character,
                     so binding it means it can no longer be typed into the
                     filter query — the one key that is spent, deliberately.
                     keys_table() is where a new key gets its row
  ctrl-q             quit (only way out of the dedicated session — Esc and
                     ctrl-c are absorbed there so the dashboard cannot be
                     closed by accident; in the popup Esc closes it normally)

bash 3.2 compatible on purpose — macOS ships nothing newer.
```

## tusage

Output of `tusage --help`:

```text
tusage — token accounting for Claude Code, read straight from the transcripts
in ~/.claude/projects. Answers "where did my limit go", per project, per
session, per subagent.

  tusage                      summary: last 5h window, today, last 7 days in
                              cost units and dollars, by account when there are
                              several, then the heaviest sessions by name
  tusage --by <dims>          the spend as a table, nested by up to three of
                              account, project, session, day, week, month,
                              hour, agent, model, workflow (comma-separated)
  tusage --by <dims> --breakdown
                              one more level under the deepest: the model
  tusage --since 5h|3d|month|YYYY-MM-DD
                              window for --by (default 7d; month = since the 1st)
  tusage --until <epoch>|YYYY-MM-DD
                              close the window at that instant too
  tusage --account <name>     only that account's sessions (repeatable)
  tusage --project <text>     only projects whose directory holds the text
                              (repeatable, any case)
  tusage --top N              rows under each parent (default 12; 0 is all)
  tusage --sort cost          a table by time lists its dearest rows first
  tusage --compact            label, total, dollars and share only
  tusage --tsv                the deepest rows, no header or colour, for a script
  tusage --color auto|always|never
                              colour on a terminal only, and never with NO_COLOR
  tusage --calibrate <account> <amount> [--at "YYYY-MM-DD HH:MM"|<epoch>]
                              price that account at a factor that makes the
                              month-to-date equal what its own meter showed
  tusage --meter [--refresh|--force]
                              what the account's own meter says it has spent
  tusage --sessions           machine-readable per-session totals (for tagents)
  tusage --session <name|id|prefix>
                              one session by main session and subagent; with
                              --by, that session split by the dimensions
  tusage --burn               one-line status-bar string
  tusage --update             refresh the index and exit
  tusage --rebuild            throw the index away and rescan everything
  tusage --json               emit the current window as JSON
  tusage --daily              day<TAB>account<TAB>usd<TAB>reqs<TAB>unpriced
  tusage --windows            @w<TAB>account<TAB>epoch<TAB>7d%<TAB>7d resets<TAB>5h%<TAB>5h resets<TAB>usd
                              one row per subscription account with a live 7-day
                              record; usd is the list-price spend from the window
                              start to the instant the record was written. With
                              --sessions the rows follow the sessions on the same
                              pass, and each session row gains three columns:
                              dollars inside its window, the subagent part, account.

ACCOUNTS. The summary, --by account, --account and --daily split the bill by
login. TU_ACCOUNTS is "name=dir;name=dir" (an empty dir means ~/.claude); unset,
a terminal takes the accounts of the tagents config, the ones the dashboard
names, and with no config naming any it is the default config dir plus every
~/.claude-* that keeps a history. TU_ACCOUNT_RULES is "dir=name;dir=name" and
places the sessions no history.jsonl lists — headless -p runs write none — by
the directory they were launched in. Anything still unplaced prints as "?".

NAMES. A session is shown by the name it has in tagents, the typed one else its
title, and by the start of its id when it has neither. --session takes an id,
the start of one, or a name (the whole one, else part of it, any case), and an
id wins over a name. A text that matches no session exits 1, one that matches
several lists them and exits 3, an empty one exits 2. A whole id (8-4-4-4-12
hex digits) the index lacks is no error: it prints the empty detail and exits 0.

THE DOLLARS ARE AN ESTIMATE, NOT A BILL: roughly 3% under Claude Code's own
ledger on a large session and more on small ones, because retries, titles and
away summaries never reach a transcript and so are never counted.

EXCEPT FOR THE MONTH, WHICH IS THE METER. The account's own spend is one
authenticated GET away — `/api/oauth/usage`, with the OAuth token Claude Code
keeps in the keychain for the default config dir — and that figure is the one
the bill is written from. --meter reads it into meter.tsv (one row per
account, at most one fetch per account per call, TU_METER_TTL seconds apart —
900 by default, 300 past 90% of the limit), re-calibrates the per-day factor
from it, and --update refreshes it in passing, which is how the dashboard gets
it for free. TU_NO_METER=1 turns the whole thing off. The token is read into a
variable, handed to curl as one header and dropped: it is never printed,
never logged, and never written anywhere.

WHY AN INDEX. 800 MB of transcripts across ~1300 files: a full scan costs a
second and a half, which is fine once and far too slow for a dashboard that
refreshes every two seconds. So the parsed byte offset of every file is
remembered and only the tail is re-read.

WHY DEDUPE. One API response is written to the transcript once per content
block, each copy carrying the SAME usage object and the same requestId.
Summing entries naively overcounts by ~2.2x. Everything here counts unique
requestIds. Duplicates are adjacent in the file, so carrying the last few ids
across an incremental read is enough to keep the seam honest.

WHY A LOCK. That dedupe is per-process, and the index is append-only, so two
updaters running at once both start from the same offset, both parse the same
new bytes and both append them — and nothing downstream can tell, because the
facts file records totals, not ids. The dashboard refreshes on a timer and
`tusage` with no arguments updates too, so the sessions being typed into are
exactly the ones that collide. Measured on a fixture: 13 requests indexed as
21. One updater at a time, `mkdir` as the atomic primitive (macOS has no
flock); losing the race is not an error, the winner reads the same bytes.

WHY "COST UNITS". Raw token counts are not comparable: a cached read is an
order of magnitude cheaper than a fresh write, and output is several times
more expensive than input. The `cost` column normalises everything to
input-token equivalents using the published cache multipliers:

    cost = input + 1.25*cache_write_5m + 2.0*cache_write_1h
                 + 0.1*cache_read + 5*output

It is a proxy for what a request actually costs you, not a billing figure.
Raw totals are always available with --raw.

For actual money, see PRICES below: every row is priced at the model that
produced it, so a session that switched models mid-conversation — or spread
work across subagents on a cheaper tier — still totals correctly. `--sessions`
reports both, and `--session <id>` breaks a session down per subagent and per
model.

That figure is an ESTIMATE, and knowably a few percent low: it can only price
requests that reached the transcript, and Claude Code also spends on calls
that never do — retries, conversation titles, away summaries. Measured against
Claude Code own ledger on a live session: 3% under on a large one, more on a
small one where that fixed overhead weighs more. tagents prefers the ledger
(via the status line) for the headline number and uses these figures for what
the ledger cannot answer: subagent share, the 5h window, closed sessions.

bash 3.2 compatible — macOS ships nothing newer.
```

## tnotes

Output of `tnotes --help`:

```text
tnotes — a neovim pane beside a Claude pane, in the chat's own window.

  tnotes toggle <pane>        open the notes editor beside a Claude pane,
                              or move the cursor between the two when it is there
  tnotes sync                 close the editors whose chat is gone, and bring back
                              the ones an older version parked
  tnotes send <chat> <dir>    commit the notes and hand prompt.md to <chat>
  tnotes close <editor>       ask the editor to write and quit, then make sure
  tnotes editor <chat> <dir>  the program the editor pane runs (not for you)

WHAT THIS IS FOR. A one-line `read` is the wrong place to write a prompt worth
writing. This gives every Claude pane a real editor next to it, on a file that
lives with the project (<repo>/.claude/notes/prompt.md) and is committed to a
little repo of its own, so nothing you drafted is ever lost to a closed pane.

WHAT :q ACTUALLY SENDS. A reference, not the text. tnotes types
`@<notes>/prompt.md ` into the chat and stops: the CLI reads the file when the
user presses Enter, so the draft can be reopened and rewritten right up to
that moment, and nothing is ever truncated behind their back. `notes.send` in
the tagents config picks another shape for anyone who wants the old one —
`paste` puts the text in the input, `submit` pastes it and presses Enter.

WHY A SEPARATE SCRIPT AND NOT A tagents SUBCOMMAND. The editor pane runs this
program for as long as nvim is open — hours. `tagents` is read lazily by bash
while it runs, so a long-lived tagents process is a process that breaks the
moment the file is edited. This one is short and stays short.

WHY NO TAGENTS MARKER EVER. tagents decides what belongs to it by the options it puts on a pane (the sidebar's, a joined chat's) and never by position. An editor pane carries only the two options of this script, @ta_notes_for and the chat's @ta_notes, so everything of tagents's that moves, joins or closes panes passes it by, which is exactly the contract we want: it leaves us alone and we leave it alone.

WHERE THE EDITOR LIVES. The editor is an ordinary split of the chat's window. tnotes never moves it: switching rows takes the whole window, editor included, off the screen and back. toggle moves the cursor between the chat and its editor; sync only cleans up, and brings back editors an older version parked in a session called ta-notes.
```
