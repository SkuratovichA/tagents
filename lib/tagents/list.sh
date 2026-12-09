# lib/tagents/list.sh — the rows — and the tally the status bar shows
#
# list() stays one unit: the responsive column fit, the UTF-8-safe width helpers macOS awk forces it to carry, the row format, the two-level tree a child session hangs in, the group headers and the dimmed window rows. grouped/toggle_group (the .flat marker list() reads), byw_on/toggle_order (the .order-recent marker it reads) and counts() (the same renderer with TA_MARKS=0, plus the burn rate and the usage line) sit with it because nothing else calls them and both are meaningless without it.
#
# Part of ./tagents; `tagents --help` is the model this implements.

grouped() {  # tree by session unless explicitly turned off
  [ "${TA_FLAT:-0}" = 1 ] && return 1
  [ -e "$STATE_DIR/.flat" ] && return 1
  return 0
}

# A marker file flips: present means on. What it says is drawn and the file is not a tmux event, so the list is rung.
toggle_marker() {  # <file>
  if [ -e "$1" ]; then rm -f "$1"; else : >"$1"; fi
  signal_ev
}

toggle_group() { toggle_marker "$STATE_DIR/.flat"; }

# Rows in the order of their tmux window numbers, which is the default: a row that jumps to the top whenever its session gets a prompt is a row you have to find again. The marker turns on the other order, by the last message.
byw_on() { [ ! -e "$STATE_DIR/.order-recent" ]; }

toggle_order() { toggle_marker "$STATE_DIR/.order-recent"; }

# THE ROWS OF THE DASHBOARD'S LAST LOAD, kept for a repaint (follow.sh, repaint_to_window): one line per row of the list, <window id of the row, or empty><US><1 when the row can carry the mark, else 0><US><the row without the mark><US><the row with it>, each row as fzf holds it (tabs inside). Written by list() when TA_KEEP_ROWS=1, and so by every load the dashboard itself makes and by no other list.
ROWS_KEPT="$STATE_DIR/.rows.kept"

# THE ACTION THAT LOADS THE DASHBOARD'S LIST, for every reload it posts or binds: the one place that says a load keeps its rows, so a load that forgets to cannot be written (tests/window-rows.sh scans the libraries for a --list that does not come through here). The first load of dash() is list_kept.
list_reload() { printf 'reload-sync(TA_KEEP_ROWS=1 %s --list)' "$SELF"; }

# The first load of the dashboard, drawn in the shell that starts fzf: the same keeping, asked in-process.
list_kept() { TA_KEEP_ROWS=1 list; }

