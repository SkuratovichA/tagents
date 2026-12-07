## MODIFIED Requirements

### Requirement: The plugin gives a session the tagents skill
The plugin SHALL ship the skill `tagents` in `skills/tagents/SKILL.md`. Its description SHALL say when to load it: driving tagents from a session or a script, and writing code or a plugin against `@tagents/core`, `@tagents/knowledge`, `@tagents/notify` or `@tagents/telegram`. Its body is a hand-written index that sends the reader to the generated reference for the surface in question.

#### Scenario: When it applies
- **WHEN** a session opens, prompts, lists or aborts headless sessions, finds a past session, searches the knowledge documents with `okb`, reads cost with `tusage`, or calls a flag of the dashboard or of `tnotes`
- **THEN** the skill's description matches the task

#### Scenario: Which reference
- **WHEN** a session needs to open, prompt, list or abort a headless session, or manage plugins
- **THEN** the skill points it to `tagents-core` and `references/cli.md`

#### Scenario: Other surfaces
- **WHEN** a session needs MCP tools, cost accounting, dashboard or notes flags, or the TypeScript API
- **THEN** the skill points to `references/mcp.md`, `references/scripts.md` or the `*.api.md` of the package respectively

#### Scenario: The contract as data
- **WHEN** a script wants to check a verb or a tool schema
- **THEN** the skill names `contract.json` in the plugin root as the same contract as data

## ADDED Requirements

### Requirement: The plugin gives a main chat and a lead the project-chats skill
The plugin SHALL ship the skill `project-chats` in `skills/project-chats/SKILL.md`; its description SHALL say it is for a main chat or a lead of a project, before handing work to another chat, waiting for one, answering where things stand, or closing one.

#### Scenario: What it teaches
- **WHEN** a main chat or a lead loads it
- **THEN** it says when a chat is better than a subagent, how to write a brief and start a chat, to subscribe to its idle notice, how to read `tagents tree`, to check a report and when to close a chat

### Requirement: The session hook tells a chat of a project its role
When `$TA_ROLE` is `main`, `lead` or `worker`, the SessionStart hook SHALL print after its usual text and an empty line one paragraph naming the role, project, address and parent; with a readable brief copy a lead's and a worker's names it; a main chat's and a lead's names the skill `project-chats`. The values are printed, never evaluated, and no process is started.

#### Scenario: A lead
- **WHEN** `TA_ROLE=lead` with a parent, an address and a readable brief copy under the state directory
- **THEN** the paragraph has the parent, the address, the brief's path and the skill's name

#### Scenario: A worker, or no brief copy
- **WHEN** `TA_ROLE=worker`, or the brief copy cannot be read
- **THEN** a worker's paragraph names neither the skill nor `tagents tree`, and without a copy there is no sentence about a brief

#### Scenario: No role
- **WHEN** `TA_ROLE` is unset or anything else, or the session is headless or outside a pane
- **THEN** the output is what it was before, byte for byte
