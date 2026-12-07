## 1. Spawn and tree

- [x] 1.1 The hook writes the title as the fifth field of the tree file. Proof: `tests/events.sh` E5, E6.
- [x] 1.2 The launch values, the model and the first prompt, quoted for the shell. Proof: `tests/launch.sh` S1, S2, S5.
- [x] 1.3 `tagents spawn`: roles, address, brief copy and footer, refusals. Proof: `tests/launch.sh` S1-S5.
- [x] 1.4 `tagents close`: deepest first, only a parent, working chats. Proof: `tests/launch.sh` S6.
- [x] 1.5 A restart keeps the place and the title. Proof: `tests/launch.sh` S7, `tests/resurrect.sh` R2.
- [x] 1.6 The list reads only the tree files of running chats. Proof: `tests/forks.sh`.
- [x] 1.7 The list draws the tree, the marks and the titles. Proof: `tests/window-rows.sh` N1-N6.
- [x] 1.8 `projects.worker_model`, docs, manual and changelog. Proof: `tests/config.sh`, `pnpm spec:check`.
