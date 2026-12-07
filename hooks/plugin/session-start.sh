#!/bin/sh
# The SessionStart hook of the tagents plugin (hooks/hooks.json): tells the session its own id and that it can tag itself, so the owner finds it by typing a tag into the dashboard's search. Silent outside a tmux pane (no dashboard row to tag) and outside the interactive CLI (a headless run is not reminded). Not a settings hook: those are registered from claude-settings.json, and install.sh wraps every hooks/*.sh as one, which is why this file lives in hooks/plugin/.
[ -n "${TMUX_PANE:-}" ] || exit 0
[ "${CLAUDE_CODE_ENTRYPOINT:-cli}" = cli ] || exit 0
sid=$(sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([^"\\]*\)".*/\1/p' | head -n 1)
[ -n "$sid" ] || exit 0
printf '%s\n' "tagents: this session's id is $sid. Tag it with the tagents plugin's tool tagents_tags_add (k: that id, tags: words separated by spaces, such as a ticket key, the repository or a topic) as soon as you know what the session is about, and again when the work moves on, so the owner can find it by typing a tag into the dashboard's search. A session keeps at most 10 tags: tagents_tags reads them and tagents_tags_set replaces the list."
# A chat of a project is also told its role (TA_ROLE, TA_PROJECT, TA_ADDR and TA_PARENT come from the command that started it). Plain printf and a readability test, no process; every value goes in as an argument, never as format text, so a name with a backtick or a $( is printed and not run.
case ${TA_ROLE:-} in
  main|lead|worker)
    printf '\n'
    if [ "$TA_ROLE" = main ]; then
      printf 'tagents: you are the main chat of the project `%s`. Other sessions reach you at the address `%s`. Before you hand part of the work to another chat, load the skill `tagents:project-chats`. `tagents tree` lists the chats you started and what each one is doing; after a resume, a /clear or a compaction, subscribe again to the idle notice of each one that is still working.\n' "${TA_PROJECT:-}" "${TA_ADDR:-}"
    else
      printf 'tagents: you are a %s of the project `%s`, started by `%s`. Your address is `%s`.' "$TA_ROLE" "${TA_PROJECT:-}" "${TA_PARENT:-}" "${TA_ADDR:-}"
      brief=${TA_STATE_DIR:-$HOME/.claude/agent-state}/briefs/${TA_ADDR:-}.md
      if [ -r "$brief" ]; then
        printf ' Your brief is `%s`: read it again if you no longer have it, and report to `%s` with SendMessage as its last section says.' "$brief" "${TA_PARENT:-}"
      fi
      if [ "$TA_ROLE" = lead ]; then
        printf ' Before you start a worker, load the skill `tagents:project-chats`. `tagents tree` lists the chats you started and what each one is doing; after a resume, a /clear or a compaction, subscribe again to the idle notice of each one that is still working.'
      fi
      printf '\n'
    fi ;;
esac