list() {
  # Nothing is excluded. There used to be a "skip my own pane" rule that fell
  # back to #{pane_id} when $TMUX_PANE was unset — which resolves through the
  # *attached client*, so it silently hid whichever agent you happened to be
  # looking at. The dashboard pane runs fzf, never Claude, so it can never show
  # up here anyway and needs no special case.
  local grp=1 cols hidecols tallyto="" keepto="" rc byw=0 compact=0
  grouped || grp=0
  byw_on && byw=1
  # Joined with $RS, never newlines: awk -v refuses a value with a newline in it
  # (BWK awk, and silently enough to look like "nothing is hidden").
  hidecols=$(hidden_cols | LC_ALL=C awk -v rs="$RS" '{ printf "%s%s", $1, rs }')

  # HOW WIDE IS THE ROW. fzf exports FZF_COLUMNS to the children of its execute
  # and reload bindings, which is exactly how --list is re-run, so that is the
  # honest number whether the dashboard is a 45% pane or a 92% popup. Falling
  # back to the terminal's width would measure the terminal, not the pane, and
  # every row would overflow the pane by more than half its width. The last
  # resort is tty_cols, never `tput cols`: with no tty on any of its three
  # streams (a hook, a `$(...)`) tput answers terminfo's 80.
  # FZF_COLUMNS first: it is set per reload, so it is the only value that keeps
  # up with the pane being resized. TA_COLS is the bootstrap for the very first
  # frame (and the hook for testing a width by hand), never an override.
  cols=${FZF_COLUMNS:-${TA_COLS:-}}
  if [ -z "$cols" ] && [ -n "${TMUX_PANE:-}" ]; then
    cols=$(tmux display -p -t "$TMUX_PANE" '#{pane_width}' 2>/dev/null)
  fi
  [ -z "$cols" ] && cols=$(tty_cols)
  case ${cols:-x} in ''|*[!0-9]*) cols=100 ;; esac
  # A POPUP LIST IS NOT AS WIDE AS THE POPUP. FZF_COLUMNS is the whole window,
  # but in popup mode the preview sits beside the list and takes 55% of it, so
  # the rows have the other 45% to live in and every one of them was being built
  # for more than twice the width it got. Measured anywhere else the number
  # already is the list's own width and stands as it is.
  [ "${TA_MODE:-}" = popup ] && cols=$(( cols * 45 / 100 ))
  # BELOW 34 COLUMNS THE COLUMNS ARE NOT SQUEEZED, THEY ARE LEFT OUT. The fit used to stop at 34 and let fzf cut the rest, which is what a list collapsed beside the viewport looked like: the age, the name and the tee all gone at the right edge. A compact row is a mark, the state glyph and the title (see the compact branches in the awk), 12 columns being the least a title can be read in.
  compact=0
  if [ "$cols" -lt 34 ]; then compact=1; [ "$cols" -lt 12 ] && cols=12; fi

  # THE TALLY IS WRITTEN HERE, by the one awk that has the finished rows, to a
  # file the refresher turns into the status bar's cache (see refresher_counts).
  # Only by a list drawn with its marks on, which is the picker's own: the bar
  # asks for TA_MARKS=0, and a list that exists only to be counted (TA_TALLY=1)
  # prints the tally and writes nothing. The file is renamed into place below, so
  # a reader never sees half of one; a state directory that is missing or read-only
  # gets no file, and list() ends the way it always did.
  if [ "${TA_MARKS:-1}" = 1 ] && [ "${TA_TALLY:-0}" != 1 ] &&
     [ -d "$STATE_DIR" ] && [ -w "$STATE_DIR" ]; then
    tallyto="$STATE_DIR/.counts.tally.$$"
    # THE ROWS ARE KEPT BY THE DASHBOARD'S OWN LOADS, and by no other list: a person's --list, a test, the popup (its rows are 45% as wide) draw rows the dashboard does not hold, and a repaint of them would put rows of another width into its fzf. A load asks with TA_KEEP_ROWS=1 (list_reload, and dash for its first frame).
    if [ "${TA_KEEP_ROWS:-0}" = 1 ] && [ "${TA_MODE:-}" != popup ]; then keepto="$STATE_DIR/.rows.kept.$$"; fi
  fi

  host_once   # in this shell: $(…) below is a subshell, and a failing hostname would run again on every call
  collect | LC_ALL=C awk -F"$TAB" -v now="$(date +%s)" -v ttl="$SUB_TTL" \
                -v grp="$grp" -v byw="$byw" -v home="$HOME" -v deadttl="$DEAD_TTL" -v cols="$cols" -v compact="$compact" \
                -v host="$HOST_S" -v hostf="$HOST_F" \
                -v profs="$(prof_pairs)" -v USC="$US" -v RSC="$RS" \
                -v hidecols="$hidecols" -v disp="$(usage_display)" "$AWK_UNTITLE"'
    # macOS awk counts bytes, so substr and %-Ns cut Cyrillic mid-character and
    # pad it to half width. Count characters instead, and never split one.
    function uclen(s,   i, n, c) {
      n = 0
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (c >= "\200" && c <= "\277") continue   # UTF-8 continuation byte
        n++
      }
      return n
    }
    function uclip(s, w,   i, n, out, c) {
      n = 0; out = ""
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (c >= "\200" && c <= "\277") { out = out c; continue }
        if (n >= w) return out
        n++; out = out c
      }
      return out
    }
    function ufit(s, w,   n) {
      n = uclen(s)
      if (n > w) return uclip(s, w - 1) "…"
      return (w > n) ? s sprintf("%" (w - n) "s", "") : s
    }
    # A title cut to w columns with a mark where it was cut, and not padded: the compact rows have no column to the right of it.
    function cfit(s, w) { return (uclen(s) > w) ? uclip(s, w - 1) "…" : s }
    function agestr(t,   d) {
      d = now - t; if (d < 0) d = 0
      if (d < 3600) return sprintf("%d:%02d", int(d/60), d%60)
      return sprintf("%dh%02d", int(d/3600), int((d%3600)/60))
    }
    function base(p,   n, a) { n = split(p, a, "/"); return n ? a[n] : p }
    # keep the tail of a location: "…iana-cms_git:2.1" beats "git@github_com_A"
    function tailfit(s, w) { return (length(s) <= w) ? s : "…" substr(s, length(s)-w+2) }
    # The home directory as a tilde. It is a prefix of a path only up to a slash, so /Users/ab/x is not under /Users/a, and no home shortens nothing. Copies, pinned to each other by section 28 of tests/tusage.sh: AWK_TILDE in tusage, tilde in closed.sh and timeline.sh, tilde_of in core.sh (bash), sp in the jq of hooks/tmux-agent-state.sh.
    function tilde(p) { return (home != "" && (p == home || index(p, home "/") == 1)) ? "~" substr(p, length(home)+1) : p }
    function dirname(p) { return (p == home) ? "~" : base(p) }
    # A group key is s:<session> or w: (the trailing group of rows without a window). A session group shows the session path, the other none.
    # WHAT RIDES BEHIND THE ROW OF A SESSION, the one text the search sees and the eye does not (field 17 of what is sorted): its tags and the tags in upper case, then pr#<n> and PR#<n> for each pull request number it mentioned, so a query of 640, #640, pr#640 or PR#640 finds it. The upper-case copies are for a query with a capital letter, which fzf matches case-sensitively. Empty for a session with neither.
    function behind(s,   t, p, n, a, i, h) {
      t = (s in tg) ? tg[s] : ""
      h = (t != "") ? t " " toupper(t) : ""
      n = ((s in jp) ? split(jp[s], a, " ") : 0)
      for (i = 1; i <= n; i++) h = h (h != "" ? " " : "") "pr#" a[i] " PR#" a[i]
      return h
    }
    function gsess(g) { return (g == "w:") ? "no window" : substr(g, 3) }
    # A project session is headed by the name of the project; the session name stays what a location (session:window.pane) starts with.
    function gname(g) { return (g != "w:" && (substr(g, 3) in pjof)) ? pjof[substr(g, 3)] : gsess(g) }
    function gpathof(g) { return (g == "w:") ? "" : spath[substr(g, 3)] }
    # A path the person saved for the session is drawn in the normal colour, the one tmux reports stays dim.
    function gpathcol(g) { return (g != "w:" && ssaved[substr(g, 3)]) ? "" : DIM }
    # The header stands in for the first printed row. By the last message: open chats, then dimmed windows, then closed rows, a chat last typed into first. In window order: open chats and dimmed windows together by window number and pane index, then closed rows by their age.
    function standin(g, grk, cls, age, key, st, sid, dr) {
      if (!(g in ghave) || grk < grank[g] ||
          (grk == grank[g] && (cls < gtdead[g] || (cls == gtdead[g] && age < gtage[g])))) {
        ghave[g] = 1; grank[g] = grk; gtdead[g] = cls; gtage[g] = age
        gfirst[g] = key; gstate[g] = st; gsid[g] = sid; gdir[g] = dr
        gmn[g] = (cls < 0) ? 1 : 0
      }
    }
    # The place of a pane in window order: window number, then pane index. A row with no window sorts after every window.
    function ordkey(p) { return (p in pwin && pwin[p] in wix) ? wix[pwin[p]] * 1000 + ppi[p] : 999999000 }
    # A NUMBER PER GROUP, BY BYTES. The sort below puts a group by its name, and under a UTF-8 locale it weighs every Cyrillic letter alike, so two groups whose names differ only in such letters would be one key and their rows would interleave: this number, in field 15 right after the name, keeps the rows of each group together without changing the order of any two names the locale tells apart.
    function gnum(g) { if (!(g in gno)) gno[g] = ++ngno; return gno[g] }
    # Claude prefixes the terminal title with a spinner glyph; the rest is the
    # session title it maintains itself, which makes a good default name. The
    # untitle() function is AWK_UNTITLE, spliced into this program: the one rule
    # shared with sync_window_names and untitle_of (names.sh).
    function tok(v) {
      if (v <= 0)   return ""
      if (v >= 1e6) return sprintf("%.1fM", v/1e6)
      if (v >= 1e3) return sprintf("%.0fk", v/1e3)
      return sprintf("%d", v)
    }
    # Money, narrow enough for a column of the list. A session that has spent
    # something must never render as blank, hence the <$.01 floor.
    function money(d) {
      if (d <= 0)     return ""
      if (d >= 1000)  return sprintf("$%.1fk", d/1000)
      if (d >= 100)   return sprintf("$%.0f", d)
      if (d >= 10)    return sprintf("$%.1f", d)
      if (d >= 0.01)  return sprintf("$%.2f", d)
      return "<$.01"
    }
    # A share of the week, narrow enough for the same cell: one decimal below
    # 10%, none from there, and "<.1%" for a session that has spent something.
    function pctfmt(v) {
      if (v <= 0)     return "0%"
      if (v < 0.1)    return "<.1%"
      if (v < 9.95)   return sprintf("%.1f%%", v)
      return sprintf("%d%%", v + 0.5)
    }
    # Transcript dollars to a share of the subscription week: what the session
    # priced inside its account window (tusage prices both sides from the same
    # transcripts, so they measure the same thing) times the 7d percent over what
    # the account priced from the window start to the moment that percent was
    # read. -1 (the caller falls back to dollars) when the setting says usd, the
    # session has no fresh window, the percent is under 1 (the quotient would be
    # noise) or the account priced nothing in the window.
    function pctof(d, an) {
      if (disp == "usd" || an == "" || !(an in wp7)) return -1
      if (wp7[an] < 1 || wusd[an] <= 0) return -1
      return d * wp7[an] / wusd[an]
    }
    # claude-opus-4-8 -> opus4.8, claude-haiku-4-5-20251001 -> haiku4.5. The
    # vendor prefix and the dated snapshot suffix carry no information in a
    # column this narrow.
    function shortmodel(m,   s, a, n) {
      if (m == "" || m == "-") return ""
      s = m
      sub(/^claude-/, "", s)
      sub(/-2[0-9][0-9][0-9][0-9][0-9][0-9][0-9]$/, "", s)
      n = split(s, a, "-")
      if (n >= 3) return a[1] a[2] "." a[3]
      if (n == 2) return a[1] a[2]
      return s
    }
    # What the session is on NOW. The status line knows this first-hand and is
    # the only thing that does; tusage can only report the model that answered
    # last, which lags a /model switch by however long you take to type the next
    # prompt — long enough that the column read as simply wrong.
    function curmodel(sq) {
      if (sq != "" && (sq in smdl) && smdl[sq] != "") return shortmodel(smdl[sq])
      return shortmodel(umdl[sq])
    }
    # WHICH LOGIN A SESSION IS ON, named rather than pathed: the profile whose
    # config_dir the hook recorded, or the one profile that has none for a
    # session running with CLAUDE_CONFIG_DIR unset. A dir no profile claims is
    # named after itself, which at least identifies the account. An empty answer
    # means the record predates the column — and "we do not know" must not be
    # rendered as "the default account", which is exactly the thing this column
    # exists to stop being assumed.
    function acctname(cv, hv,   ai, an, ac) {
      if (hv != 1) return ""
      # cfg_expand_dir has already taken any trailing slash off the profile
      # side, so it has to come off here too: without it nothing matched AND the
      # basename fallback below ate the whole string, leaving the column blank —
      # which in this column means "the record predates it", a different answer.
      while (length(cv) > 1 && substr(cv, length(cv), 1) == "/")
        cv = substr(cv, 1, length(cv) - 1)
      an = ""; ac = 0
      for (ai = 1; ai <= npf; ai++) {
        if (pdir[ai] == "") { an = pnm[ai]; ac++; continue }
        if (cv != "" && pdir[ai] == cv) return pnm[ai]
      }
      if (cv == "") return (ac == 1) ? an : "default"
      ai = cv
      sub(/^.*\//, "", ai)
      sub(/^\./, "", ai)
      return ai
    }
    # THE SAME ANSWER IN ONE CHARACTER, and that is the entire point of it: the
    # acct column is 8 wide and only exists on the two widest lists, while "which
    # login is this" is a question worth answering on every row of a 45% list.
    # Resolved the way acctname resolves, spelled differently: the badge of the
    # profile that claims the dir, "·" for the
    # default account when no single profile claims it, "?" for a config dir no
    # profile knows about, and a SPACE for a record written before the account
    # was recorded — saying nothing, in the column width, rather than guessing.
    # Scratch names prefixed rather than trusted to be free: bn is a live global
    # a few lines further down, and in a program this long the next collision is
    # a matter of time (BWK awk kills the whole program over one).
    function badgeof(cv, hv,   bgi, bgn, bgc) {
      if (hv != 1) return " "
      # Trailing slash off, for the reason acctname gives: the hook records what
      # CLAUDE_CONFIG_DIR held and the profile side has already been stripped.
      while (length(cv) > 1 && substr(cv, length(cv), 1) == "/")
        cv = substr(cv, 1, length(cv) - 1)
      bgn = ""; bgc = 0
      for (bgi = 1; bgi <= npf; bgi++) {
        if (pdir[bgi] == "") { bgn = pbdg[bgi]; bgc++; continue }
        if (cv != "" && pdir[bgi] == cv) return pbdg[bgi]
      }
      if (cv == "") return (bgc == 1) ? bgn : "·"
      return "?"
    }
    # COLUMNS AS WIDE AS WHAT IS IN THEM. A row that does not fit is not merely ugly: fzf hard-truncates it. The columns used to come from a table of widths per breakpoint, each one sized for the longest thing it might hold and dropped whole below its breakpoint, so a 95-column list lost the location to a reservation of 14 for `git:1.1`, cut `sonnet5.5` to eight, and kept six columns of context figure with no figure in them on a machine that tracks no usage. Now the rows are built first and measured, and every column is as wide as the widest thing it has to say. A column with nothing to say on any row takes no room at all.
    #
    # They are let in one at a time, in the order of what they answer: the context size first, which decides between going on and /compact, then the money, the project of a flat row, the location, the model and the account, which is checked once and then trusted. The context needs only room for itself; every other column comes in only while the detail keeps as many columns as its widest line, up to ten, so the last tool line is never squeezed out by a column further down the list. A column that does not fit is skipped, and a narrower one after it may still come in. The two figure columns keep their full width whenever they are drawn, so a figure growing a digit never shifts the columns after them. The state is the glyph and its colour alone, with no word beside it.
    function fitcols(   avail) {
      # The tree prefix, or in flat mode the two columns the marker column is
      # drawn in, are both added after this and both have to be paid for here.
      # The tree gets its mark for nothing — it is drawn where the tee was
      # drawing a dash anyway, so `  └` + mark + a space is the same five columns
      # `  └─ ` always cost. A flat row has no tee to borrow from, so it pays two
      # columns of body width for the marker slot, marked or not. Stated rather
      # than implied: it is a real, if small, loss against the flat rows of every
      # version before the marks, and the alternative — a mark only on the rows
      # that have one — would misalign the whole list.
      avail = cols - (grp ? 5 : 2)
      # What the name keeps before any other column is let in, and no more than the longest name needs.
      if      (avail >= 80) namew = 22
      else if (avail >= 50) namew = 18
      else if (avail >= 38) namew = 14
      else                  namew = 12
      if (maxnm > 0 && maxnm < namew) namew = maxnm
      # The badge is at EVERY width — two columns for the answer the account
      # column gives only when there is room for it, which is what it is for. It
      # is zero when nothing is configured, so a user with no config file gets
      # no column at all rather than an empty one.
      bdgw = ("badge" in hid) ? 0 : badgew
      ctxw = 0; burnw = 0; projw = 0; locw = 0; mdlw = 0; acctw = 0
      room = avail - fixedw() - 1
      # A hidden detail needs no room, so the other columns are let in as if it needed nothing.
      dethid = ("detail" in hid)
      dmin = dethid ? 0 : ((mxdet < 10) ? mxdet : 10)
      # A hidden column is never let in, so its width goes to the detail exactly as a narrow pane would give it there. Nothing moves: the order the columns are drawn in never changes.
      if (mxctx  && !("ctx"   in hid)) ctxw  = admit(5, 0)
      if (mxcost && !("cost"  in hid)) burnw = admit(7, dmin)
      # THE PROJECT COLUMN OF A FLAT ROW IS NOT THE LOCATION COLUMN. Flat mode
      # has no group headers, so this column is the only thing on the row that
      # says which project the agent belongs to, and hiding `loc` ("which pane
      # the agent is in") must not take it away as well.
      if (!grp)                        projw = admit(capw(mxproj, 14), dmin)
      if (mxloc  && !("loc"   in hid)) locw  = admit(capw(projw ? mxlocs : mxloc, 16), dmin)
      if (mxmdl  && !("model" in hid)) mdlw  = admit(capw(mxmdl, 10), dmin)
      if (mxacct && !("acct"  in hid)) acctw = admit(capw(mxacct, 10), dmin)
      # THE NAME COLUMN FITS THE NAMES. Once the columns are in, the name grows to the longest name present. The detail keeps as many columns as its widest line, up to ten, and no more: it is the last tool line, worth having, but somebody who hid the other columns to see names on a 61-column list wants the names, and on that pane a 24-column floor was exactly all the slack there was. The cap keeps a pathological title from eating the row.
      if (maxnm > namew) {
        slack = avail - fixedw() - 1 - dmin
        grow = maxnm - namew
        if (grow > slack) grow = slack
        if (namew + grow > 64) grow = 64 - namew
        if (grow > 0) namew += grow
      }
      fixed = fixedw()
      detw = avail - fixed - 1
      if (detw < 6 || dethid) detw = 0
    }
    function capw(w, cap) { return (w > cap) ? cap : w }
    # An MCP tool is drawn under its own name: mcp__server__tool becomes tool, whatever follows the first word stays. A first word that is only mcp__ something, with no second pair of underscores or no tool after it, is drawn as stored.
    function mcpname(d,   sp, w, r, i) {
      sp = index(d, " ")
      w = sp ? substr(d, 1, sp - 1) : d
      if (substr(w, 1, 5) != "mcp__") return d
      r = substr(w, 6)
      i = index(r, "__")
      if (i < 2 || i + 2 > length(r)) return d
      return substr(r, i + 2) (sp ? substr(d, sp) : "")
    }
    # Lets a column of width w in when the row still has room for it and leaves
    # the detail at least floor columns; the width it got, or 0.
    function admit(w, floor) {
      if (w <= 0 || room - (w + 1) < floor) return 0
      room -= w + 1
      return w
    }
    # What every column but the detail costs, at the widths fitcols has settled
    # on so far — asked while it is still deciding, and once more when it has.
    function fixedw() {
      # 6 age + 2, badge + 1, name + 1, then what is left
      return 8 + (bdgw ? bdgw + 1 : 0) + namew + 1 \
             + (projw ? projw + 1 : 0) \
             + (ctxw ? ctxw + 1 : 0) + (burnw ? burnw + 1 : 0) \
             + (mdlw ? mdlw + 1 : 0) + (acctw ? acctw + 1 : 0) \
             + (locw ? locw + 1 : 0)
    }
    # Context is the number that decides whether to keep going or /compact: at
    # 200k the long-context premium starts, and everything past it is re-read
    # from cache on every single request.
    function ctxcol(v) {
      if (v >= 600000) return "\033[1;31m"
      if (v >= 200000) return "\033[33m"
      return "\033[90m"
    }
    function nameof(p, s, dir,   n) {
      n = (s != "" && (s in lab)) ? lab[s] : ((p in lab) ? lab[p] : "")
      if (n == "" && s != "" && (s in ttitle)) n = ttitle[s]
      if (n == "" && !(s != "" && (s in lab)) && !(p in lab)) n = untitle(title[p])
      # A headless session keeps no terminal title, so the title half above is
      # always empty for one. $TA_LABEL is what whatever started it called it —
      # "ticket-agent" says far more than the basename of a directory.
      if (n == "" && (p in hlbl)) n = hlbl[p]
      # ...and after that, the name the session gave itself. A child inherits no
      # useful $TA_LABEL (the hook blanks the one it inherited), so this is often
      # the only thing between it and the basename of a directory every agent in
      # the repo would share.
      if ((n == "" || n == host || n == hostf) && s != "" && (s in atitle)) n = atitle[s]
      if (n == "" || n == host || n == hostf) n = base(dir)
      return n
    }
    # WHICH ROW A CHILD HANGS UNDER. Its record names the parent twice — by
    # session id, which survives the parent moving pane, and by record key,
    # which is all there is when the parent has no session id on file. Neither
    # is a promise that the parent is on this list at all: a child of an agent
    # that has already gone renders at the top level, exactly as it did before
    # any of this existed.
    # HOW MANY ROWS ARE ABOVE A CHILD: 1 for a lead under main, 2 for its worker. Capped, so a cycle in under[] ends.
    function undepth(p,   q, d) {
      d = 0
      for (q = p; (q in under) && d < 9; d++) q = under[q]
      return d
    }
    # The row at the top of the chain a child hangs from.
    function uptop(p,   q, d) {
      q = p
      for (d = 0; (q in under) && d < 9; d++) q = under[q]
      return q
    }
    function prow(p,   q) {
      q = ""
      if ((p in psid) && psid[p] != "" && (psid[p] in bysid)) q = bysid[psid[p]]
      else if (("%" par[p]) in kept) q = "%" par[p]
      return (q == p) ? "" : q
    }
    # ...and the row a GRANDCHILD hangs under: the nearest ancestor that is not
    # itself a child of somebody. Two deep and no deeper — a list that
    # indents by generation is unreadable in a 45-column list — so a whole
    # family renders flat under the one agent that owns a pane. Bounded, and it
    # gives up rather than looping if the records ever describe a cycle.
    function anc(p,   q, i) {
      q = prow(p)
      for (i = 0; i < 8 && q != "" && (q in par); i++) q = prow(q)
      return (q != "" && (q in par)) ? "" : q
    }
    BEGIN {
      # name<US>expanded config_dir<US>badge, joined with RS rather than
      # newlines: awk -v rejects a value containing one (see live_panes).
      npf = 0; badgew = 0
      npa = split(profs, pfa, RSC)
      for (pfi = 1; pfi <= npa; pfi++) {
        if (pfa[pfi] == "") continue
        pfk = index(pfa[pfi], USC)
        if (pfk == 0) continue
        npf++
        pnm[npf] = substr(pfa[pfi], 1, pfk - 1)
        pfrest = substr(pfa[pfi], pfk + 1)
        pfk = index(pfrest, USC)
        if (pfk == 0) { pdir[npf] = pfrest; pbdg[npf] = "" }
        else { pdir[npf] = substr(pfrest, 1, pfk - 1); pbdg[npf] = substr(pfrest, pfk + 1) }
        # Two characters is the whole promise of this column, and a badge that
        # ignores it is not merely ugly: badgew is applied at EVERY breakpoint,
        # so `badge: personal!` widened every row by eight columns and took the
        # detail column with it on a 45-column list. Clipped rather than
        # refused — a config nobody reads an error from still names its account.
        # uclip, not substr: a badge may be one multi-byte glyph, and cutting it
        # by bytes would leave half a character in the column.
        if (uclen(pbdg[npf]) > 2) pbdg[npf] = uclip(pbdg[npf], 2)
        # The column is as wide as the widest badge anyone configured — 1 unless
        # somebody writes two characters — and it is measured in characters,
        # since a badge may perfectly well be one multi-byte glyph.
        if (uclen(pbdg[npf]) > badgew) badgew = uclen(pbdg[npf])
      }
      nhc = split(hidecols, hca, RSC)
      for (hci = 1; hci <= nhc; hci++) if (hca[hci] != "") hid[hca[hci]] = 1
      R = "\033[0m"; DIM = "\033[90m"; BOLD = "\033[1m"
      # BLOCKED is reserved for an agent that has actually asked you something
      # and cannot go on until you answer. A turn that simply ended is IDLE —
      # nothing is stuck, it is just your move — and the hook folds Claude Code
      # idle ping into the same state, since it says nothing "done" did not.
      prio["blocked"]=0; icon["blocked"]="⚠"; col["blocked"]="\033[1;33m"
      prio["done"]   =1; col["done"]   ="\033[36m"
      prio["working"]=2; col["working"]="\033[32m"
      prio["new"]    =3; col["new"]    ="\033[90m"
      prio["?"]      =4; col["?"]      ="\033[90m"
      prio["dead"]   =5; col["dead"]   ="\033[90m"
      norder = split("blocked done working new ? dead", ORD, " ")
    }
    $1=="P" { alive[$2]=1; loc[$2]=$3; title[$2]=$4; path[$2]=$5; pwin[$2]=$6; psb[$2]=$7 + 0; ppi[$2]=$8 + 0; next }
    $1=="W" { nwin++; wlist[nwin]=$2; wsess[$2]=$3; wix[$2]=$4 + 0; wshown[$2]=$5 + 0; wnm[$2]=$6; next }
    $1=="G" { spath[$2]=($4 != "" ? $4 : $3); ssaved[$2]=($4 != ""); if ($5 != "") pjof[$2]=$5; next }
    # A PROJECT WITH NO SESSION: its name and home, for the one dim header it gets.
    $1=="Q" { nq++; qname[nq]=$2; qhome[nq]=$3; next }
    # The place of a chat in its project, by session id: role, project name, address, the address of the parent and the title. Only a chat of the project whose group it is in is told apart.
    $1=="Y" { trole[$2]=$3; tproj[$2]=$4; taddr[$2]=$5; tpar[$2]=$6; ttitle[$2]=$7; next }
    $1=="L" { live[$2]=1; next }
    $1=="R" { root[$2]=$3; next }
    $1=="N" { lab[$2]=$3; next }
    $1=="K" { tg[$2]=$3; next }   # the tags of a session, which ride behind its row (field 17 of what is sorted)
    $1=="J" { jp[$2]=$3; next }   # the pull request numbers it mentioned, which ride behind the row with them
    # A SESSION WITH NO PANE. hlive is the kill -0 the shell made of the pid the
    # hook recorded (awk cannot ask) and hlbl is its $TA_LABEL — the two answers
    # a pane would have given for anybody else. par/psid are the two fields only
    # a CHILD has: whose record it hangs under, by key and by session id.
    # Assigned only when there is one, so `p in par` is the whole test for
    # whether this row is a child of somebody.
    $1=="H" { hless[$2]=1; hlive[$2]=$3+0
              if ($4 != "") { par[$2]=$4; psid[$2]=$5 }
              hlbl[$2]=$6; next }
    # WHEN YOU LAST TYPED INTO THAT SESSION — the file the hook writes on
    # UserPromptSubmit and on no other event, so it is the only clock in here
    # that does not move while a turn runs. Both the age column and the row
    # order are taken from it; ts[] below stays what it always was, the time of
    # the last event of any kind, because that is what DEAD_TTL measures.
    $1=="T" { pts[$2]=$3+0; next }
    # The name a pane-less session gave itself, keyed by session id — the only
    # name a child usually has, its $TA_LABEL having been blanked as inherited.
    # It rides its own tag because T above is the prompt clock.
    $1=="A" { atitle[$2]=$3; next }
    # "idle" was what SessionStart used to write, before that state was renamed
    # to "new" and "idle" became the label of a finished turn. A session that
    # started under the old hook and has not fired an event since would show as
    # "?" forever without this.
    $1=="S" { ts[$2]=$3; st[$2]=($4 == "idle" ? "new" : $4); sid[$2]=$5; cwd[$2]=$6
              det[$2]=$8; cfgd[$2]=$9; hascfg[$2]=$10; next }
    $1=="B" { if (now - $3 < ttl) subs[$2]++; next }
    # tusage --sessions: sid, cost, reqs, ctx, last, slug, subagent cost, live
    # subagents, cost in the last 5h, model, $, $ in the last 5h, $ subagents,
    # unpriced-request count. ctx is the context of the newest main-chain request
    # of the session, so it drops at once after a /compact; it used to be the
    # largest context of the last hour, which answered "how big did this chat
    # get" and kept the pre-compaction size on screen for up to an hour. The
    # dollar figures are priced per request at the
    # model that produced it, so they stay right across a mid-session /model and
    # across subagents deliberately run on a cheaper tier; umdl is only what the
    # session is on NOW, and is never used to compute money.
    # claude-statusline.sh: the model the session is configured on right now, and
    # Claude Code own running cost for it. That figure is not an estimate — it is
    # what is actually being billed, including the requests that never reach the
    # transcript at all (retries, title and summary generation), which is why it
    # wins over the priced one wherever it exists.
    $1=="M" { smdl[$2]=$3; if ($4 + 0 > 0) scost[$2]=$4 + 0; next }
    # The window rows of tusage --windows: account, record time, 7d percent and
    # reset, 5h percent and reset, and the dollars priced inside the 7d window.
    $1=="U" && $2=="@w" { wp7[$3]=$5+0; wr7[$3]=$6+0; wp5[$3]=$7; wr5[$3]=$8+0; wusd[$3]=$9+0; next }
    $1=="U" { uctx[$2]=$5+0; u5h[$2]=$10+0; usub[$2]=$8+0; utot[$2]=$3+0
              umdl[$2]=$11; uusd[$2]=$12+0; uusd5h[$2]=$13+0; uusdsub[$2]=$14+0
              uunp[$2]=$15+0; uws[$2]=$16+0; uwsub[$2]=$17+0; uacct[$2]=$18; next }
    END {
      # A session id that is running right now must not also be offered as a
      # closed one: resuming re-registers under a new pane, and the old record
      # lingers until its file is cleaned up.
      for (p in alive) if ((p in live) && (p in sid)) livesid[sid[p]] = 1
      # Same rule for a pane-less session: while its process is alive, an older
      # paned record of the same conversation must not also be offered as closed.
      for (p in hless) if (hlive[p] && (p in sid)) livesid[sid[p]] = 1

      for (p in alive) seen[p] = 1
      for (p in st)    seen[p] = 1

      # WHERE EVERY ROW LIVES, worked out before any of them is placed: a child
      # is filed in the group of its PARENT, which may well come later in
      # this unordered walk. The expression is the one both loops below make —
      # the live cwd where there is one, the path of the pane otherwise.
      # Every session is a group: the group of a pane is its session whenever it has one. A row whose pane is gone (closed) or that never had one
      # (headless) is in the trailing group "w:" (no window).
      for (p in seen) {
        rdir[p] = (p in st && cwd[p] != "") ? cwd[p] : path[p]
        if (rdir[p] == "") rdir[p] = "(unknown)"
        rroot[p] = (rdir[p] in root) ? root[rdir[p]] : rdir[p]
        sn = ((p in alive) && (p in pwin)) ? wsess[pwin[p]] : ""
        gk[p] = (sn != "") ? "s:" sn : "w:"
        rmn[p] = ((p in sid) && sid[p] != "" && (sid[p] in trole) && trole[sid[p]] == "main" && sn != "" && (sn in pjof) && pjof[sn] == tproj[sid[p]]) ? 1 : 0
        rld[p] = ((p in sid) && sid[p] != "" && (sid[p] in trole) && trole[sid[p]] == "lead" && sn != "" && (sn in pjof) && pjof[sn] == tproj[sid[p]]) ? 1 : 0
      }

      # The row names, measured before any row is drawn — the same selection
      # the loop below makes, so a record it would skip cannot widen the column.
      # It is also where kept[] comes from: which records survive to be rows.
      maxnm = 0
      for (p in seen) {
        isalive = (p in alive); islive = isalive && (p in live)
        # A headless row has no pane to be alive IN: the recorded pid, checked
        # by collect(), is the whole of its liveness. Applied before anything is
        # measured or drawn, so such a row goes down both branches below exactly
        # as a paned one does.
        if (p in hless) { isalive = hlive[p]; islive = hlive[p] }
        if (islive) {
          dir = rdir[p]
        } else {
          if (!(p in st)) continue
          # A DEAD CHILD IS THE CORPSE OF A SUBAGENT, not a conversation somebody
          # might come back to in the morning: nothing can resume it, so it
          # expires on the subagent clock rather than lingering for a day.
          if (now - ts[p] > ((p in par) ? ttl : deadttl)) continue
          if (sid[p] != "" && (sid[p] in livesid)) continue
          dir = rdir[p]
        }
        kept[p] = 1
        # The main chat of a project is not drawn as a row in the tree (its group header stands for it), so its name does not widen the column.
        l = uclen(nameof(p, (p in sid) ? sid[p] : "", dir)) + ((rmn[p] || rld[p]) ? 2 : 0)
        if (l > maxnm && !(grp && rmn[p])) maxnm = l
      }

      # WHICH ROW OWNS A SESSION ID — over the rows that will be DRAWN, not over
      # every record collected. A conversation routinely has more records than
      # one with a single session id, a stale <pane>.tsv for every pane it has
      # run in beside the live one — and the stale ones never get this far: the
      # loop above drops a closed record whose session is live elsewhere
      # (livesid), so whatever is left is the row the eye can see, and first
      # wins among those.
      for (p in kept) {
        if (!(p in sid) || sid[p] == "") continue
        if (!(sid[p] in bysid)) bysid[sid[p]] = p
      }
      # ...and then which rows are children, and whose. under[] holds only the
      # ones whose parent is a rendered row: a parent record that exists but was
      # skipped above is no parent to hang anything under, and filing a child
      # under it put the row in a group with no header of its own, charged it the
      # indent, and then drew it at the top level anyway.
      for (p in par) {
        if (!(p in kept)) continue
        a = anc(p)
        if (a != "") { under[p] = a; if ((p in hless) && hlive[p]) livekids[a]++ }
      }
      # THE TREE OF A PROJECT. A chat hangs under the running row whose address is its parent address, in its own group: a lead under main, a worker under its lead. A worker whose lead is not running moves up one level to the main chat; anything else with no running parent is a row of the group, as it was. The rows of one address are not told apart (the running one is taken first), and a chain that comes back to itself is dropped.
      for (p in kept) {
        if (!(p in sid) || !(sid[p] in taddr) || taddr[sid[p]] == "") continue
        if ((p in alive) && (p in live) && !(taddr[sid[p]] in byaddr)) byaddr[taddr[sid[p]]] = p
      }
      for (p in kept) {
        if ((p in par) || !(p in sid) || !(sid[p] in tpar) || tpar[sid[p]] == "") continue
        a = (tpar[sid[p]] in byaddr) ? byaddr[tpar[sid[p]]] : ""
        if (a == "" && trole[sid[p]] == "worker" && (tproj[sid[p]] in byaddr)) a = byaddr[tproj[sid[p]]]
        if (a != "" && a != p && gk[a] == gk[p]) under[p] = a
      }
      for (p in under) if (undepth(p) >= 9) cyc[p] = 1
      for (p in cyc) delete under[p]

      n = 0
      mxctx = 0; mxcost = 0; mxmdl = 0; mxacct = 0; mxloc = 0; mxlocs = 0; mxproj = 0; mxdet = 0
      for (p in seen) {
        isalive = (p in alive); islive = isalive && (p in live)
        if (p in hless) { isalive = hlive[p]; islive = hlive[p] }

        # NESTED, as opposed to merely having a parent somewhere: a child whose
        # parent is not on this list renders exactly as a headless row always
        # did, and flat mode is flat — there nothing is re-grouped, re-sorted or
        # drawn with a deeper tee, and the location column alone says what it is.
        haspar = (p in par)
        nest = (grp && (p in under))

        if (islive) {
          if (p in st) {
            s = st[p]; d = det[p]
            # Not ts[p]: the age column answers "how long since MY last message",
            # which is how much of the one-hour prompt cache is left — so an
            # agent that has been grinding for twenty minutes says 20:00, not the
            # 0:00 its last tool call would have said. Sessions recorded before
            # the hook wrote this file have nothing to fall back on but the event
            # time, which for a finished turn is within a turn of the right one.
            said = ((p in pts) && pts[p] > 0) ? pts[p] : ts[p]
            age = now - said; agetxt = agestr(said)
            dir = rdir[p]
          } else {
            # Claude is running but no hook has fired yet. The name column
            # already carries its title, so leave the detail empty.
            s = "?"; d = ""; age = 0; agetxt = "  --"; dir = rdir[p]
          }
          if (!(s in prio) || s == "dead") s = "?"
        } else {
          # No Claude process in this pane. Worth showing only if we know what
          # it was, recently enough to be worth resuming.
          if (!(p in st)) continue
          if (now - ts[p] > (haspar ? ttl : deadttl)) continue
          if (sid[p] != "" && (sid[p] in livesid)) continue
          s = "dead"
          said = ((p in pts) && pts[p] > 0) ? pts[p] : ts[p]
          age = now - said; agetxt = agestr(said)
          dir = rdir[p]
          # A headless session is never offered for resume: there is no pane to
          # bring it back into and nobody to type at it. Say that, rather than
          # promising an enter that will only refuse.
          if (haspar)            d = "child ended — nothing to resume"
          else if (p in hless)   d = "headless, ended — nothing to resume"
          else if (sid[p] != "") d = "closed — enter resumes it"
          else                   d = "closed, no session id — cannot resume"
        }
        # The loc column says WHERE the agent is, and for a headless one the
        # answer is the thing worth knowing before pressing enter: nowhere. For
        # a child it is the more useful half of the same answer — nowhere, and
        # it belongs to the agent above it.
        where = haspar ? "child" \
                : ((p in hless) ? "headless" : (isalive ? loc[p] : "—"))

        # Group by the repo, but keep the subdirectory visible on the row so a
        # session started deeper in the tree is still identifiable. A nested
        # child goes in the group of its PARENT whatever its own cwd says — that is
        # what "under" means — so the subdirectory half cannot assume the
        # directory lies under the group at all, and names the repo honestly
        # when it does not.
        grpkey = nest ? gk[under[p]] : gk[p]
        rootkey = nest ? rroot[under[p]] : rroot[p]
        if (index(dir, rootkey) == 1 && rootkey != dir)
          subp = substr(dir, length(rootkey) + 2) "  "
        else if (nest && dir != "") subp = base(dir) "  "
        else subp = ""
        # IN THE TREE THE SESSION IS THE HEADER. A pane is named
        # session:window.pane, and the group header above the row names the
        # session already, so the row keeps the :window.pane half — `git:1.1`
        # under `▾ git` said git twice in a column that had no room to say it once.
        if (grp && index(where, gsess(grpkey) ":") == 1) where = substr(where, length(gsess(grpkey)) + 1)

        n++; rp[n] = p; rs[n] = s; rage[n] = age; rg[n] = grpkey; rr[n] = rootkey
        rdead[n] = (s == "dead") ? 1 : 0
        ridx[p] = n; rnest[n] = nest ? undepth(p) : 0; runder[n] = nest ? under[p] : ""
        # THE MAIN CHAT IS THE HEADER, not a row, so everything that hangs under it is drawn one level up: rnest is how many rows are above a child, rdep how many tees it is drawn behind.
        rdep[n] = rnest[n] - ((rnest[n] > 0 && rmn[uptop(p)]) ? 1 : 0)
        rsid[n] = (p in sid) ? sid[p] : ""
        # ...and the same prefix counts the live children hanging off this row:
        # a session that fanned work out through `claude -p` has it fanned out
        # just as much as one that used the Agent tool.
        nkid = subs[p] + livekids[p]
        d = mcpname(d)
        pre = (islive && nkid > 0) ? sprintf("⑂%d ", nkid) : ""
        nm = nameof(p, rsid[n], dir)
        # THE MAIN CHAT OF A PROJECT carries a diamond and is the first row of its group, whatever the order; only in the tree, where a group is there to be first in.
        rmain[n] = (grp && rmn[p]) ? 1 : 0
        if (rmain[n]) nm = "◆ " nm
        else if (grp && rld[p]) nm = "◇ " nm

        # Cost columns. ctx is the live context size — the context of the newest
        # main-chain request, which is what decides whether this session should
        # be compacted, and is why it falls the moment a compaction is done
        # instead of holding the peak; burn is what it has spent in the last
        # five hours, which is the window the plan limit rolls over.
        # Both are joined on the session id, so they follow a resumed session.
        sq = rsid[n]
        cx = (sq in uctx) ? uctx[sq] : 0
        bn = (sq in u5h)  ? u5h[sq]  : 0
        sb = (sq in usub) ? usub[sq] : 0
        # Session total. Claude Code own ledger when the status line has reported
        # one, the per-request priced estimate otherwise — a closed session, or
        # one that has not rendered a status line yet, has only the estimate.
        ud = (sq in uusd) ? uusd[sq] : 0
        exact = (sq in scost)
        if (exact) ud = scost[sq]
        udsub = (sq in uusdsub) ? uusdsub[sq] : 0
        unp = (sq in uunp) ? uunp[sq] : 0
        # The window belongs to the account tusage placed the session in, which
        # is the account its transcripts were written under, not the one the pane
        # was launched as.
        an = (sq in uacct) ? uacct[sq] : ""
        pv = (sq in uusd5h) ? uusd5h[sq] : 0
        pw = pctof(pv, an)
        if (pv > 0 && pw >= 0) gburnp[grpkey] += pw
        else gburn[grpkey] += pv
        # What this session has cost, priced per request at the model that ran
        # it. A trailing ? means some of it ran on a model with no published
        # rate, so the figure is a floor rather than the whole bill.
        # An estimate is never shown as though it were the bill. "~" means this
        # is tusage pricing the transcript, which cannot see retries, titles or
        # summaries and so reads a few percent — sometimes a fifth — under what
        # Claude Code says. "?" on top of that means part of it ran on a model
        # with no rate at all, so it is a floor.
        # Built as a string first, because the markers only mean anything
        # when there is a figure to mark: money() returns nothing at all below a
        # cent, and prefixing that left a lone "~" sitting in the column of every
        # session that had not spent anything yet.
        # A share of the week is always an estimate, so it always wears the ~, and
        # it is measured on transcript dollars even where Claude Code reported an
        # exact total: both sides of the division must be the same kind of figure.
        pw = pctof((sq in uws) ? uws[sq] : 0, an)
        if (ud > 0 && pw >= 0) {
          udtxt = "~" pctfmt(pw) (unp > 0 ? "?" : "")
        } else {
          udtxt = money(ud)
          if (udtxt != "")
            udtxt = (exact ? "" : "~") udtxt (!exact && unp > 0 ? "?" : "")
        }
        # THE CELLS ARE KEPT, NOT DRAWN. How wide a column is depends on what
        # every row puts in it, so each row is measured here and drawn after the
        # loop, once fitcols has seen them all.
        cagt[n] = agetxt; cnm[n] = nm; ccx[n] = cx; cud[n] = udtxt
        cbdg[n] = badgeof((p in cfgd) ? cfgd[p] : "", (p in hascfg) ? hascfg[p] : 0)
        cmdl[n] = curmodel(sq)
        cacct[n] = acctname((p in cfgd) ? cfgd[p] : "", (p in hascfg) ? hascfg[p] : 0)
        pw = pctof((sq in uwsub) ? uwsub[sq] : 0, an)
        cusubt[n] = (udsub > 0 && pw >= 0) ? pctfmt(pw) : money(udsub)
        cwhere[n] = where; cpre[n] = pre; cusub[n] = udsub; cdtl[n] = subp d
        # The main chat is not drawn as a row in the tree, so it measures no column.
        if (!rmain[n]) {
        if (cx > 0) mxctx = 1
        if (udtxt != "") mxcost = 1
        if (uclen(cmdl[n]) > mxmdl) mxmdl = uclen(cmdl[n])
        if (uclen(cacct[n]) > mxacct) mxacct = uclen(cacct[n])
        if (uclen(where) > mxloc) mxloc = uclen(where)
        # A flat row has no header to name the session, but its project column
        # does, when there is room for it: then the location loses the session
        # the same way, and is measured both ways for fitcols to pick from.
        if (!grp && index(where, gsess(grpkey) ":") == 1) cwhere[n] = substr(where, length(gsess(grpkey)) + 1)
        if (uclen(cwhere[n]) > mxlocs) mxlocs = uclen(cwhere[n])
        cwfull[n] = where
        if (uclen(gname(grpkey)) > mxproj) mxproj = uclen(gname(grpkey))
        if (uclen(pre subp d) > mxdet) mxdet = uclen(pre subp d)
        }

        # The most urgent state in the project, which is what decides whether
        # its header is bold and whether the whole project sinks to the closed
        # section — and nothing else. It used to be the sort key too, which is
        # what made a project climb the list the moment one of its agents blocked
        # and drop back when you answered it.
        if (!(grpkey in gtotal) || prio[s] < gmin[grpkey]) gmin[grpkey] = prio[s]

        # A group header stands in for the row directly under it, so it carries
        # the state, session and directory of that member too — otherwise enter
        # on the header of a closed project could not resume it, having no id.
        # "Directly under it" is the row order below, so the member is picked on
        # the same key: open, then most recently typed into.
        # (No apostrophes in here: the whole program is one single-quoted string.)
        # The badges and gmin above count EVERY row in the group, children
        # included: a blocked child is a real ⚠ and the group has to say so.
        # The stand-in itself is chosen among the rows that are not nested
        # children — enter on a header must land on a pane somebody can be sent
        # to, and a child has none. Rank first, then the row order below, so a
        # child is taken only where the group has nothing else at all.
        # gtotal counts children too, so the first-seen test gets a flag of its
        # own rather than borrowing that one.
        grk = nest ? 1 : 0
        standin(grpkey, grk, (rmain[n] ? -1 : (rdead[n] ? 2 : 0)), ((byw && !rdead[n]) ? ordkey(p) : age), p, s, rsid[n], dir)
        gtotal[grpkey]++
        gcount[grpkey SUBSEP s]++
      }

      fitcols()
      for (i = 1; i <= n; i++) {
        s = rs[i]
        # Built field by field rather than as one format string: which fields
        # exist at all depends on the width, and a %-Ns of a field that was
        # dropped still costs its N spaces. The text columns are padded with
        # ufit rather than %-*s, which pads by bytes: "·", "—" and a Cyrillic
        # session name are several bytes to the character.
        # A compact row is the title alone, drawn in the colour of its state: there is no tree connector to carry it. fzf shows cols - 3 columns of a line, and the mark the END block puts in front takes one of them; a child is one column further in.
        if (compact) {
          rbody[i] = col[s] cfit(cnm[i], cols - 4 - rdep[i]) R
          continue
        }
        # The state is the colour of the tree connector, which the second awk draws and takes this colour from field 20; with no tree the age cell carries it.
        row = grp ? sprintf("%6s  ", cagt[i]) : sprintf("%s%6s%s  ", col[s], cagt[i], R)
        # Immediately before the name, where the eye is already going.
        if (bdgw)  row = row DIM ufit(cbdg[i], bdgw) R " "
        # A hidden detail hides the whole cell, so a nested row pays its extra tee of three columns per level out of its name instead.
        nw = namew
        if (dethid) { nw = namew - 3 * rdep[i]; if (nw < 1) nw = 1 }
        row = row ufit(cnm[i], nw)
        # Flat mode only: in the tree the group header above the row says this.
        if (projw) row = row " " DIM ufit(gname(rg[i]), projw) R
        if (ctxw)  row = row sprintf(" %s%*s%s", ctxcol(ccx[i]), ctxw, tok(ccx[i]), R)
        if (burnw) row = row sprintf(" %s%*s%s", DIM, burnw, cud[i], R)
        if (mdlw)  row = row " " DIM ufit(cmdl[i], mdlw) R
        if (acctw) row = row " " DIM ufit(cacct[i], acctw) R
        # The tail of a location is the part that tells two panes apart.
        lt = projw ? cwhere[i] : cwfull[i]
        if (locw)  row = row " " DIM ufit((uclen(lt) > locw) ? tailfit(lt, locw) : lt, locw) R
        # The subagent share of that money — the answer to "why is this session
        # expensive when I have barely typed into it".
        pre = cpre[i]; prew = uclen(pre)
        if (cusub[i] > 0 && burnw && !("sub" in hid)) {
          pre = pre sprintf("%s⑂%s%s ", DIM, cusubt[i], R)
          prew += uclen(cusubt[i]) + 2
        }
        # THE DEEPER TEE IS PAID FOR OUT OF THE DETAIL OF THE CHILD. fitcols has
        # one tree budget for the whole list, and widening it for a second level
        # would move every column of every row on screen. So the three columns
        # the second level costs come off this row and no other, and so do the
        # columns the subagent prefix takes in front of the detail.
        dw = detw - 3 * rdep[i]
        if (dw < 0) dw = 0
        if (dethid) { rbody[i] = row; continue }
        if (dw) {
          dtl = cdtl[i]
          if (uclen(dtl) > dw - prew) dtl = (dw - prew > 1) ? uclip(dtl, dw - prew - 1) "…" : ""
          row = row " " pre DIM dtl R
        } else if (pre != "") row = row " " pre
        rbody[i] = row
      }

      # A WINDOW WITH NO CHAT ROW IS A DIMMED ROW, keyed on its window id: a pane with a live chat or a closed row is the row of its window already, and the window is not listed twice. A window whose only pane is a list gets no row. Not in flat mode: a flat list has no groups to hold them.
      nd = 0
      if (grp) {
        for (q in alive) if ((q in kept) && (q in pwin) && psb[q] != 1) wchat[pwin[q]] = 1
        for (dmi = 1; dmi <= nwin; dmi++) {
          dmw = wlist[dmi]; dms = wsess[dmw]
          if (dmw in wchat) continue
          dmf = ""; dmx = 1000000
          for (q in pwin) if (pwin[q] == dmw && psb[q] != 1 && ppi[q] < dmx) { dmx = ppi[q]; dmf = q }
          if (dmf == "") continue
          dmg = "s:" dms
          if (!(dmg in gtotal)) gmin[dmg] = 4.5; else if (4.5 < gmin[dmg]) gmin[dmg] = 4.5   # counts as not closed (prio dead is 5)
          gtotal[dmg]++
          standin(dmg, 0, (byw ? 0 : 1), (byw ? wix[dmw] * 1000 : wix[dmw]), dmw, "none", "", (dmf in path) ? path[dmf] : "")
          nd++; dg[nd] = dmg; dk[nd] = dmw; dix[nd] = wix[dmw]
          dbody[nd] = compact ? DIM "· " cfit(wnm[dmw], cols - 6) R : DIM uclip(wnm[dmw], cols - 10) R
          ddir[nd] = (dmf in path) ? path[dmf] : ""
        }
      }
      if (grp) {
        for (g in gtotal) {
          # Only the agents that are waiting for an answer are counted here, and only when there are any: the other states are the colour of the rows.
          badge = (gcount[g SUBSEP "blocked"] > 0) ? sprintf("%s%s%d%s ", col["blocked"], icon["blocked"], gcount[g SUBSEP "blocked"], R) : ""
          # A project with nothing running is dimmed and sinks below every
          # project that still has a live agent, so the closed ones read as
          # their own section rather than being mixed in.
          # The full path is the first thing to drop: the basename already says
          # which project it is, and the header must never be the widest line.
          gpath = (cols >= 92 && gpathof(g) != "") ? sprintf("  %s%s%s", gpathcol(g), tilde(gpathof(g)), R) : ""
          # The five-hour total is money like any other, so it goes when the cost
          # column goes: hiding the dollars on the rows and leaving them on the
          # header would be hiding nothing at all. Built before the sprintf
          # rather than as a third ternary in it — BWK awk will not take a
          # newline after the "?" of one.
          gbt = ""
          gbs = (gburnp[g] > 0 ? pctfmt(gburnp[g]) : "")
          if (gburn[g] > 0) gbs = gbs (gbs == "" ? "" : " ") money(gburn[g])
          if (gbs != "" && cols >= 60 && !("cost" in hid))
            gbt = sprintf("%s%s/5h%s", DIM, gbs, R)
          # Compact: the marker and the fitted name and nothing after it, not even the two spaces the format keeps before the badges.
          # THE HEADER OF A PROJECT STANDS FOR ITS MAIN CHAT, which is not a row of its own: the triangle is drawn in the colour of the state of that chat, as the connector of a row is, and the window of the chat on screen marks the header (the second awk draws that, from fields 16, 18 and 20).
          hm = (grp && g != "w:" && gmn[g] && (gstate[g] in col))
          hl = (gmin[g] < prio["dead"] ? BOLD : DIM)
          hx = hm ? sprintf("%s▾%s%s", col[gstate[g]], R, hl) : (hl "▾")
          if (compact) hdr = sprintf("%s %s%s", hx, cfit(gname(g), cols - 5), R)
          else hdr = sprintf("%s %s%s%s  %s%s", hx, gname(g), R, gpath, badge, gbt)
          hw = hm ? pwin[gfirst[g]] : ""
          printf "%d\t%s\t0\t0\t0\t%s\t%s\t%s\t%s\t%s\t0\t0\t0\t0\t%d\t%d\t%s\t%s\t\t%s\t%d\n",
                 (g == "w:" ? 2 : (gmin[g] < prio["dead"] ? 0 : 1)), g, gfirst[g], hdr,
                 gstate[g], gsid[g], gdir[g], (grp ? gnum(g) : 0),
                 ((hm && hw != "" && wshown[hw]) ? 1 : 0), (hm ? behind(gsid[g]) : ""), hw, (hm ? col[gstate[g]] : ""), hm
        }
      }
      # A PROJECT WHOSE SESSION IS GONE keeps one dim header, keyed p:<name>; enter brings its main chat back and the kill key forgets it. Not in flat mode, which has no headers.
      if (grp)
        for (i = 1; i <= nq; i++) {
          qk = "p:" qname[i]
          hdr = compact ? sprintf("%s▾ %s%s", DIM, cfit(qname[i], cols - 5), R) \
                        : sprintf("%s▾ %s%s%s", DIM, qname[i], R, (cols >= 92 ? sprintf("  %s%s%s", DIM, tilde(qhome[i]), R) : ""))
          printf "%d\t%s\t0\t0\t0\t%s\t%s\tnone\t\t%s\t0\t0\t0\t0\t%d\n", 1, qk, qk, hdr, qhome[i], gnum(qk)
        }
      for (i = 1; i <= nd; i++)
        printf "%d\t%s\t1\t%d\t%d\t%s\t%s\tnone\t\t%s\t%s\t0\t0\t%d\t%d\t%d\t\t%s\n",
               (gmin[dg[i]] < prio["dead"] ? 0 : 1), dg[i], (byw ? 0 : 1), (byw ? dix[i] * 1000 : dix[i]), dk[i], dbody[i], ddir[i], dk[i], dix[i], gnum(dg[i]),
               (wshown[dk[i]] ? 1 : 0), dk[i]
      # THE ORDER, and the two things it is deliberately NOT sensitive to:
      # state, and anything that moves during a turn. Projects keep the place
      # their path puts them (field 1 is only open-or-closed, field 2 the path),
      # so answering a blocked agent no longer drags its project up the list and
      # back down again. Inside a project a row keeps the place of its window, by
      # default, a child among its siblings too; with ctrl-o it sorts on how
      # recently YOU typed into it — the newest conversation on top, an agent that is working
      # usually being the one you just sent something to — and that clock only
      # moves when you press enter, so two working agents cannot trade places
      # while they run. Closed agents keep to the bottom of their project, as
      # closed-only projects keep to the bottom of the list.
      #
      # SORTING A CHILD MEANS SORTING ITS FAMILY. Fields 4 and 5 are what the
      # row is placed by, and for a child they are the closed flag and the age of
      # the PARENT — the family travels as one block, wherever the parent
      # belongs. Fields 11-14 then order that block from the inside: the family
      # key (the row key of the parent, or the key of the row itself for
      # everybody else, exactly the order this printed before plus a
      # deterministic tiebreak), then parent before children, then each child by
      # its own closed flag and its own age.
      for (i = 1; i <= n; i++) {
        # The main chat of a project is the header and has no row.
        if (rmain[i]) continue
        fam = rp[i]; kid = 0; sd = rdead[i]; sa = rage[i]; mn = rmain[i]; pth = ""
        if (byw && !sd) sa = ordkey(rp[i])
        if (rnest[i]) {
          # ...unless the parent was filtered out after all (its record aged
          # past the cutoff, or the same conversation is live elsewhere): then
          # there is no row to hang under and this is an ordinary one.
          # The family is the row at the top of the chain, and the path (field 19) is what puts every row right after its own parent and before the next sibling: one fixed-width piece per level, the closed flag, the place and the pane number, so a sibling with children of its own stays in one block. The place is the one the family itself is put by: in window order the window number and pane index of an open row, so a lead you send a prompt to stays where it was among its siblings, and otherwise the age. A headless child has no pane number, and two of them fall to the whole line as they always did.
          for (t = i; rnest[t] && ridx[runder[t]] != "" && kid < 9; kid++) {
            pth = sprintf("%d%010d%08d", rdead[t], ((byw && !rdead[t]) ? ordkey(rp[t]) : (rage[t] > 0 ? rage[t] : 0)), (substr(rp[t], 2) ~ /^[0-9]+$/) ? substr(rp[t], 2) + 0 : 0) pth
            t = ridx[runder[t]]
          }
          if (kid > 0) { fam = rp[t]; sd = rdead[t]; mn = rmain[t]; sa = (byw && !sd) ? ordkey(rp[t]) : rage[t]; if (rmain[t]) kid-- }
        }
        # Without groups nothing keeps the sessions apart in window order, so the group goes in fields 2 and 15 as in tree mode and the sort keeps each session together, in the order of the names.
        printf "%d\t%s\t1\t%d\t%d\t%s\t%s\t%s\t%s\t%s\t%s\t%d\t%d\t%d\t%d\t%d\t%s\t%s\t%s\t%s\n",
               (grp ? (rg[i] == "w:" ? 2 : (gmin[rg[i]] < prio["dead"] ? 0 : 1)) : rdead[i]),
               ((grp || (byw && !sd)) ? rg[i] : ""),
               (mn ? -1 : (sd ? 2 : 0)), sa, rp[i], rbody[i], rs[i], rsid[i], rr[i],
               fam, kid, rdead[i], rage[i],
               ((grp || (byw && !sd)) ? gnum(rg[i]) : 0),
               ((rp[i] in pwin && wshown[pwin[rp[i]]]) ? 1 : 0),
               behind(rsid[i]), (rp[i] in pwin ? pwin[rp[i]] : ""), pth, col[rs[i]]
      }
    }' |
    sort -t"$TAB" -k1,1n -k2,2 -k15,15n -k3,3n -k4,4n -k5,5n \
         -k11,11 -k19,19 -k12,12n -k13,13n -k14,14n |
    LC_ALL=C awk -F"$TAB" -v grp="$grp" -v compact="$compact" -v cols="$cols" -v RSC="$RS" -v USC="$US" \
        -v tallyonly="${TA_TALLY:-0}" -v tallyto="$tallyto" -v keepto="$keepto" '
      # The marker column is the dash the tree draws, on a group header too. In flat
      # mode there is no tee to borrow from, so the two columns are given to
      # every row instead and come out of the body — fitcols says what that
      # costs.
      BEGIN {
        DIM = "\033[90m"; R = "\033[0m"; HOT = "\033[1;33m"
      }
      # IS THIS THE LAST ROW AT ITS OWN LEVEL. Everything is buffered already, so
      # this is a real lookahead rather than a guess about the next line: scan
      # forward within the group to the first row at this depth or shallower. A
      # shallower one, or the end of the group, means this branch of the tree
      # ends here; one at the same depth means a sibling follows.
      function lastat(i,   j) {
        for (j = i + 1; j <= NR; j++) {
          if (g[j] != g[i] || kind[j] == 0) return 1
          if (depth[j] <= depth[i]) return (depth[j] < depth[i]) ? 1 : 0
        }
        return 1
      }
      # THE LINE OF ROW i, drawn with its window marked (sh = 1) or not (sh = 0): the two differ in the slot of the dash and in the bold of the body, and in nothing else, which is what lets the rows kept for a repaint be marked afresh without a list. The text a row is counted by (tee and body, see below) is left in TB.
      function build(i, sh, last,   mk, b, tee, sfx, pre, k, cc) {
        # The connector is drawn in the colour of the state of its row (field 20), and dim for a row that has none.
        cc = (sc[i] != "") ? sc[i] : DIM
        if (kind[i] == 0)       mk = DIM "─" R
        else                    mk = grp ? cc "─" R : " "
        if (depth[i] > 0) mk = cc "─" R
        # THE ROW OF THE WINDOW ON SCREEN is marked with a ▸ in the slot of the
        # dash, and the whole row turns bold: the cursor goes wherever the user
        # browses, so it cannot say which session is open. A header (field 16
        # absent, so 0) is never marked, though the row it stands in for may be.
        # The ▸ (U+25B8) is as wide as the dash and is not the ▾ of a header, so
        # no column moves and the tally below still counts the same rows. The
        # gsub puts bold back after every reset inside the body.
        b = body[i]
        if (sh && kind[i] == 0) {
          # THE HEADER OF A PROJECT stands for its main chat: the triangle turns into the mark, in the same colour, and the line is bold. The header has no slot of a dash, so nothing else moves. The invisible tail keeps the triangle in the text of the line, which is how a header is told from a row.
          sub("\342\226\276", sc[i] "\342\226\270" R, b)
          gsub(/\033\[0m/, "&\033[1m", b); b = "\033[1m" b R
        } else if (sh) {
          mk = ((compact || sc[i] == "") ? HOT : sc[i]) "\342\226\270" R
          gsub(/\033\[0m/, "&\033[1m", b); b = "\033[1m" b R
        }
        if (compact && !sh) mk = " "
        # Compact: the mark alone, and a child one space in.
        if (compact)            tee = (kind[i] == 0) ? "" : mk substr("    ", 1, depth[i])
        else if (!grp)          tee = mk " "
        else if (kind[i] == 0)  tee = ""
        else if (depth[i] == 0) tee = "  " cc (last ? "└" : "├") R mk " "
        # A deeper level carries the tee of every level above it beside it,
        # unless that level ended and there is nothing left to carry.
        else {
          pre = "  "
          for (k = 0; k < depth[i]; k++) pre = pre (lastd[k] ? "   " : "│  ")
          tee = DIM pre R cc (last ? "└" : "├") R mk " "
        }
        TB = tee b
        # THE TAGS AND THE PULL REQUEST NUMBERS RIDE BEHIND THE ROW (the text of behind() above), pushed past the right edge by spaces (as many as the list is wide, and at least 300) so nothing of them is drawn while fzf still matches the whole line. Added here and not to body[], so the width measured above is the row as it was.
        sfx = ""
        if (sh && kind[i] == 0) sfx = sprintf("%" ((cols > 300) ? cols : 300) "s", "") "\342\226\276" ((behind[i] != "") ? " " behind[i] : "")
        else if (behind[i] != "") sfx = sprintf("%" ((cols > 300) ? cols : 300) "s", "") behind[i]
        return pane[i] "\t" tee b sfx "\t" state[i] "\t" sid[i] "\t" dir[i]
      }
      { g[NR]=$2; kind[NR]=$3; pane[NR]=$6; body[NR]=$7; state[NR]=$8; sid[NR]=$9
        dir[NR]=$10; depth[NR]=$12+0; shown[NR]=$16+0; behind[NR]=$17; wid[NR]=$18; sc[NR]=$20; hm[NR]=$21+0 }
      END {
        # A kept file exists after every load, empty when there are no rows, so no list of an earlier time is left in it.
        if (keepto != "") printf "" > keepto
        for (i = 1; i <= NR; i++) {
          last = lastat(i)
          lastd[depth[i]] = last
          line = build(i, ((kind[i] == 1 || hm[i]) && shown[i]), last)
          # THE STATUS BAR COUNTS WHAT IS PRINTED HERE, in the one place that has
          # it. A group header carries the state of its most urgent member, so
          # counting every row showed a single blocked agent twice; the header is
          # the row with the marker (UTF-8 for it below) in what is drawn.
          # A header that stands for a main chat is that chat, counted once; any other header is not a row.
          if (kind[i] == 0 ? hm[i] : index(TB, "\342\226\276") == 0) tn[state[i]]++
          if (!tallyonly) print line
          # THE ROWS KEPT FOR A REPAINT: the window of the row, whether it can carry the mark (a chat or a window row of a window that exists), the row without the mark and the row with it. Anything else is the same line twice.
          if (keepto != "") {
            can = ((kind[i] == 1 || hm[i]) && wid[i] != "")
            print wid[i] USC (can ? 1 : 0) USC (can ? build(i, 0, last) : line) USC (can ? build(i, 1, last) : line) > keepto
          }
        }
        if (keepto != "") close(keepto)
        tally = ""
        if (tn["blocked"]) tally = tally sprintf("#[fg=yellow]⚠%d ", tn["blocked"])
        if (tn["done"])    tally = tally sprintf("#[fg=cyan]✓%d ",   tn["done"])
        if (tn["working"]) tally = tally sprintf("#[fg=green]●%d ",  tn["working"])
        tally = tally "#[default]"
        # With tallyonly that is all there is, and no newline after it.
        if (tallyonly) printf "%s", tally
        if (tallyto != "") { printf "%s", tally > tallyto; close(tallyto) }
      }'
  rc=$?
  # The status the pipeline ended with is list()'s own, whatever the rename does.
  if [ -n "$tallyto" ]; then
    mv -f "$tallyto" "$STATE_DIR/.counts.tally" 2>/dev/null || rm -f "$tallyto"
  fi
  if [ -n "$keepto" ]; then
    if [ "$rc" = 0 ]; then mv -f "$keepto" "$ROWS_KEPT" 2>/dev/null || rm -f "$keepto"; else rm -f "$keepto"; fi
  fi
  return "$rc"
}

# tmux re-runs the status job on every redraw, and with Claude panes retitling
# constantly that is about once a second, whatever status-interval says; every run
# used to start dozens of programs, and the endpoint security agent on this box
# inspects every one of them. So the bar reads a cache, and the cache has two
# keepers.
#   The refresher, while a picker is open. It already has the tally: the list it
#   posts counts the rows as it draws them (see the end of list()), and
#   refresher_counts turns the last tally into the cache on every pass. While one
#   is alive counts() below prints that cache, whatever its age, and starts no
#   program at all (the stamp is only for when none is: it was once renewed every
#   tick, and a refresher that waits for events leaves it as old as its last pass).
#   The bar itself, whenever nobody keeps the stamp: no picker, a picker that
#   stopped answering, a tally that was never written. Then it is due again after
#   COUNTS_EVERY seconds and counts_now computes the lot, as it always did.
# The numbers in the bar may lag by up to COUNTS_EVERY seconds whoever keeps them
# — that is accepted for these and for nothing else. list() itself is never cached: the one thing kept of it is the rows of the dashboard's own last load (ROWS_KEPT), which --follow repaints with the mark moved when the window on screen changes, and every reload after it draws the list afresh.
# due_every stamps before the work, so a client redrawing a moment after another
# reads that one's output; two at the very same instant can both be due, which is
# why each writes a temp file of its own. The output is written to a temp file and
# renamed over the cache, so a redraw never reads a half-written line. The cache
# is read with the shell's own read, not cat: nothing is started for a cached run
# but the date due_every asks.
COUNTS_STAMP="$STATE_DIR/.counts.ts"
COUNTS_OUT="$STATE_DIR/.counts.out"
COUNTS_EVERY=${TA_COUNTS_EVERY:-5}   # 0: on every call, as TA_NAMES_EVERY=0 means
# Anything but digits is the default: due_every reads a non-number as "off", and
# for the bar that would be computed never and an empty cache for good.
case $COUNTS_EVERY in ''|*[!0-9]*) COUNTS_EVERY=5 ;; esac

counts() {
  local tmpf x=""
  # WHILE A REFRESHER IS ALIVE THE CACHE IS TRUSTED, WHATEVER ITS AGE. The age test
  # below assumed a refresher that stamped every 2 s; the refresher now waits for
  # events, and a quiet dashboard leaves the stamp as old as the last pass. With the
  # old status-right line still in place (which is what a bar not yet updated runs)
  # every call after COUNTS_EVERY seconds would then count the whole list again, about
  # 38 programs, for a text the refresher keeps current anyway. A refresher that is
  # gone, or has not written the cache yet, is the case the age test is for.
  # TA_COUNTS_EVERY=0 still means "count on every call".
  if [ "$COUNTS_EVERY" -ne 0 ] && [ -e "$COUNTS_OUT" ] && refresher_alive; then
    slurp x "$COUNTS_OUT"
    printf '%s' "$x"
    return 0
  fi
  if [ "$COUNTS_EVERY" -ne 0 ] && ! due_every "$COUNTS_STAMP" "$COUNTS_EVERY"; then
    # Whole file, every byte of it, trailing newlines included (slurp).
    slurp x "$COUNTS_OUT"
    printf '%s' "$x"
    return 0
  fi
  # The config is parsed here, in this shell and after the cache check: a cached
  # tick needs none of it, and every $(cfg_get …) in counts_now inherits it.
  cfg_load
  # A temp name of its own per process, as set_label's: two clients can both be due.
  [ -d "$STATE_DIR" ] || mkdir -p "$STATE_DIR" 2>/dev/null
  tmpf="$COUNTS_OUT.$$"
  counts_now >"$tmpf" 2>/dev/null
  mv -f "$tmpf" "$COUNTS_OUT" 2>/dev/null || rm -f "$tmpf"
  slurp x "$COUNTS_OUT"
  printf '%s' "$x"
}

# THE BAR'S TEXT IN FOUR PIECES, which the refresher keeps apart because they
# move at different speeds: the config marker, the burn and the month line change
# on a 5th tick at most (the usage index and the config are what they are read
# from), the tally with every list the picker draws. counts_parts reads the three
# slow ones into CP_*, counts_compose puts a tally between them, and what it
# prints is, byte for byte, what counts_now prints — the two are checked against
# each other (tests/forks.sh, tests/usage.sh), so one cannot drift from the
# other. The burn and the month line keep their trailing newlines, as printed.
counts_parts() {
  local x
  CP_PREFIX=""; CP_BURN=""; CP_STATUS=""; CP_FOOTER=""
  # THE PROBLEM COUNT IS WORKED OUT THE WAY A FRESH PROCESS WORKS IT OUT, in a
  # subshell that starts from a check not yet made: cfg_check adds to
  # CFG_NPROBLEMS and does nothing at all once CFG_CHECKED is set, and
  # cfg_count_cached sets the count from the cache without setting that flag, so
  # in this long-lived shell a verdict that aged would be counted on top of the
  # last one, and a config fixed or broken under it would never be counted again.
  # One fork on a 5th tick; nothing it sets stays behind.
  CP_PREFIX=$(CFG_CHECKED=0; CFG_NPROBLEMS=0; CFG_NOTES=''; cfg_count_cached
              [ "$CFG_NPROBLEMS" -gt 0 ] && printf '#[fg=magenta]cfg!%d ' "$CFG_NPROBLEMS")
  if usage_on; then
    { x=$(tusage --no-update --burn 2>/dev/null; printf .); } 2>/dev/null
    CP_BURN=${x%.}
  fi
  # The status text and the footer text from one run: \036 between them, and the
  # footer as $(usage_line footer) gives it, without its trailing newlines.
  { x=$(usage_line both; printf .); } 2>/dev/null
  x=${x%.}
  case "$x" in
    *$'\036'*)
      CP_STATUS=${x%%$'\036'*}; CP_FOOTER=${x#*$'\036'}
      while [ "${CP_FOOTER%$'\n'}" != "$CP_FOOTER" ]; do CP_FOOTER=${CP_FOOTER%$'\n'}; done ;;
    *) CP_STATUS=$x ;;
  esac
}

