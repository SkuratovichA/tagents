# Projects

A project is a tmux session with a name, a home directory and a main chat. The dashboard heads its group with the name, puts the main chat first, and brings the whole thing back when the session is gone.

## Making one

```sh
tagents project new ~/git/shop           # the project is called shop
tagents project new ~/git/shop web       # ...or web
tagents project new ~/git/shop web work  # ...on the work account
```

Or press `alt-n` in the dashboard: pick a directory from the chats the list already knows (or type a path), give it a name, and the main chat starts.

What happens for `tagents project new ~/git/shop`:

1. A tmux session `shop` is made, with `~/git/shop` as its directory.
2. Its first window runs the main chat: `claude`, started in exactly that directory, named `shop`, on the account your rules pick for it.
3. One line is written to `projects.tsv`: the name, the home directory, the session and the account.
4. The command prints `shop`, the new pane and where it is (`shop:1`).

A name is letters, digits, `-` and `_`, up to 40 characters, and does not start with `-` (a tool would read it as an option). A name that is already a project or a tmux session is refused, and nothing is created. When the dashboard's own session has the name, the project's session is `<name>-p`. When your rules say to ask which account, the command exits 2 and names the accounts; the `alt-n` dialog asks you instead.

## What the list shows

```
▾ shop  ~/git/shop  ●1 ✓1
  ├─ ◆ shop        working  ...
  └─ ●  fix login  done     ...
```

- The header is the project's name, not the session's.
- The main chat is the first row of the group and carries `◆`, in window order and in the order of your last message alike.
- `enter` on the header opens the main chat.

A plain tmux session is a group exactly as before.

## Chats that start chats

From its own shell, the main chat of a project can start a lead, and a lead can start workers. A worker starts nothing. A chat of a project that is none of these, and a plain chat, is refused.

```sh
tagents spawn --role lead --title "SAL-123 report editing" --brief ./lead-brief.md
tagents spawn --role worker --title "fix the toolbar" --brief ./worker-brief.md --dir ~/git/shop/packages/ui
tagents close shop-sal-123-report-editing-fix-the-toolbar
```

`--title` is the name the list shows, up to 80 characters. `--brief` is a file: it is copied under the state directory with a short footer that says who started the chat, how to report back and, for a lead, how to start workers, and the new chat's first prompt tells it to read that copy. `--dir` is where the chat starts (the shell's directory by default). `--model` is an alias such as `haiku`; without it a worker starts on `[projects] worker_model` (`sonnet`) and a lead on the account's default.

One round, from the keyboard of the main chat of `shop`:

1. Main runs `tagents spawn --role lead --title "SAL-123 report editing" --brief lead.md`. A window opens in the session `shop`, without taking the screen, and the command prints `shop-sal-123-report-editing`, the pane and `shop:3`.
2. The lead reads its brief, plans, and runs `tagents spawn --role worker --title "fix the toolbar" --brief worker.md`. Its worker is `shop-sal-123-report-editing-fix-the-toolbar`. A title that gives an address that a project, a running chat or a kept brief copy has already gets `-2`, `-3` and so on.
3. The lead subscribes to the worker's idle notice and ends its turn. When the worker is done it sends the lead one message: the outcome in the first line, then the evidence, then what is left. The lead does the same toward main.
4. In the list the lead hangs under main with `◇`, the worker under the lead, each named by its title unless you typed a label for it. A worker whose lead is gone moves up under main, a lead whose main is gone is a row of its group.
5. `tagents close shop-sal-123-report-editing` ends the worker first and then the lead. A chat that is working is not closed unless `--force` says so. Only the parent of a chat may close it. The tree files and the brief copies stay, so a closed chat resumes into its place.

`spawn` and `close` exit 0 when done, 1 when refused (the reason is on stderr) and 3 when run outside the pane of a chat.

## The main chat survives

The chat is started with `TA_ROLE=main`, `TA_PROJECT` and `TA_ADDR` in its environment (a chat started by another chat also has `TA_PARENT` and `TA_TITLE`). The hook files them under the chat's session id, so `/clear`, a resume from the closed-sessions picker and [resurrect](./resurrect) all start it again with the same environment: it is still the main chat.

## When the session is gone

Close the session, or lose the tmux server, and the project keeps one dim header in the list.

- `enter` on it makes the session again and starts the main chat: resumed from its last session when the transcript is still there, a new chat named after the project when it is not. When the home directory is gone nothing is created and you are told why.
- The kill key forgets the project: the record goes, and the session's saved directory, the transcripts and everything the chats wrote stay where they are.

`tagents project forget <name>` does the same from a shell, and refuses while the session is up. `tagents project list` prints the projects, and names on stderr any line of `projects.tsv` that does not have four fields (the list skips such a line and draws everything else).
