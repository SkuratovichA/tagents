# Projects

A project is a tmux session with a name, a home directory and a main chat. The dashboard heads its group with the name, puts the main chat first, and brings the whole thing back when the session is gone.

## Making one

```sh
tagents project new ~/git/shop           # the project is called shop
tagents project new ~/git/shop web       # ...or web
tagents project new ~/git/shop web work  # ...on the work account
```

Or press `+` in the dashboard: pick a directory from the chats the list already knows (or type a path), give it a name, and the main chat starts.

What happens for `tagents project new ~/git/shop`:

1. A tmux session `shop` is made, with `~/git/shop` as its directory.
2. Its first window runs the main chat: `claude`, started in exactly that directory, named `shop`, on the account your rules pick for it.
3. One line is written to `projects.tsv`: the name, the home directory, the session and the account.
4. The command prints `shop`, the new pane and where it is (`shop:1`).

A name is letters, digits, `-` and `_`, up to 40 characters, and does not start with `-` (a tool would read it as an option). A name that is already a project or a tmux session is refused, and nothing is created. When the dashboard's own session has the name, the project's session is `<name>-p`. When your rules say to ask which account, the command exits 2 and names the accounts; the `+` dialog asks you instead.

## Making a running session a project

A session that has run for a while, with chats in it, can become a project without restarting anything.

```sh
tagents project adopt shop %12   # the chat in pane %12 becomes the main chat
tagents project adopt shop       # a new main chat starts in a new window of shop
```

The project is called as the session, and its home is the directory the chat runs in when you give a pane (`claude --resume` finds a session only from the directory it ran in), else the session's saved default directory (`ctrl-d`), else the session's own path. With a pane, the chat running there is recorded as the main chat, and a chat on a Claude config dir that no profile names is refused until you add a profile for it: one line goes to `projects.tsv` and one to the chat's tree file, and the chat is neither restarted nor typed into. From then on the header of the session stands for it, and `tagents spawn --role lead` and `tagents tree` work from its shell. Without a pane, a new main chat starts in a new window of the session, on the account your rules pick, and `--detach` leaves the window unselected. The command prints the name, the pane and where it is, as `project new` does.

It is refused, with nothing changed, when the session is not running, is the dashboard's own session, is a project already or has the name of one, when its name breaks the rule above, and when the pane is not in the session, holds no chat the dashboard knows, or holds a chat that already has a role in a project.

In the dashboard, right-click the header of a plain session and choose `make project`: a picker lists the session's running chats by title, with a line for a new main chat. The item has no key.

A chat adopted this way was not started with the project's environment, so the state hook carries its place over a `/clear`: when the session id changes in a pane whose previous id has a tree file, the new id gets a copy of it. Only `/clear` does this; a startup or a resume in that pane is another chat and inherits nothing. A resume of the adopted session keeps its role, because the role is read back from its tree file.

## What the list shows

```
▾ shop  ~/git/shop  ●1 ✓1
  └─ ◇ fix login  done     ...
```

- The header is the project's name, not the session's, and it is the main chat: there is no row for it, so every level of the tree costs one column less. The triangle takes the colour of the main chat's state (green working, bold yellow blocked, cyan done, grey closed), and shows `▸` when its window is the one on screen.
- `enter`, a click and the verbs on the header act on the main chat, and its right-click menu is the menu of a chat with `new lead`. In the flat list, which has no headers, the main chat stays a row.
- The leads are drawn straight under the header, in window order and in the order of your last message alike.

A plain tmux session is a group exactly as before.

## Chats that start chats

From its own shell, the main chat of a project can start a lead, and a lead can start workers. A worker starts nothing. A chat of a project that is none of these, and a plain chat, is refused.

```sh
tagents spawn --role lead --title "SAL-123 report editing" --brief ./lead-brief.md
tagents spawn --role worker --title "fix the toolbar" --brief ./worker-brief.md --dir ~/git/shop/packages/ui
tagents close shop-sal-123-report-editing-fix-the-toolbar
```

`--title` is the name the list shows, up to 80 characters. `--brief` is a file: it is copied under the state directory with a short footer that says who started the chat, how to report back and, for a lead, how to start workers, and the new chat's first prompt tells it to read that copy. `--dir` is where the chat starts (the shell's directory by default). `--model` is an alias such as `haiku`; without it a worker starts on `[projects] worker_model` (`sonnet`) and a lead on the account's default. `--effort` is the chat's reasoning effort for that session only, one of `low`, `medium`, `high`, `xhigh` and `max`; without it the account's own setting applies, and any other value is refused.

