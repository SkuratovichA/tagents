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

## The main chat survives

The chat is started with `TA_ROLE=main`, `TA_PROJECT` and `TA_ADDR` in its environment. The hook files them under the chat's session id, so `/clear`, a resume from the closed-sessions picker and [resurrect](./resurrect) all start it again with the same environment: it is still the main chat.

## When the session is gone

Close the session, or lose the tmux server, and the project keeps one dim header in the list.

- `enter` on it makes the session again and starts the main chat: resumed from its last session when the transcript is still there, a new chat named after the project when it is not. When the home directory is gone nothing is created and you are told why.
- The kill key forgets the project: the record goes, and the session's saved directory, the transcripts and everything the chats wrote stay where they are.

`tagents project forget <name>` does the same from a shell, and refuses while the session is up. `tagents project list` prints the projects, and names on stderr any line of `projects.tsv` that does not have four fields (the list skips such a line and draws everything else).
