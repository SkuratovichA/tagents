## Why

The owner wants to tell one orchestrating chat "make a project for this directory and give it this task" and have the chat do it through the plugin's MCP server. The server offered `tagents_new` and no tool that makes a project: `tagents project new`, `project list`, `project forget`, `spawn`, `close` and `tree` were verbs of the script that `tagents.cli.json` did not declare, so no tool existed for them and the `tagents` skill never routed a model to them.

## What Changes

- `tagents.cli.json` declares `project new`, `project list`, `project forget`, `spawn`, `close` and `tree`, so the server offers `tagents_project_new`, `tagents_project_list`, `tagents_project_forget`, `tagents_spawn`, `tagents_close` and `tagents_tree`. `project new` defaults `detach` to true for a tool call.
- `tagents spawn` takes each of its options also as `--name=value`, which is the form the server builds.
- The skill `tagents` says when to make a project and how to hand its main chat the work; the skill `project-chats` says that spawn, tree and close are tools too.
- No change to the Rust binary: it reads the contract at run time and passes its own environment to the verb, which is how `spawn`, `close` and `tree` find their caller.

## Impact

- Specs: ADDED requirement in `claude-code-plugin`, MODIFIED two requirements there (the tool defaults, the skill's usage section), ADDED in `projects`.
- Code: `tagents.cli.json`, `lib/tagents/projects.sh`, the manual in the entry script, `skills/tagents/SKILL.md`, `skills/project-chats/SKILL.md`, the generated `contract.json`, references and plugin manifest.
- Tests: `tests/launch.sh` (M1, M2), `packages/contract/test/sources.test.ts`, `tools.test.ts`, `bash-spec.test.ts`.
- Docs: `docs/guide/claude-code-plugin.md`, `docs/architecture/contract.md`, `CHANGELOG.md`.