One round, from the keyboard of the main chat of `shop`:

1. Main runs `tagents spawn --role lead --title "SAL-123 report editing" --brief lead.md`. A window opens in the session `shop`, without taking the screen, and the command prints `shop-sal-123-report-editing`, the pane and `shop:3`.
2. The lead reads its brief, plans, and runs `tagents spawn --role worker --title "fix the toolbar" --brief worker.md`. Its worker is `shop-sal-123-report-editing-fix-the-toolbar`. A title that gives an address that a project, a running chat or a kept brief copy has already gets `-2`, `-3` and so on.
3. The lead subscribes to the worker's idle notice and ends its turn. When the worker is done it sends the lead one message: the outcome in the first line, then the evidence, then what is left. The lead does the same toward main.
4. In the list the lead hangs under the header, which is main, with `◇`, the worker under the lead, each named by its title unless you typed a label for it. A worker whose lead is gone moves up under main, a lead whose main is gone is a row of its group.
5. `tagents close shop-sal-123-report-editing` ends the worker first and then the lead. A chat that is working is not closed unless `--force` says so. Only the parent of a chat may close it. The tree files and the brief copies stay, so a closed chat resumes into its place.

`spawn` and `close` exit 0 when done, 1 when refused (the reason is on stderr) and 3 when run outside the pane of a chat.

## What a chat is told, and `tagents tree`

At every session start a chat of a project is told, in one short paragraph, its role, its project, its address, its parent and where its brief is (the copy under `briefs/` in the state directory, when it can still be read). The main chat and a lead are also told to load the skill `tagents:project-chats`, which teaches the job: when to start a chat instead of using a subagent, how to write a brief, to subscribe to the idle notice of each chat started, to check a report before passing it on, and to close a chat when it is done. A worker gets the role, the parent and the brief only. After a `/clear` or a resume the note comes again, because the chat is started with the same environment.

`tagents tree` answers "where are we" without a message to every child. Run from a chat's own shell it prints a header and one line for each chat below it, a parent before its children and siblings by address, with eight fields separated by one tab (drawn aligned here):

```
address             role    parent        state    seconds  session   title                   doing
shop-docs           worker  shop          closed   -        55f0…     docs
shop-sal-123        lead    shop          working  42       7c1e…     SAL-123 report editing  Edit app/reports/api.py
shop-sal-123-tests  worker  shop-sal-123  done     190      91ab…     tests for the report
```

`state` is the word of the chat's record (`working`, `done`, `blocked`, `new`) and `closed` for a chat that has a tree file and no pane. `seconds` is the time since the chat's last event: for `done` and `blocked` how long it has been so, for `working` how long since its last tool call; it is `-` for a closed chat. `session` is the whole session id and `doing` is the record's detail. A worker gets the header alone. It exits 0, 1 for a pane that is no chat of a project and 3 outside tmux.

When the account the project runs on has `crossSessionInbound` set to `hold` or `refuse` in its `settings.json`, a message from a new chat is held for an approval or refused, and its report does not arrive on its own. `tagents spawn` then prints one line on standard error that names the value and the file, and starts the chat all the same. The setting is the owner's, under "Messages from your other sessions" in `/config`.

## The main chat survives

The chat is started with `TA_ROLE=main`, `TA_PROJECT` and `TA_ADDR` in its environment (a chat started by another chat also has `TA_PARENT` and `TA_TITLE`). The hook files them under the chat's session id, so `/clear`, a resume from the closed-sessions picker and [resurrect](./resurrect) all start it again with the same environment: it is still the main chat.

## When the session is gone

Close the session, or lose the tmux server, and the project keeps one dim header in the list.

- `enter` on it makes the session again and starts the main chat: resumed from its last session when the transcript is still there, a new chat named after the project when it is not. When the home directory is gone nothing is created and you are told why.
- The kill key forgets the project: the record goes, and the session's saved directory, the transcripts and everything the chats wrote stay where they are.

`tagents project forget <name>` does the same from a shell, and refuses while the session is up. `tagents project list` prints the projects, and names on stderr any line of `projects.tsv` that does not have four fields (the list skips such a line and draws everything else).
