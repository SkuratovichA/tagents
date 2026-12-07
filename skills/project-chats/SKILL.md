---
name: project-chats
description: Use when the session-start note says this chat is the main chat or a lead of a tagents project, or `$TA_ROLE` is `main` or `lead` — before handing part of the work to another chat, starting one with `tagents spawn`, waiting for a chat that was started, answering "where are we", or closing one.
---

# Chats of a project

A tagents project is one tmux session holding a tree of interactive Claude Code chats, three levels deep. Every chat is a full session in its own window: the owner (the person at the keyboard) sees all of them in the tagents list, can open any one and talk to it.

| You are | You may start | You report to |
|---|---|---|
| `main` | leads and workers | the owner, in this chat |
| `lead` | workers | the chat that started you |
| `worker` | nothing | the chat that started you |

The note at the start of your session says which you are. If it is no longer in your context, `echo "$TA_ROLE $TA_PROJECT $TA_ADDR ${TA_PARENT:-}"` prints your role, your project, your own address and your parent's. An address is a chat's Claude Code name, and messages go to it.

## Chat, subagent, or do it here

| The work is | Do |
|---|---|
| a few tool calls, or it needs what is already in this conversation | it here |
| a lookup or a bounded read whose result you need now | a subagent (the Agent tool) |
| independent of what you are doing and large enough for a context of its own, or something the owner will want to watch or talk to | a chat |

A line of work that will itself split (a ticket, a feature) is a lead. One bounded task is a worker.

## Starting a chat

1. **Write the brief to a file.** A temporary file will do: tagents keeps its own copy. The new chat knows nothing of this conversation. The brief says: the goal and why it matters, the directory and the files, what is already decided, what done looks like with the command that proves it, and what the report must carry.
2. **Start it from your own shell**, with the Bash tool:

   ```sh
   tagents spawn --role worker --title "tests for the report API" --brief /tmp/report-tests.md
   # prints <address> TAB <pane> TAB <session:window>, for example:
   # shop-tests-for-the-report-api	%142	shop:3
   ```

   `--role lead` starts a lead. `--dir DIR` starts the chat in another directory, such as a worktree you made for it (default: your own directory). `--model ALIAS` picks a worker's model (default: the configured worker model, `sonnet`). tagents copies the brief, adds a footer saying who started the chat and how to report, and starts the chat with a first prompt that tells it to read that copy. The title is what the owner reads in the list: say what the chat is for. Each of these verbs is also a tool of the tagents plugin's MCP server and takes the same arguments, with `brief` and `dir` given as absolute paths (`tagents_spawn`, `tagents_tree`, `tagents_close`; find them with ToolSearch, query `tagents_spawn`): use the tool or the shell, whichever is at hand.
3. **Subscribe to its idle notice**: SendMessage with `to` set to the address that was printed, `notify_when_idle: true`, and no message. A chat that finished before you subscribed has already sent its report, and `tagents tree` shows it `done`.
4. **Start every chat before your own part of the work**, so they run while you do it. Then tell the owner in one line what you started, and end your turn when your own part is done. A report from a chat reaches you at your next tool call, or wakes you when you are idle. The idle notice reaches you only while you are idle.

## While they work

`tagents tree` prints the chats below you, a header and one line per chat, parent before child, separated by tabs:

| Column | What it holds |
|---|---|
| `address` | where a message to that chat goes |
| `role`, `parent` | its place in the tree |
| `state` | `working` in a turn; `done` its turn ended; `blocked` it waits for the owner (a permission or a question); `new` just started; `closed` its window is gone and it can be resumed |
| `seconds` | seconds since its last event: for `done` and `blocked` how long it has been so, for `working` how long since its last tool call; `-` when closed |
| `session` | its session id |
| `title` | what the list shows |
| `doing` | its last tool call, prompt or question |

- Answer "where are we" from `tagents tree`. Message a chat only to tell it something or to ask what the tree does not show.
- To read what a chat last said without asking it, use the tagents plugin's `core_session_last` tool with the `session` value (find the tool with ToolSearch, query `core_session_last`).
- Wait by ending your turn. A loop of `sleep` and `tagents tree` holds your turn open, and the idle notice cannot reach a turn that is open.

## When a chat reports or goes idle

- A report is that chat's words. Before you pass anything on as done, run the proving command the brief named or read the change yourself; reading the report again proves nothing.
- A chat that needs a decision of yours sends you a message: answer it with SendMessage to its address.
- Idle with no report: read `tagents tree` and its last answer, then message it or close it.
- `blocked`: it waits for the owner. Tell the owner which chat, by its title. Never answer for the owner, and never ask a chat to do what was denied in yours.
- Close a chat once it has reported and you have checked the report: `tagents close <address>`. Keep it open only while the owner is talking to it or asked for it to stay. Closing ends everything below that chat as well, and is refused for a chat in the middle of a turn unless `--force` is given. A closed chat keeps its place in the tree, and the owner can resume it from the dashboard.
- tagents runs no git. The chat that creates a worktree removes it, when its work is merged or dropped.

## What keeps the tree working

- **Never `/rename` a chat of a project.** Its name is its address.
- **A question only the owner can answer is asked in the chat that has it.** It is never sent up or down the tree: the owner sees the `blocked` row and opens that chat.
- **A message that cannot be delivered is the owner's to fix.** When `tagents spawn` warns about `crossSessionInbound`, or a `[Cross-session delivery notice]` says a message was held or refused, tell the owner at once: the setting is theirs, in `/config` under "Messages from your other sessions". Until it is fixed, do not wait for a report; read a chat's result from `tagents tree` and its last answer.
- **Subscriptions do not survive a resume, a `/clear` or a compaction.** Afterwards run `tagents tree` and subscribe again to every chat that is `working`.