counts_compose() {  # <tally> — the text of counts_now, from counts_parts and a tally
  printf '%s%s%s%s' "$CP_PREFIX" "$1" "$CP_BURN" "$CP_STATUS"
}

# The full computation, for a bar nobody is keeping. It is the slow way round:
# a whole list() (about 38 programs and 75 forks) to count rows the picker may
# have counted two seconds ago, which is why a refresher keeps the cache instead
# while it can.
counts_now() {
  # The window names are swept from here as well as from the refresher, so they
  # keep up for somebody who never opens the dashboard at all: the status bar is
  # the one thing that runs either way. Backgrounded and throttled — see
  # sync_names_due — and started before the counting so the two overlap. A
  # refresher that keeps the stamp does the same on its own 5th tick, and then
  # this does not run at all.
  if sync_names_due; then
    sync_window_names >/dev/null 2>&1 &
  fi
  # The resurrect snapshot rides the same tick for the same reason: a reboot
  # does not wait for the dashboard to be open, and the pre-reboot set is only
  # as fresh as the last capture. Its own throttle (resurrect.every, 0 = off);
  # the refresher takes it over on its 5th tick, along with the names.
  if resurrect_due; then resurrect_save >/dev/null 2>&1 & fi
  # A config with something wrong in it, ahead of the counts: the status bar is
  # there whether or not the dashboard is open, and a profile pointing nowhere
  # is worth a glance before the next agent starts on it. Nothing at all when
  # nothing is wrong, so the bar of a good config is unchanged to the byte.
  cfg_count_cached
  [ "$CFG_NPROBLEMS" -gt 0 ] && printf '#[fg=magenta]cfg!%d ' "$CFG_NPROBLEMS"
  # TA_MARKS=0: the status bar wants the tally and nothing else, so the picker's
  # tally file must not be written from here — see list(). TA_TALLY=1 makes list()
  # print the tally and no rows: the rule that decides what is counted (the
  # header rows are not) is in list(), where the picker's own tally comes from,
  # and nowhere else.
  TA_MARKS=0 TA_TALLY=1 list
  # ...followed by what the last five hours cost, so the number that decides
  # whether you are about to hit the limit is on screen without asking.
  usage_on && tusage --no-update --burn 2>/dev/null
  # ...and then the month against its limit, for the one account being watched.
  # Prints nothing at all when no usage block names one, so the status bar of a
  # config without the feature is unchanged to the byte.
  usage_line status
}
