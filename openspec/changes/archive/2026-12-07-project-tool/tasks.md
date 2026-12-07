## 1. Project tools

- [x] 1.1 The six verbs in `tagents.cli.json`. Proof: `pnpm --filter ./packages/contract test`, `pnpm plugin:check`.
- [x] 1.2 `tagents spawn` takes `--role=lead`. Proof: `tests/launch.sh` M2.
- [x] 1.3 A call over stdio makes a project, lists it, refuses its twin, and forgets it. Proof: `tests/launch.sh` M1, M2.
- [x] 1.4 Spawn, tree and close from a server in the environment of a main chat; a server in no chat's environment is refused. Proof: `tests/launch.sh` M2.
- [x] 1.5 The skills, the guide, the architecture note and the changelog. Proof: `pnpm spec:check`, `pnpm plugin:check`.
